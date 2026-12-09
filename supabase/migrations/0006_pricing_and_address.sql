-- ---------------------------------------------------------------------------
-- 0006 — what drivers and parents asked for about price and address
--
--   1. Long-booking discounts: the driver sets the days as well as the
--      percent. They were fixed at "more than 10 days" and "more than 20
--      days", set once for the whole platform, and several drivers wanted
--      their own thresholds.
--   2. An optional sibling discount, offered by the driver and off by
--      default. Parents asked for one; drivers said it should be their
--      choice, so it is a per-service figure, not a platform rule.
--   3. The driver's own National Address, required at sign-up.
--
-- Only adds. Nothing here drops or rewrites a column, so the code can be
-- rolled back without touching the database.
-- ---------------------------------------------------------------------------

-- 1 and 2: per-service discount thresholds and the sibling discount ---------

alter table public.services
  add column if not exists discount_t1_days  smallint not null default 10
    check (discount_t1_days between 1 and 200),
  add column if not exists discount_t2_days  smallint not null default 20
    check (discount_t2_days between 1 and 200),
  add column if not exists sibling_discount_pct smallint not null default 0
    check (sibling_discount_pct between 0 and 50);

comment on column public.services.discount_t1_days is
  'Booked days above which discount_t1_pct applies. Was the platform setting discount_t1_days.';
comment on column public.services.sibling_discount_pct is
  'Percent off every child after the first, on shared pricing only. 0 = not offered.';

-- Existing services keep the behaviour they had: the old platform thresholds.
update public.services
   set discount_t1_days = public.setting_num('discount_t1_days', 10)::smallint,
       discount_t2_days = public.setting_num('discount_t2_days', 20)::smallint
 where discount_t1_days = 10 and discount_t2_days = 20;

-- 3: the driver's own National Address --------------------------------------

alter table public.drivers
  add column if not exists national_address text
    check (national_address is null or national_address ~ '^[A-Z]{4}[0-9]{4}$');

comment on column public.drivers.national_address is
  'Saudi National Address short code: 4 letters then 4 digits, e.g. RRRD2929.';

-- ---------------------------------------------------------------------------
-- calc_price — now takes the thresholds and the sibling discount
--
--   line     = days x rate x units (+ days x attendant fee, whole bus)
--   sibling  = sibling_pct off every unit after the first (shared only)
--   discount = t2_pct above t2 days, else t1_pct above t1 days
--   driver   = line - sibling - discount
--   VAT and the Masar fee are added on top of the driver's price
--
-- Both deductions come off the same line, so each shows as its own figure on
-- the invoice rather than one compounding into the other.
-- ---------------------------------------------------------------------------

create or replace function public.calc_price(p_rate_h bigint, p_units int, p_days int, p_att_h bigint,
  p_t1_pct int, p_t2_pct int, p_t1_days int default null, p_t2_days int default null,
  p_sibling_pct int default 0)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  t1 int := coalesce(p_t1_days, public.setting_num('discount_t1_days', 10)::int);
  t2 int := coalesce(p_t2_days, public.setting_num('discount_t2_days', 20)::int);
  vat_bp int := round(public.setting_num('vat_rate', 0.15) * 10000)::int;
  fee_bp int := round(public.setting_num('masar_fee_rate', 0.10) * 10000)::int;
  vat_on_fee boolean := public.setting_bool('vat_on_fee', false);
  sib_pct int := coalesce(p_sibling_pct, 0);
  line bigint; pct int; disc bigint; sib bigint; drv bigint; vat bigint; fee bigint;
begin
  line := p_days::bigint * p_rate_h * p_units + p_days::bigint * coalesce(p_att_h, 0);

  -- Every child after the first, and only where the price is per child. A
  -- whole vehicle is already one price, so there is no second child to discount.
  sib := case when sib_pct > 0 and p_units > 1
              then round(p_days::bigint * p_rate_h * (p_units - 1) * sib_pct / 100.0)
              else 0 end;

  pct := case when p_days > t2 and p_t2_pct > 0 then p_t2_pct
              when p_days > t1 and p_t1_pct > 0 then p_t1_pct
              else 0 end;
  disc := round(line * pct / 100.0);

  drv := line - sib - disc;
  fee := round(drv * fee_bp / 10000.0);
  vat := round(drv * vat_bp / 10000.0) + case when vat_on_fee then round(fee * vat_bp / 10000.0) else 0 end;
  return jsonb_build_object('lineH', line, 'discountPct', pct, 'discountH', disc,
    'siblingPct', sib_pct, 'siblingH', sib, 'driverH', drv,
    'vatBp', vat_bp, 'vatH', vat, 'feeBp', fee_bp, 'feeH', fee, 'totalH', drv + vat + fee,
    't1Days', t1, 't2Days', t2);
