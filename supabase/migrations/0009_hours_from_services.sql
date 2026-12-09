-- Masar | مسار — 0009: working hours follow the services, instead of gating them.
--
-- A driver setting up a route was told:
--
--   "These times are outside your working hours on: Sunday, Monday, Tuesday,
--    Wednesday, Thursday. Change the times or your hours first."
--
-- and had to go and widen a weekly window before the route would save. The
-- window was a second declaration of something the route already states. A
-- driver who runs a route at 6:15 works at 6:15; nothing outside the driver's
-- own account ever read those hours — not search, not matching, not pricing,
-- not anything a parent sees. The only thing they did was block the driver.
--
-- So the hours are now derived: saving a service writes the envelope of its
-- own times into working_hours, and the check that used to refuse the save is
-- gone. The table and times_fit_hours stay, because the booking conflict
-- engine reads them to tell a driver which trips an edit would disturb.
--
-- Safe to re-run.

-- ---------------------------------------------------------------------------
-- The envelope of a driver's own routes, per weekday
-- ---------------------------------------------------------------------------

/**
 * One row per weekday the driver drives, spanning from the earliest pickup to
 * the latest drop-off across every route that runs that day. A single
 * spanning row is what times_fit_hours needs: it asks that the outbound and
 * the return each sit inside *some* row for that day, and a span covering
 * both satisfies it.
 *
 * Versions dated after p_from are included, so hours already cover a change
 * the driver has scheduled for next week.
 */
create or replace function public.hours_from_services(p_driver uuid, p_from date default null)
returns jsonb language sql stable security definer set search_path = '' as $$
  with ver as (
    select v.*
      from public.services s
      join public.service_versions v on v.service_id = s.id
     where s.driver_id = p_driver
       and s.status <> 'archived'
       and v.valid_from >= coalesce(p_from, public.riyadh_today())
    union all
    -- the version in force now, whose valid_from is in the past
    select v.*
      from public.services s
      cross join lateral (
        select * from public.service_versions x
         where x.service_id = s.id
           and x.valid_from <= coalesce(p_from, public.riyadh_today())
         order by x.valid_from desc limit 1
      ) v
     where s.driver_id = p_driver and s.status <> 'archived'
  ), leg as (
    select d.dow::smallint as dow, t.s, t.e
      from ver
      cross join lateral unnest(ver.days) as d(dow)
      cross join lateral (
        values
          (case when ver.outbound then ver.pickup_start_min end, case when ver.outbound then ver.arrive_min end),
          (case when ver.return_trip then ver.return_depart_min end, case when ver.return_trip then ver.return_end_min end)
      ) as t(s, e)
     where t.s is not null and t.e is not null
  )
  select coalesce(
    jsonb_agg(jsonb_build_object('dow', dow, 'startMin', lo, 'endMin', hi) order by dow),
    '[]'::jsonb
  )
  from (
    select dow, min(s) lo, least(1440, greatest(max(e), min(s) + 1)) hi
      from leg group by dow
  ) x;
$$;

/**
 * Write that envelope into working_hours from p_from onwards. Rows the driver
 * no longer needs disappear with the routes that created them.
 */