end;
$$;

-- The three new arguments default, so a six-argument call from the previous
-- deployment still resolves to this one function. Keeping a separate
-- six-argument overload as well would make that call ambiguous, so the old
-- one goes.
drop function if exists public.calc_price(bigint, int, int, bigint, int, int);

-- ---------------------------------------------------------------------------
-- service_card: carry the thresholds and the sibling discount to the browser
-- ---------------------------------------------------------------------------

create or replace function public.service_discounts(p_service uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    't1Days', s.discount_t1_days, 't1Pct', s.discount_t1_pct,
    't2Days', s.discount_t2_days, 't2Pct', s.discount_t2_pct,
    'siblingPct', s.sibling_discount_pct)
    from public.services s where s.id = p_service
$$;

grant execute on function public.service_discounts(uuid) to anon, authenticated;
grant execute on function public.calc_price(bigint, int, int, bigint, int, int, int, int, int) to anon, authenticated;
-- ---------------------------------------------------------------------------
-- The functions above, re-created from their 0002/0003 definitions with the
-- new columns threaded through. Generated by supabase/tools/patch_0006.js.
-- ---------------------------------------------------------------------------

create or replace function public.service_json(p_id uuid, p_days integer DEFAULT 42)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id', s.id, 'driverId', s.driver_id, 'name', s.name, 'kind', s.kind, 'status', s.status,
    'destination', (select jsonb_build_object('id', d.id, 'nameEn', d.name_en, 'nameAr', d.name_ar, 'city', d.city,
                    'kind', d.kind, 'lat', d.lat, 'lng', d.lng) from public.destinations d where d.id = s.destination_id),
    'start', jsonb_build_object('lat', s.start_lat, 'lng', s.start_lng),
    'stops', s.stops, 'path', s.path, 'distanceM', s.distance_m, 'durationS', s.duration_s,
    'accepts', s.accepts, 'ageMin', s.age_min, 'ageMax', s.age_max, 'maxChildrenPerFamily', s.max_children_per_family,
    'sharedEnabled', s.shared_enabled, 'exclusiveEnabled', s.exclusive_enabled,
    'limits', jsonb_build_object('maxPickupM', s.max_pickup_m, 'maxDetourM', s.max_detour_m,
      'maxDetourPct', s.max_detour_pct, 'maxStops', s.max_stops, 'maxJourneyMin', s.max_journey_min),
    'discounts', jsonb_build_object('t1Days', s.discount_t1_days, 't1Pct', s.discount_t1_pct,
      't2Days', s.discount_t2_days, 't2Pct', s.discount_t2_pct,
      'siblingPct', s.sibling_discount_pct),
    'schedule', (select jsonb_build_object('validFrom', v.valid_from, 'days', to_jsonb(v.days), 'outbound', v.outbound,
        'pickupStartMin', v.pickup_start_min, 'pickupEndMin', v.pickup_end_min, 'arriveMin', v.arrive_min,
        'returnTrip', v.return_trip, 'returnDepartMin', v.return_depart_min, 'returnEndMin', v.return_end_min,
        'seats', v.seats) from public.service_version_on(s.id, public.riyadh_today() + 1) v),
    'upcomingSchedules', coalesce((select jsonb_agg(jsonb_build_object('validFrom', v.valid_from, 'days', to_jsonb(v.days),
        'outbound', v.outbound, 'pickupStartMin', v.pickup_start_min, 'pickupEndMin', v.pickup_end_min,
        'arriveMin', v.arrive_min, 'returnTrip', v.return_trip, 'returnDepartMin', v.return_depart_min,
        'returnEndMin', v.return_end_min, 'seats', v.seats) order by v.valid_from)
      from public.service_versions v where v.service_id = s.id and v.valid_from > public.riyadh_today() + 1), '[]'::jsonb),
    'pricing', coalesce((select jsonb_agg(jsonb_build_object('serviceType', p.service_type, 'dailyH', p.daily_h,
        'oneWayH', p.one_way_h, 'perTripH', p.per_trip_h, 'maxChildren', p.max_children,
        'attendantAvailable', p.attendant_available, 'attendantFeeH', p.attendant_fee_h) order by p.service_type)
      from public.service_pricing p where p.service_id = s.id), '[]'::jsonb),
    'coverage', coalesce((select jsonb_agg(jsonb_build_object('districtId', c.district_id, 'surchargeH', c.surcharge_h)
        order by c.district_id) from public.service_coverage c where c.service_id = s.id), '[]'::jsonb),
    'families', (select count(distinct b.parent_id) from public.bookings b
                  where b.service_id = s.id and b.status = 'confirmed' and b.last_date >= public.riyadh_today()),
    'seatsByDate', coalesce((select jsonb_agg(jsonb_build_object('date', g::date,
        'capacity', public.seat_capacity(s.id, g::date), 'taken', public.seats_taken(s.id, g::date),
        'closed', public.date_closed(s.id, g::date)) order by g)
      from generate_series(public.riyadh_today() + 1, public.riyadh_today() + p_days, interval '1 day') g
      where extract(dow from g)::smallint = any (coalesce((select v.days from public.service_version_on(s.id, g::date) v), '{}'))), '[]'::jsonb)
  )
  from public.services s where s.id = p_id
$function$;

create or replace function public.driver_save_service(p jsonb, p_from date DEFAULT NULL::date)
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
  v_bad smallint[] := '{}';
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

  -- Trip times must sit inside working hours on every day the service runs
  for v_dow in select x::smallint from jsonb_array_elements_text(v -> 'days') x loop
    if not public.times_fit_hours(uid, v_from, v_dow, coalesce((v ->> 'outbound')::boolean, true),
        (v ->> 'pickupStartMin')::int, (v ->> 'arriveMin')::int, coalesce((v ->> 'returnTrip')::boolean, true),
        (v ->> 'returnDepartMin')::int, (v ->> 'returnEndMin')::int) then
      v_bad := v_bad || v_dow;
    end if;
  end loop;
  if array_length(v_bad, 1) > 0 then
    raise exception 'outside_hours' using errcode = 'P0001', detail = array_to_string(v_bad, ',');
  end if;

  if v_id is null then
    insert into public.services (driver_id, name, kind, destination_id, start_lat, start_lng, stops, path,
      distance_m, duration_s, accepts, age_min, age_max, max_children_per_family, shared_enabled, exclusive_enabled,
      max_pickup_m, max_detour_m, max_detour_pct, max_stops, max_journey_min, discount_t1_pct, discount_t2_pct,
      discount_t1_days, discount_t2_days, sibling_discount_pct, status)
    values (uid, trim(p ->> 'name'), coalesce(p ->> 'kind', 'school'), coalesce(p ->> 'destinationId', p -> 'destination' ->> 'id')::uuid,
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
    update public.services set name = trim(p ->> 'name'), kind = coalesce(p ->> 'kind', kind),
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

  return public.service_json(v_id, 60);
end;
$function$;

create or replace function public.build_quote(p_parent uuid, p jsonb, p_strict boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.services%rowtype;
  pr public.service_pricing%rowtype;
  a public.addresses%rowtype;
  v public.service_versions%rowtype;
  v_type text := p ->> 'serviceType';
  v_legs text := coalesce(p ->> 'legs', 'both');
  v_exclusive boolean := (p ->> 'serviceType') in ('exclusive_car', 'whole_bus');
  v_child_ids uuid[];
  v_children jsonb;
  v_kids int;
  v_dates date[];
  d date;
  v_cap int; v_taken int; v_need int;
  v_problems jsonb := '[]'::jsonb;
  v_unavail jsonb := '[]'::jsonb;
  v_ok_dates date[] := '{}';
  v_district text;
  v_surcharge bigint;
  v_covered boolean;
  v_proj jsonb;
  v_dist int;
  v_rate bigint;
  v_att boolean := coalesce((p ->> 'attendant')::boolean, false);
  v_att_h bigint := 0;
  v_price jsonb;
  v_first_v public.service_versions%rowtype;
  v_first_ts timestamptz;
  v_expires timestamptz;
  v_est int;
  v_age int;
  r record;
  v_dow smallint;
begin
  select * into s from public.services where id = (p ->> 'serviceId')::uuid;
  if s.id is null or s.status <> 'active'
     or not exists (select 1 from public.drivers where id = s.driver_id and status = 'approved') then
    raise exception 'service_unavailable' using errcode = 'P0001';
  end if;
  select * into pr from public.service_pricing where service_id = s.id and service_type = v_type;
  if pr.service_id is null or (v_exclusive and not s.exclusive_enabled) or (not v_exclusive and not s.shared_enabled) then
    raise exception 'type_not_offered' using errcode = 'P0001';
  end if;
  if v_legs not in ('both', 'outbound', 'return') then raise exception 'bad_legs' using errcode = 'P0001'; end if;

  -- Children
  v_child_ids := array(select (x)::uuid from jsonb_array_elements_text(coalesce(p -> 'childIds', '[]')) x);
  select count(*), jsonb_agg(jsonb_build_object('id', c.id, 'firstName', split_part(c.full_name, ' ', 1),
           'gender', c.gender, 'dateOfBirth', c.date_of_birth))
    into v_kids, v_children
    from public.children c where c.id = any (v_child_ids) and c.parent_id = p_parent;
  if v_kids = 0 or v_kids <> coalesce(array_length(v_child_ids, 1), 0) then
    raise exception 'children_required' using errcode = 'P0001';
  end if;
  if v_kids > s.max_children_per_family then
    v_problems := v_problems || jsonb_build_object('code', 'too_many_children', 'detail', s.max_children_per_family);
  end if;
  if v_exclusive and pr.max_children is not null and v_kids > pr.max_children then
    v_problems := v_problems || jsonb_build_object('code', 'too_many_children', 'detail', pr.max_children);
  end if;
  if s.accepts = 'boys' and exists (select 1 from jsonb_array_elements(v_children) x where x ->> 'gender' = 'girl') then
    v_problems := v_problems || jsonb_build_object('code', 'gender_not_accepted', 'detail', 'boys');
  end if;
  if s.accepts = 'girls' and exists (select 1 from jsonb_array_elements(v_children) x where x ->> 'gender' = 'boy') then
    v_problems := v_problems || jsonb_build_object('code', 'gender_not_accepted', 'detail', 'girls');
  end if;

  -- Pickup address, district and route fit
  select * into a from public.addresses where id = (p ->> 'addressId')::uuid and parent_id = p_parent;
  if a.id is null then raise exception 'address_required' using errcode = 'P0001'; end if;
  v_district := public.resolve_district(a.lat, a.lng, a.district);
  select surcharge_h into v_surcharge from public.service_coverage where service_id = s.id and district_id = v_district;
  v_covered := found;
  v_surcharge := coalesce(v_surcharge, 0);
  v_proj := public.path_project(s.path, a.lat, a.lng);
  v_dist := coalesce((v_proj ->> 'distance_m')::int,
                     round(public.geo_dist_m(a.lat, a.lng, s.start_lat, s.start_lng))::int);
  if v_dist > 2 * s.max_pickup_m then
    v_problems := v_problems || jsonb_build_object('code', 'outside_route', 'detail', v_dist);
  end if;

  -- Dates
  v_dates := array(select distinct x::date from jsonb_array_elements_text(coalesce(p -> 'dates', '[]')) x order by 1);
  if coalesce(array_length(v_dates, 1), 0) = 0 then raise exception 'dates_required' using errcode = 'P0001'; end if;
  if array_length(v_dates, 1) > 130 then raise exception 'too_many_dates' using errcode = 'P0001'; end if;

  foreach d in array v_dates loop
    select * into v from public.service_version_on(s.id, d);
    v_dow := extract(dow from d)::smallint;
    if d <= public.riyadh_today() or d > public.riyadh_today() + 180 then
      v_unavail := v_unavail || jsonb_build_object('date', d, 'reason', 'out_of_range');
    elsif v.service_id is null or not (v_dow = any (v.days)) then
      v_unavail := v_unavail || jsonb_build_object('date', d, 'reason', 'not_running');
    elsif (v_legs in ('both', 'outbound') and not v.outbound) or (v_legs in ('both', 'return') and not v.return_trip) then
      v_unavail := v_unavail || jsonb_build_object('date', d, 'reason', 'leg_not_offered');
    elsif public.date_closed(s.id, d) is not null then
      v_unavail := v_unavail || jsonb_build_object('date', d, 'reason', public.date_closed(s.id, d));
    else
      v_cap := public.seat_capacity(s.id, d);
      v_taken := public.seats_taken(s.id, d);
      v_need := case when v_exclusive then v_cap else v_kids end;
      if (v_exclusive and v_taken > 0) or v_cap - v_taken < v_need or v_cap = 0 then
        v_unavail := v_unavail || jsonb_build_object('date', d, 'reason', 'full', 'free', greatest(v_cap - v_taken, 0));
      else
        v_ok_dates := v_ok_dates || d;
      end if;
    end if;
  end loop;

  -- Ages at the first date
  for r in select x from jsonb_array_elements(v_children) x loop
    v_age := extract(year from age(coalesce(v_ok_dates[1], v_dates[1]), (r.x ->> 'dateOfBirth')::date))::int;
    if v_age < s.age_min or v_age > s.age_max then
      v_problems := v_problems || jsonb_build_object('code', 'age_not_accepted', 'detail', r.x ->> 'firstName');
    end if;
  end loop;

  -- Rate per unit per day, for this district
  v_rate := case when v_legs = 'both' then pr.daily_h else coalesce(pr.one_way_h, round(pr.daily_h * 0.6)) end + v_surcharge;
  if v_type = 'whole_bus' and v_att then
    if not pr.attendant_available then
      v_problems := v_problems || jsonb_build_object('code', 'attendant_not_offered');
    end if;
    v_att_h := pr.attendant_fee_h;
  end if;
  v_price := public.calc_price(v_rate, case when v_exclusive then 1 else v_kids end,
    coalesce(array_length(v_ok_dates, 1), 0), v_att_h, s.discount_t1_pct, s.discount_t2_pct,
    s.discount_t1_days, s.discount_t2_days,
    case when v_exclusive then 0 else s.sibling_discount_pct end);

  -- When the first trip starts, and therefore how long the driver has to answer
  if coalesce(array_length(v_ok_dates, 1), 0) > 0 then
    select * into v_first_v from public.service_version_on(s.id, v_ok_dates[1]);
    v_first_ts := public.riyadh_ts(v_ok_dates[1],
      case when v_legs in ('both', 'outbound') then v_first_v.pickup_start_min else v_first_v.return_depart_min end);
    v_expires := least(now() + make_interval(hours => public.setting_num('request_hold_hours', 24)::int),
                       v_first_ts - make_interval(hours => public.setting_num('hold_cutoff_hours', 2)::int));
    if v_expires < now() + interval '15 minutes' then
      v_problems := v_problems || jsonb_build_object('code', 'too_soon');
    end if;
    if v_legs in ('both', 'outbound') and (v_proj ->> 'total_m')::numeric > 0 then
      v_est := v_first_v.pickup_start_min + round(((v_proj ->> 'along_m')::numeric / (v_proj ->> 'total_m')::numeric)
               * (v_first_v.pickup_end_min - v_first_v.pickup_start_min));
    end if;
  end if;

  if p_strict then
    if jsonb_array_length(v_problems) > 0 then
      raise exception '%', v_problems -> 0 ->> 'code' using errcode = 'P0001', detail = coalesce(v_problems -> 0 ->> 'detail', '');
    end if;
    if jsonb_array_length(v_unavail) > 0 then
      raise exception 'dates_unavailable' using errcode = 'P0001', detail = v_unavail::text;
    end if;
  end if;

  return jsonb_build_object(
    'serviceId', s.id, 'driverId', s.driver_id, 'serviceType', v_type, 'legs', v_legs, 'exclusive', v_exclusive,
    'children', v_children, 'childrenCount', v_kids, 'units', case when v_exclusive then 1 else v_kids end,
    'addressId', a.id, 'districtId', v_district, 'covered', v_covered,
    'pickup', jsonb_build_object('lat', a.lat, 'lng', a.lng, 'label', a.label, 'customLabel', a.custom_label,
       'city', a.city, 'district', a.district, 'street', a.street, 'buildingNo', a.building_no,
       'floorApt', a.floor_apt, 'landmark', a.landmark, 'nationalAddress', a.national_address, 'districtId', v_district),
    'pickupDistanceM', v_dist, 'outsideRoute', (v_dist > s.max_pickup_m or not v_covered),
    'estPickupMin', v_est,
    'baseRateH', case when v_legs = 'both' then pr.daily_h else coalesce(pr.one_way_h, round(pr.daily_h * 0.6)) end,
    'surchargeH', v_surcharge, 'rateH', v_rate, 'attendant', v_att_h > 0, 'attendantFeeH', v_att_h,
    'dates', to_jsonb(v_ok_dates), 'bookedDays', coalesce(array_length(v_ok_dates, 1), 0),
    'unavailable', v_unavail, 'problems', v_problems,
    'price', v_price,
    'requestExpiresAt', v_expires, 'firstTripAt', v_first_ts
  );
end;
$function$;

create or replace function public.driver_bundle(p_driver uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'driver', (select jsonb_build_object(
        'id', d.id, 'status', d.status, 'wizardStep', d.wizard_step,
        'nameAr', d.name_ar, 'nameEn', d.name_en, 'gender', d.gender, 'dateOfBirth', d.date_of_birth,
        'nationality', d.nationality, 'city', d.city, 'bio', d.bio, 'languages', to_jsonb(d.languages),
        'yearsExperience', d.years_experience,
        'idNumber', d.id_number, 'idIssued', d.id_issued, 'idExpiry', d.id_expiry, 'policeIssued', d.police_issued,
        'licenceNumber', d.licence_number, 'licenceType', d.licence_type, 'licenceExpiry', d.licence_expiry,
        'bankName', d.bank_name, 'iban', d.iban, 'accountHolder', d.account_holder,
        'discountT1Pct', d.discount_t1_pct, 'discountT2Pct', d.discount_t2_pct,
        'nationalAddress', d.national_address,
        'declarationAt', d.declaration_at, 'submittedAt', d.submitted_at, 'reviewedAt', d.reviewed_at,
        'approvedAt', d.approved_at, 'adminNote', d.admin_note, 'createdAt', d.created_at,
        'email', (select email from auth.users where id = d.id),
        'phone', (select phone from public.profiles where id = d.id),
        'phoneVerified', (select phone_verified_at is not null from public.profiles where id = d.id))
      from public.drivers d where d.id = p_driver),
    'vehicle', (select jsonb_build_object(
        'type', v.type, 'make', v.make, 'model', v.model, 'year', v.year, 'color', v.color, 'seats', v.seats,
        'carCategory', v.car_category, 'busType', v.bus_type, 'ac', v.ac, 'gps', v.gps, 'cameras', v.cameras,
        'seatbelts', v.seatbelts, 'femaleAttendant', v.female_attendant, 'wheelchair', v.wheelchair,
        'plateDigits', v.plate_digits, 'plateLetters', v.plate_letters, 'otherFeatures', v.other_features)
      from public.vehicles v where v.driver_id = p_driver),
    'documents', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'kind', x.kind, 'bucket', x.bucket, 'path', x.path, 'expiry', x.expiry,
        'status', x.status, 'rejectReason', x.reject_reason, 'updatedAt', x.updated_at) order by x.kind)
      from public.driver_documents x where x.driver_id = p_driver), '[]'::jsonb),
    'pricing', coalesce((select jsonb_agg(jsonb_build_object(
        'serviceType', p.service_type, 'enabled', p.enabled, 'dailyH', p.daily_h, 'oneWayH', p.one_way_h,
        'perTripH', p.per_trip_h, 'maxChildren', p.max_children, 'attendantAvailable', p.attendant_available,
        'attendantFeeH', p.attendant_fee_h) order by p.service_type)
      from public.driver_pricing p where p.driver_id = p_driver), '[]'::jsonb),
    'hours', coalesce((select jsonb_agg(jsonb_build_object('dow', h.dow, 'startMin', h.start_min, 'endMin', h.end_min)
        order by h.dow, h.start_min)
      from public.working_hours h where h.driver_id = p_driver
        and h.valid_from = (select max(valid_from) from public.working_hours
                             where driver_id = p_driver and valid_from <= public.riyadh_today())), '[]'::jsonb),
    'futureHours', coalesce((select jsonb_agg(jsonb_build_object('validFrom', h.valid_from, 'dow', h.dow,
        'startMin', h.start_min, 'endMin', h.end_min) order by h.valid_from, h.dow, h.start_min)
      from public.working_hours h where h.driver_id = p_driver and h.valid_from > public.riyadh_today()), '[]'::jsonb),
    'requiredDocs', to_jsonb(public.required_doc_kinds(
        (select type from public.vehicles where driver_id = p_driver)))
  )