create or replace function public.sync_working_hours(p_driver uuid, p_from date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_from date := coalesce(p_from, public.riyadh_today());
  v_hours jsonb := public.hours_from_services(p_driver, v_from);
begin
  delete from public.working_hours where driver_id = p_driver and valid_from >= v_from;
  insert into public.working_hours (driver_id, valid_from, dow, start_min, end_min)
  select p_driver, v_from, (x ->> 'dow')::smallint, (x ->> 'startMin')::int, (x ->> 'endMin')::int
    from jsonb_array_elements(v_hours) x;
  -- A driver with no routes yet keeps no hours at all, which is honest: they
  -- have not said they will drive at any particular time.
  return v_hours;
end;
$$;

grant execute on function public.hours_from_services(uuid, date) to authenticated;
grant execute on function public.sync_working_hours(uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- driver_save_service, with the gate gone and the envelope written instead.
-- Body as 0007 left it, minus the loop that raised outside_hours.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.driver_save_service(p jsonb, p_from date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  v_id uuid := nullif(p ->> 'id', '')::uuid;
  v_vehicle public.vehicles%rowtype;
  v jsonb := p -> 'schedule';
  v_from date := coalesce(p_from, public.riyadh_today() + 1);
  v_conf jsonb;
  v_dow smallint;
  v_seats int;
  v_cur public.service_versions%rowtype;
  v_changed boolean;
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if not public.is_approved_driver() then raise exception 'not_approved' using errcode = 'P0001'; end if;
  select * into v_vehicle from public.vehicles where driver_id = uid;
  v_seats := (v ->> 'seats')::int;
  if v_seats > v_vehicle.seats then
    raise exception 'seats_over_capacity' using errcode = 'P0001', detail = v_vehicle.seats::text;
  end if;
  if v_from <= public.riyadh_today() then v_from := public.riyadh_today() + 1; end if;

  -- Working hours follow the routes now (0009): nothing here refuses a
  -- save because of them, and the envelope is written at the end.

  if v_id is null then
    insert into public.services (driver_id, name, name_ar, kind, destination_id, start_lat, start_lng, stops, path,
      distance_m, duration_s, accepts, age_min, age_max, max_children_per_family, shared_enabled, exclusive_enabled,
      max_pickup_m, max_detour_m, max_detour_pct, max_stops, max_journey_min, discount_t1_pct, discount_t2_pct,
      discount_t1_days, discount_t2_days, sibling_discount_pct, status)
    values (uid, trim(p ->> 'name'), nullif(trim(p ->> 'nameAr'), ''), coalesce(p ->> 'kind', 'school'), coalesce(p ->> 'destinationId', p -> 'destination' ->> 'id')::uuid,
      (p -> 'start' ->> 'lat')::float8, (p -> 'start' ->> 'lng')::float8, coalesce(p -> 'stops', '[]'),
      coalesce(p -> 'path', '[]'), (p ->> 'distanceM')::int, (p ->> 'durationS')::int,
      coalesce(p ->> 'accepts', 'both'), coalesce((p ->> 'ageMin')::smallint, 3), coalesce((p ->> 'ageMax')::smallint, 18),
      coalesce((p ->> 'maxChildrenPerFamily')::smallint, 4),
      coalesce((p ->> 'sharedEnabled')::boolean, true), coalesce((p ->> 'exclusiveEnabled')::boolean, false),
      coalesce((p -> 'limits' ->> 'maxPickupM')::int, 2000), coalesce((p -> 'limits' ->> 'maxDetourM')::int, 3000),
      coalesce((p -> 'limits' ->> 'maxDetourPct')::smallint, 15), coalesce((p -> 'limits' ->> 'maxStops')::smallint, 10),
      coalesce((p -> 'limits' ->> 'maxJourneyMin')::smallint, 45),
      coalesce((p -> 'discounts' ->> 't1Pct')::smallint, 5), coalesce((p -> 'discounts' ->> 't2Pct')::smallint, 10),
      coalesce((p -> 'discounts' ->> 't1Days')::smallint, 10), coalesce((p -> 'discounts' ->> 't2Days')::smallint, 20),
      coalesce((p -> 'discounts' ->> 'siblingPct')::smallint, 0),
      coalesce(p ->> 'status', 'active'))
    returning id into v_id;
    insert into public.service_versions (service_id, valid_from, days, outbound, pickup_start_min, pickup_end_min,
      arrive_min, return_trip, return_depart_min, return_end_min, seats)
    values (v_id, public.riyadh_today(), (select array_agg(x::smallint) from jsonb_array_elements_text(v -> 'days') x),
      coalesce((v ->> 'outbound')::boolean, true), (v ->> 'pickupStartMin')::smallint, (v ->> 'pickupEndMin')::smallint,
      (v ->> 'arriveMin')::smallint, coalesce((v ->> 'returnTrip')::boolean, true), (v ->> 'returnDepartMin')::smallint,
      (v ->> 'returnEndMin')::smallint, v_seats);
  else
    if not exists (select 1 from public.services where id = v_id and driver_id = uid) then
      raise exception 'not_found' using errcode = 'P0001';
    end if;
    update public.services set name = trim(p ->> 'name'),
      name_ar = coalesce(nullif(trim(p ->> 'nameAr'), ''), name_ar),
      kind = coalesce(p ->> 'kind', kind),
      destination_id = coalesce(p ->> 'destinationId', p -> 'destination' ->> 'id')::uuid,
      start_lat = (p -> 'start' ->> 'lat')::float8, start_lng = (p -> 'start' ->> 'lng')::float8,
      stops = coalesce(p -> 'stops', stops), path = coalesce(p -> 'path', path),
      distance_m = (p ->> 'distanceM')::int, duration_s = (p ->> 'durationS')::int,
      accepts = coalesce(p ->> 'accepts', accepts), age_min = coalesce((p ->> 'ageMin')::smallint, age_min),
      age_max = coalesce((p ->> 'ageMax')::smallint, age_max),
      max_children_per_family = coalesce((p ->> 'maxChildrenPerFamily')::smallint, max_children_per_family),
      shared_enabled = coalesce((p ->> 'sharedEnabled')::boolean, shared_enabled),
      exclusive_enabled = coalesce((p ->> 'exclusiveEnabled')::boolean, exclusive_enabled),
      max_pickup_m = coalesce((p -> 'limits' ->> 'maxPickupM')::int, max_pickup_m),
      max_detour_m = coalesce((p -> 'limits' ->> 'maxDetourM')::int, max_detour_m),
      max_detour_pct = coalesce((p -> 'limits' ->> 'maxDetourPct')::smallint, max_detour_pct),
      max_stops = coalesce((p -> 'limits' ->> 'maxStops')::smallint, max_stops),
      max_journey_min = coalesce((p -> 'limits' ->> 'maxJourneyMin')::smallint, max_journey_min),
      discount_t1_pct = coalesce((p -> 'discounts' ->> 't1Pct')::smallint, discount_t1_pct),
      discount_t2_pct = coalesce((p -> 'discounts' ->> 't2Pct')::smallint, discount_t2_pct),
      discount_t1_days = coalesce((p -> 'discounts' ->> 't1Days')::smallint, discount_t1_days),
      discount_t2_days = coalesce((p -> 'discounts' ->> 't2Days')::smallint, discount_t2_days),
      sibling_discount_pct = coalesce((p -> 'discounts' ->> 'siblingPct')::smallint, sibling_discount_pct),
      status = case when p ->> 'status' in ('active', 'paused') then p ->> 'status' else status end
    where id = v_id;

    -- Has the schedule changed from what is in force on that date?
    select * into v_cur from public.service_version_on(v_id, v_from);
    v_changed := v_cur.service_id is null
      or v_cur.days is distinct from (select array_agg(x::smallint) from jsonb_array_elements_text(v -> 'days') x)
      or v_cur.outbound is distinct from coalesce((v ->> 'outbound')::boolean, true)
      or v_cur.pickup_start_min is distinct from (v ->> 'pickupStartMin')::smallint
      or v_cur.pickup_end_min is distinct from (v ->> 'pickupEndMin')::smallint
      or v_cur.arrive_min is distinct from (v ->> 'arriveMin')::smallint
      or v_cur.return_trip is distinct from coalesce((v ->> 'returnTrip')::boolean, true)
      or v_cur.return_depart_min is distinct from (v ->> 'returnDepartMin')::smallint
      or v_cur.return_end_min is distinct from (v ->> 'returnEndMin')::smallint
      or v_cur.seats is distinct from v_seats;

    if v_changed then
      v_conf := public.version_conflicts(v_id, v_from, v);
      if jsonb_array_length(v_conf -> 'confirmed') > 0 then
        raise exception 'schedule_conflict' using errcode = 'P0001', detail = v_conf::text;
      end if;
      perform public.auto_decline(array(select (x ->> 'bookingId')::uuid from jsonb_array_elements(v_conf -> 'pending') x),
        'schedule_changed');
      delete from public.service_versions where service_id = v_id and valid_from >= v_from;
      insert into public.service_versions (service_id, valid_from, days, outbound, pickup_start_min, pickup_end_min,
        arrive_min, return_trip, return_depart_min, return_end_min, seats)
      values (v_id, v_from, (select array_agg(x::smallint) from jsonb_array_elements_text(v -> 'days') x),
        coalesce((v ->> 'outbound')::boolean, true), (v ->> 'pickupStartMin')::smallint, (v ->> 'pickupEndMin')::smallint,
        (v ->> 'arriveMin')::smallint, coalesce((v ->> 'returnTrip')::boolean, true), (v ->> 'returnDepartMin')::smallint,
        (v ->> 'returnEndMin')::smallint, v_seats);
    end if;
  end if;

  -- Coverage and prices replace the old ones (existing bookings keep their prices)
  delete from public.service_coverage where service_id = v_id;
  insert into public.service_coverage (service_id, district_id, surcharge_h)
  select v_id, x ->> 'districtId', coalesce((x ->> 'surchargeH')::bigint, 0)
    from jsonb_array_elements(coalesce(p -> 'coverage', '[]')) x
  on conflict do nothing;

  delete from public.service_pricing where service_id = v_id;
  insert into public.service_pricing (service_id, service_type, daily_h, one_way_h, per_trip_h, max_children,
    attendant_available, attendant_fee_h)
  select v_id, x ->> 'serviceType', (x ->> 'dailyH')::bigint, (x ->> 'oneWayH')::bigint, (x ->> 'perTripH')::bigint,
    (x ->> 'maxChildren')::smallint, coalesce((x ->> 'attendantAvailable')::boolean, false),
    coalesce((x ->> 'attendantFeeH')::bigint, 0)
  from jsonb_array_elements(coalesce(p -> 'pricing', '[]')) x
  where (v_vehicle.type = 'car' and x ->> 'serviceType' in ('shared_car', 'exclusive_car'))
     or (v_vehicle.type = 'bus' and x ->> 'serviceType' in ('shared_bus', 'whole_bus'));
  if not exists (select 1 from public.service_pricing where service_id = v_id) then
    raise exception 'pricing_required' using errcode = 'P0001';
  end if;

  -- The route is the declaration of when this driver works.
  perform public.sync_working_hours(uid, v_from);
  return public.service_json(v_id, 60);
end;
$function$;

-- ---------------------------------------------------------------------------
-- driver_submit, no longer demanding hours before an application can go in.
-- A driver declares when they drive by publishing a route, and routes come
-- after approval, so this asked for something that could not exist yet.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.driver_submit()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  d public.drivers%rowtype;
  v public.vehicles%rowtype;
  missing text[];
  v_ph public.profiles%rowtype;
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  select * into d from public.drivers where id = uid for update;
  select * into v from public.vehicles where driver_id = uid;
  select * into v_ph from public.profiles where id = uid;
  if d.id is null then raise exception 'not_a_driver' using errcode = 'P0001'; end if;
  if d.status not in ('draft', 'action_needed') then raise exception 'already_submitted' using errcode = 'P0001'; end if;

  missing := array[]::text[];
  if v_ph.phone_verified_at is null then missing := array_append(missing, 'phone'); end if;
  if coalesce(d.name_ar, d.name_en) is null or d.gender is null or d.date_of_birth is null or d.city is null then
    missing := array_append(missing, 'personal'); end if;
  if d.id_number is null or d.id_expiry is null or d.police_issued is null then missing := array_append(missing, 'identity'); end if;
  if d.licence_number is null or d.licence_type is null or d.licence_expiry is null then missing := array_append(missing, 'licence'); end if;
  if v.id is null or v.seats is null or v.plate_digits is null or v.plate_letters is null or v.make is null then
    missing := array_append(missing, 'vehicle'); end if;
  if not exists (select 1 from public.driver_pricing where driver_id = uid and enabled) then missing := array_append(missing, 'pricing'); end if;
  if d.iban is null or d.account_holder is null then missing := array_append(missing, 'payout'); end if;
  missing := missing || array(
    select k from unnest(public.required_doc_kinds(v.type)) k
    where not exists (select 1 from public.driver_documents x where x.driver_id = uid and x.kind = k));
  if array_length(missing, 1) > 0 then
    raise exception 'application_incomplete' using errcode = 'P0001', detail = array_to_string(missing, ',');
  end if;
  if extract(year from age(public.riyadh_today(), d.date_of_birth)) < public.setting_num('min_driver_age', 25) then
    raise exception 'driver_too_young' using errcode = 'P0001', detail = public.setting_num('min_driver_age', 25)::text;
  end if;
  if v.type = 'bus' and d.licence_type = 'private' then
    raise exception 'bus_needs_public_licence' using errcode = 'P0001';
  end if;
  if v.type = 'bus' and d.gender = 'female' then
    raise exception 'female_bus_not_allowed' using errcode = 'P0001';
  end if;

  update public.drivers set status = 'submitted', submitted_at = now(), declaration_at = now(), wizard_step = 7
  where id = uid;
  perform public.notify_admins('driver_submitted', jsonb_build_object('name', coalesce(d.name_en, d.name_ar)),
    '/admin/drivers?id=' || uid);
  return public.driver_bundle(uid);
end;
$function$;

-- ---------------------------------------------------------------------------
-- Backfill, so nothing existing reports a conflict against stale hours
-- ---------------------------------------------------------------------------

do $$
declare
  r record;
begin
  for r in select id from public.drivers loop
    perform public.sync_working_hours(r.id, public.riyadh_today());
  end loop;
end;
$$;