$function$;

create or replace function public.driver_save_application(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  d public.drivers%rowtype;
  s jsonb;
  v_type text;
  v_age int;
  v_year int := extract(year from public.riyadh_today())::int;
  v_editable boolean;
  r jsonb;
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  perform public.driver_get_application();
  select * into d from public.drivers where id = uid for update;
  -- After approval only prices, payout and hours stay editable here
  v_editable := d.status in ('draft', 'action_needed');

  if p ? 'personal' and v_editable then
    s := p -> 'personal';
    if s ->> 'dateOfBirth' is not null then
      v_age := extract(year from age(public.riyadh_today(), (s ->> 'dateOfBirth')::date))::int;
      if v_age < public.setting_num('min_driver_age', 25) then
        raise exception 'driver_too_young' using errcode = 'P0001', detail = public.setting_num('min_driver_age', 25)::text;
      end if;
    end if;
    update public.drivers set
      name_ar = nullif(trim(s ->> 'nameAr'), ''), name_en = nullif(trim(s ->> 'nameEn'), ''),
      gender = s ->> 'gender', date_of_birth = (s ->> 'dateOfBirth')::date,
      nationality = nullif(trim(s ->> 'nationality'), ''), city = nullif(trim(s ->> 'city'), ''),
      national_address = coalesce(nullif(upper(trim(s ->> 'nationalAddress')), ''), national_address),
      bio = nullif(trim(s ->> 'bio'), ''),
      languages = coalesce((select array_agg(x) from jsonb_array_elements_text(s -> 'languages') x), '{ar}'),
      years_experience = (s ->> 'yearsExperience')::smallint
    where id = uid;
    update public.profiles set full_name = coalesce(nullif(trim(s ->> 'nameEn'), ''), nullif(trim(s ->> 'nameAr'), ''), full_name) where id = uid;
  end if;

  if p ? 'identity' and v_editable then
    s := p -> 'identity';
    if (s ->> 'idExpiry')::date <= public.riyadh_today() then
      raise exception 'document_expired' using errcode = 'P0001', detail = 'id';
    end if;
    if (s ->> 'idIssued')::date > public.riyadh_today() then
      raise exception 'bad_issue_date' using errcode = 'P0001';
    end if;
    if (s ->> 'policeIssued')::date < public.riyadh_today() - 365 or (s ->> 'policeIssued')::date > public.riyadh_today() then
      raise exception 'police_too_old' using errcode = 'P0001';
    end if;
    update public.drivers set id_number = nullif(s ->> 'idNumber', ''), id_issued = (s ->> 'idIssued')::date,
      id_expiry = (s ->> 'idExpiry')::date, police_issued = (s ->> 'policeIssued')::date where id = uid;
  end if;

  if p ? 'licence' and v_editable then
    s := p -> 'licence';
    if (s ->> 'licenceExpiry')::date <= public.riyadh_today() then
      raise exception 'document_expired' using errcode = 'P0001', detail = 'licence';
    end if;
    update public.drivers set licence_number = nullif(s ->> 'licenceNumber', ''), licence_type = s ->> 'licenceType',
      licence_expiry = (s ->> 'licenceExpiry')::date where id = uid;
  end if;

  if p ? 'vehicle' and v_editable and nullif(p -> 'vehicle' ->> 'type', '') is not null then
    s := p -> 'vehicle';
    v_type := s ->> 'type';
    if (s ->> 'year')::int < v_year - public.setting_num('max_vehicle_age', 10) then
      raise exception 'vehicle_too_old' using errcode = 'P0001', detail = (v_year - public.setting_num('max_vehicle_age', 10))::text;
    end if;
    if exists (select 1 from public.vehicles where plate_digits = s ->> 'plateDigits'
                and plate_letters = s ->> 'plateLetters' and driver_id <> uid) then
      raise exception 'plate_taken' using errcode = 'P0001';
    end if;
    insert into public.vehicles (driver_id, type, make, model, year, color, seats, car_category, bus_type,
      ac, gps, cameras, seatbelts, female_attendant, wheelchair, plate_digits, plate_letters, other_features)
    values (uid, v_type, s ->> 'make', s ->> 'model', (s ->> 'year')::smallint, s ->> 'color',
      (s ->> 'seats')::smallint,
      case when v_type = 'car' then s ->> 'carCategory' end,
      case when v_type = 'bus' then s ->> 'busType' end,
      coalesce((s ->> 'ac')::boolean, true), coalesce((s ->> 'gps')::boolean, false),
      coalesce((s ->> 'cameras')::boolean, false), coalesce((s ->> 'seatbelts')::boolean, true),
      coalesce((s ->> 'femaleAttendant')::boolean, false), coalesce((s ->> 'wheelchair')::boolean, false),
      nullif(s ->> 'plateDigits', ''), nullif(s ->> 'plateLetters', ''), nullif(trim(s ->> 'otherFeatures'), ''))
    on conflict (driver_id) do update set other_features = excluded.other_features, type = excluded.type, make = excluded.make, model = excluded.model,
      year = excluded.year, color = excluded.color, seats = excluded.seats, car_category = excluded.car_category,
      bus_type = excluded.bus_type, ac = excluded.ac, gps = excluded.gps, cameras = excluded.cameras,
      seatbelts = excluded.seatbelts, female_attendant = excluded.female_attendant,
      wheelchair = excluded.wheelchair, plate_digits = excluded.plate_digits, plate_letters = excluded.plate_letters;
    -- Changing vehicle type drops prices for the other type
    delete from public.driver_pricing where driver_id = uid and
      ((v_type = 'car' and service_type in ('shared_bus', 'whole_bus')) or
       (v_type = 'bus' and service_type in ('shared_car', 'exclusive_car')));
  end if;

  if p ? 'pricing' then
    s := p -> 'pricing';
    v_type := (select type from public.vehicles where driver_id = uid);
    if v_type is null then raise exception 'vehicle_first' using errcode = 'P0001'; end if;
    delete from public.driver_pricing where driver_id = uid;
    insert into public.driver_pricing (driver_id, service_type, enabled, daily_h, one_way_h, per_trip_h,
      max_children, attendant_available, attendant_fee_h)
    select uid, x ->> 'serviceType', coalesce((x ->> 'enabled')::boolean, true), (x ->> 'dailyH')::bigint,
      (x ->> 'oneWayH')::bigint, (x ->> 'perTripH')::bigint, (x ->> 'maxChildren')::smallint,
      coalesce((x ->> 'attendantAvailable')::boolean, false), coalesce((x ->> 'attendantFeeH')::bigint, 0)
    from jsonb_array_elements(s -> 'types') x
    where (v_type = 'car' and x ->> 'serviceType' in ('shared_car', 'exclusive_car'))
       or (v_type = 'bus' and x ->> 'serviceType' in ('shared_bus', 'whole_bus'));
    if not exists (select 1 from public.driver_pricing where driver_id = uid and enabled) then
      raise exception 'pricing_required' using errcode = 'P0001';
    end if;
    update public.drivers set
      discount_t1_pct = coalesce((s ->> 'discountT1Pct')::smallint, discount_t1_pct),
      discount_t2_pct = coalesce((s ->> 'discountT2Pct')::smallint, discount_t2_pct)
    where id = uid;
  end if;

  if p ? 'payout' then
    s := p -> 'payout';
    if nullif(s ->> 'iban', '') is not null and not public.iban_valid(upper(replace(s ->> 'iban', ' ', ''))) then
      raise exception 'iban_invalid' using errcode = 'P0001';
    end if;
    update public.drivers set bank_name = nullif(trim(s ->> 'bankName'), ''),
      iban = nullif(upper(replace(s ->> 'iban', ' ', '')), ''), account_holder = nullif(trim(s ->> 'accountHolder'), '')
    where id = uid;
  end if;

  if p ? 'hours' and d.status in ('draft', 'action_needed') then
    -- Before approval there are no bookings, so hours simply replace
    delete from public.working_hours where driver_id = uid;
    insert into public.working_hours (driver_id, valid_from, dow, start_min, end_min)
    select uid, public.riyadh_today() - 1, (x ->> 'dow')::smallint, (x ->> 'startMin')::smallint, (x ->> 'endMin')::smallint
    from jsonb_array_elements(p -> 'hours') x
    on conflict do nothing;
  end if;

  if p ? 'step' then
    update public.drivers set wizard_step = greatest(wizard_step, least(7, (p ->> 'step')::smallint)) where id = uid;
  end if;

  return public.driver_bundle(uid);
end;
$function$;
