-- =============================================================================
-- Masar — Milestone 7: trip day, live tracking, ratings, admin tools
-- Run once in the Supabase SQL editor after 0001 and 0002. Safe to re-run.
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Settings: lead time before the first trip
-- ---------------------------------------------------------------------------

insert into public.settings (key, value) values ('min_lead_days', '2'::jsonb) on conflict (key) do nothing;

create or replace function public.pricing_settings()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'vatBp', round(public.setting_num('vat_rate', 0.15) * 10000)::int,
    'feeBp', round(public.setting_num('masar_fee_rate', 0.10) * 10000)::int,
    'vatOnFee', public.setting_bool('vat_on_fee', false),
    't1Days', public.setting_num('discount_t1_days', 10)::int,
    't2Days', public.setting_num('discount_t2_days', 20)::int,
    'cancelNoticeDays', public.setting_num('cancel_notice_days', 7)::int,
    'requestHoldHours', public.setting_num('request_hold_hours', 24)::int,
    'paymentHoldHours', public.setting_num('payment_hold_hours', 12)::int,
    'schoolWeekDays', public.setting_num('school_week_days', 5)::int,
    'minLeadDays', public.setting_num('min_lead_days', 2)::int,
    'holidays', coalesce(public.setting('holidays'), '[]'::jsonb),
    'today', public.riyadh_today(),
    'demoMode', public.setting_bool('demo_mode', true))
$$;

-- The driver has a day to answer and the parent hours to pay, so the first
-- trip can't be tomorrow.
create or replace function public.bookings_lead_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- Only bookings a parent makes in the app; seeded demo data is exempt
  if new.parent_id = auth.uid() and new.first_date < public.riyadh_today() + public.setting_num('min_lead_days', 2)::int then
    raise exception 'too_soon' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
drop trigger if exists bookings_lead on public.bookings;
create trigger bookings_lead before insert on public.bookings
  for each row execute function public.bookings_lead_guard();

create or replace function public.admin_save_settings(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  for k in select jsonb_object_keys(p) loop
    if k not in ('demo_mode', 'vat_rate', 'masar_fee_rate', 'vat_on_fee', 'discount_t1_days', 'discount_t1_pct',
                 'discount_t2_days', 'discount_t2_pct', 'request_hold_hours', 'payment_hold_hours', 'hold_cutoff_hours',
                 'schedule_notice_days', 'cancel_notice_days', 'max_vehicle_age', 'min_driver_age', 'wallet_demo_h',
                 'school_week_days', 'vat_number', 'holidays', 'min_lead_days') then
      raise exception 'bad_setting' using errcode = 'P0001', detail = k;
    end if;
    insert into public.settings (key, value) values (k, p -> k)
    on conflict (key) do update set value = excluded.value, updated_at = now();
  end loop;
  return public.admin_settings();
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin: verification queue counts only the documents this vehicle needs,
-- and shows how long each applicant has waited
-- ---------------------------------------------------------------------------

create or replace function public.admin_driver_queue()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', d.id, 'nameEn', d.name_en, 'nameAr', d.name_ar, 'gender', d.gender, 'city', d.city,
      'status', d.status, 'submittedAt', d.submitted_at, 'approvedAt', d.approved_at,
      'waitingDays', case when d.status in ('submitted', 'under_review') and d.submitted_at is not null
                          then public.riyadh_today() - (d.submitted_at at time zone 'Asia/Riyadh')::date end,
      'vehicleType', v.type, 'vehicle', concat_ws(' ', v.make, v.model, v.year),
      'docsTotal', cardinality(public.required_doc_kinds(v.type)),
      'docsApproved', (select count(distinct x.kind) from public.driver_documents x
                        where x.driver_id = d.id and x.status = 'approved' and x.kind = any (public.required_doc_kinds(v.type))),
      'docsRejected', (select count(distinct x.kind) from public.driver_documents x
                        where x.driver_id = d.id and x.status = 'rejected' and x.kind = any (public.required_doc_kinds(v.type))))
    order by case d.status when 'submitted' then 0 when 'under_review' then 1 when 'action_needed' then 2
                            when 'approved' then 3 when 'suspended' then 4 else 5 end, d.submitted_at nulls last)
    from public.drivers d left join public.vehicles v on v.driver_id = d.id), '[]'::jsonb);
end;
$$;

-- One "action needed" message per decision: an older unread one is replaced,
-- and the message names every document to fix.
create or replace function public.admin_decide_driver(p_driver uuid, p_decision text, p_note text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_type text := (select type from public.vehicles where driver_id = p_driver);
  v_rejected jsonb;
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  delete from public.notifications
   where user_id = p_driver and read_at is null and event in ('driver_action_needed', 'driver_approved');
  if p_decision = 'approve' then
    if exists (select 1 from unnest(public.required_doc_kinds(v_type)) k
               where not exists (select 1 from public.driver_documents x
                                  where x.driver_id = p_driver and x.kind = k and x.status = 'approved')) then
      raise exception 'documents_not_approved' using errcode = 'P0001';
    end if;
    update public.drivers set status = 'approved', approved_at = now(), reviewed_at = now(),
      admin_note = nullif(trim(p_note), '') where id = p_driver;
    perform public.notify(p_driver, 'driver_approved', '{}'::jsonb, '/driver');
  elsif p_decision = 'action_needed' then
    select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'reason', x.reject_reason) order by x.kind), '[]'::jsonb)
      into v_rejected
      from public.driver_documents x where x.driver_id = p_driver and x.status = 'rejected';
    -- Required documents never uploaded count as missing
    v_rejected := v_rejected || coalesce((select jsonb_agg(jsonb_build_object('kind', k, 'reason', 'missing'))
      from unnest(public.required_doc_kinds(v_type)) k
     where not exists (select 1 from public.driver_documents x where x.driver_id = p_driver and x.kind = k)), '[]'::jsonb);
    if jsonb_array_length(v_rejected) = 0 and nullif(trim(p_note), '') is null then
      raise exception 'nothing_to_fix' using errcode = 'P0001';
    end if;
    update public.drivers set status = 'action_needed', reviewed_at = now(), admin_note = nullif(trim(p_note), '')
     where id = p_driver;
    perform public.notify(p_driver, 'driver_action_needed',
      jsonb_build_object('note', nullif(trim(p_note), ''), 'documents', v_rejected,
                         'count', jsonb_array_length(v_rejected)), '/driver/join');
  elsif p_decision = 'suspend' then
    update public.drivers set status = 'suspended', reviewed_at = now(), admin_note = nullif(trim(p_note), '')
     where id = p_driver;
  elsif p_decision = 'under_review' then
    update public.drivers set status = 'under_review', reviewed_at = now() where id = p_driver;
  else
    raise exception 'bad_decision' using errcode = 'P0001';
  end if;
  return public.driver_bundle(p_driver);
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin: bookings with what was actually paid and refunded
-- ---------------------------------------------------------------------------

create or replace function public.admin_bookings()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  perform public.expire_stale();
  return coalesce((select jsonb_agg(public.booking_card(b.id) || jsonb_build_object(
      'feeH', b.fee_h, 'vatH', b.vat_h,
      'paidH', (select coalesce(sum(py.amount_h), 0) from public.payments py where py.booking_id = b.id and py.status = 'succeeded'),
      'refundedH', (select coalesce(sum(r.total_h), 0) from public.refunds r where r.booking_id = b.id),
      'paidAt', (select min(py.created_at) from public.payments py where py.booking_id = b.id and py.status = 'succeeded'),
      'parentName', (select full_name from public.profiles where id = b.parent_id),
      'parentPhone', (select phone from public.profiles where id = b.parent_id),
      'driverName', (select coalesce(dr.name_ar, dr.name_en) from public.drivers dr where dr.id = b.driver_id),
      'driverNameEn', (select coalesce(dr.name_en, dr.name_ar) from public.drivers dr where dr.id = b.driver_id),
      'respondedAt', b.responded_at, 'cancelledAt', b.cancelled_at, 'cancelReason', b.cancel_reason,
      'rejectReason', b.reject_reason,
      'payments', coalesce((select jsonb_agg(jsonb_build_object('method', py.method, 'amountH', py.amount_h,
                     'status', py.status, 'createdAt', py.created_at, 'last4', py.card_last4) order by py.created_at)
                   from public.payments py where py.booking_id = b.id), '[]'::jsonb),
      'invoices', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'number', i.number, 'kind', i.kind,
                     'totalH', i.total_h, 'issuedAt', i.issued_at) order by i.issued_at)
                   from public.invoices i where i.booking_id = b.id), '[]'::jsonb))
    order by b.created_at desc) from (select * from public.bookings order by created_at desc limit 300) b), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin: parents, services, activity
-- ---------------------------------------------------------------------------

create or replace function public.admin_parents()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', p.id, 'name', p.full_name, 'email', u.email, 'phone', p.phone, 'phoneVerified', p.phone_verified_at is not null,
      'onboarded', p.onboarding_completed_at is not null, 'createdAt', p.created_at,
      'children', (select count(*) from public.children c where c.parent_id = p.id),
      'addresses', (select count(*) from public.addresses a where a.parent_id = p.id),
      'city', (select a.city from public.addresses a where a.parent_id = p.id order by a.is_default desc, a.created_at limit 1),
      'bookings', (select count(*) from public.bookings b where b.parent_id = p.id),
      'activeBookings', (select count(*) from public.bookings b where b.parent_id = p.id and b.status = 'confirmed'),
      'paidH', (select coalesce(sum(py.amount_h), 0) from public.payments py where py.parent_id = p.id and py.status = 'succeeded'))
    order by p.created_at desc)
    from public.profiles p left join auth.users u on u.id = p.id where p.role = 'parent'), '[]'::jsonb);
end;
$$;

create or replace function public.admin_services()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', s.id, 'name', s.name, 'kind', s.kind, 'status', s.status, 'accepts', s.accepts,
      'createdAt', s.created_at, 'driverId', s.driver_id, 'driverStatus', d.status,
      'driverNameEn', coalesce(d.name_en, d.name_ar), 'driverNameAr', coalesce(d.name_ar, d.name_en),
      'vehicleType', (select type from public.vehicles where driver_id = d.id),
      'destination', (select jsonb_build_object('nameEn', x.name_en, 'nameAr', x.name_ar) from public.destinations x where x.id = s.destination_id),
      'seats', (select v.seats from public.service_version_on(s.id, public.riyadh_today()) v),
      'families', (select count(*) from public.bookings b where b.service_id = s.id and b.status = 'confirmed'),
      'coverage', (select count(*) from public.service_coverage c where c.service_id = s.id),
      'minDailyH', (select min(daily_h) from public.service_pricing sp where sp.service_id = s.id),
      'rating', (select round(avg(r.stars)::numeric, 1) from public.trip_ratings r join public.bookings b on b.id = r.booking_id where b.service_id = s.id),
      'ratings', (select count(*) from public.trip_ratings r join public.bookings b on b.id = r.booking_id where b.service_id = s.id))
    order by case s.status when 'active' then 0 when 'paused' then 1 else 2 end, s.created_at desc)
    from public.services s join public.drivers d on d.id = s.driver_id), '[]'::jsonb);
end;
$$;

create or replace function public.admin_set_service_status(p_id uuid, p_status text, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_driver uuid;
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  if p_status not in ('active', 'paused') then raise exception 'bad_status' using errcode = 'P0001'; end if;
  update public.services set status = p_status where id = p_id and status <> 'archived' returning driver_id into v_driver;
  if v_driver is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform public.notify(v_driver, case when p_status = 'paused' then 'service_paused_admin' else 'service_resumed_admin' end,
    jsonb_build_object('name', (select name from public.services where id = p_id), 'reason', nullif(trim(p_reason), '')),
    '/driver/services');
  return public.admin_services();
end;
$$;

-- ---------------------------------------------------------------------------
-- Trip day
-- ---------------------------------------------------------------------------

create table if not exists public.trips (
  id            uuid primary key default gen_random_uuid(),
  service_id    uuid not null references public.services (id) on delete cascade,
  driver_id     uuid not null references public.drivers (id) on delete cascade,
  date          date not null,
  leg           text not null check (leg in ('outbound', 'return')),
  status        text not null default 'live' check (status in ('live', 'done')),
  simulated     boolean not null default false,
  sim_speed     real not null default 20,
  planned_start_min smallint,
  planned_end_min   smallint,
  lat           double precision,
  lng           double precision,
  last_seen_at  timestamptz,
  started_at    timestamptz not null default now(),
  ended_at      timestamptz
);
-- One real trip per service, date and leg; a simulation can be replayed
create unique index if not exists trips_one_real on public.trips (service_id, date, leg) where not simulated;
create index if not exists trips_driver_idx on public.trips (driver_id, date);

-- What happened on a trip, with the planned minute beside the actual time
create table if not exists public.trip_events (
  id           bigserial primary key,
  trip_id      uuid not null references public.trips (id) on delete cascade,
  booking_id   uuid references public.bookings (id) on delete cascade,
  kind         text not null check (kind in ('started', 'near', 'arrived', 'boarded', 'absent', 'at_destination',
                                              'dropped', 'ended')),
  planned_min  smallint,
  late_min     smallint,
  lat          double precision,
  lng          double precision,
  at           timestamptz not null default now()
);
create unique index if not exists trip_events_once on public.trip_events (trip_id, coalesce(booking_id, '00000000-0000-0000-0000-000000000000'::uuid), kind);
create index if not exists trip_events_booking_idx on public.trip_events (booking_id, at desc);

-- A link a parent can send to someone else to follow today's trip
create table if not exists public.trip_shares (
  token       text primary key,
  booking_id  uuid not null references public.bookings (id) on delete cascade,
  created_by  uuid,
  expires_at  timestamptz not null,
  created_at  timestamptz not null default now()
);

create table if not exists public.trip_ratings (
  booking_id  uuid not null references public.bookings (id) on delete cascade,
  date        date not null,
  parent_id   uuid,
  stars       smallint not null check (stars between 1 and 5),
  tags        text[] not null default '{}',
  comment     text check (char_length(comment) <= 500),
  created_at  timestamptz not null default now(),
  primary key (booking_id, date)
);

-- Messages waiting to go out by WhatsApp/SMS (sent by /api/notify when Twilio is set up)
create table if not exists public.outbox (
  id          bigserial primary key,
  user_id     uuid references public.profiles (id) on delete cascade,
  trip_id     uuid references public.trips (id) on delete cascade,
  phone       text not null,
  body        text not null,
  sent_at     timestamptz,
  error       text,
  created_at  timestamptz not null default now()
);
create index if not exists outbox_trip_idx on public.outbox (trip_id) where sent_at is null;

alter table public.trips        enable row level security;
alter table public.trip_events  enable row level security;
alter table public.trip_shares  enable row level security;
alter table public.trip_ratings enable row level security;
alter table public.outbox       enable row level security;
revoke all on public.trips, public.trip_events, public.trip_shares, public.trip_ratings, public.outbox from anon, authenticated;

-- Minutes after midnight, Riyadh time
create or replace function public.riyadh_min(p_ts timestamptz)
returns int language sql immutable set search_path = '' as $$
  select (extract(hour from p_ts at time zone 'Asia/Riyadh') * 60 + extract(minute from p_ts at time zone 'Asia/Riyadh'))::int
$$;

-- The passengers of one leg on one date, in the order the driver meets them
create or replace function public.trip_stops(p_service uuid, p_date date, p_leg text)
returns jsonb language sql stable security definer set search_path = '' as $$
  with v as (select * from public.service_version_on(p_service, p_date)),
  rows as (
    select b.id, b.code, b.parent_id, b.pickup, b.est_pickup_min, bd.state,
      case when p_leg = 'outbound' then coalesce(b.est_pickup_min, v.pickup_start_min)
           else v.return_depart_min + greatest(0, coalesce(v.arrive_min - b.est_pickup_min, 10)) end as planned
    from public.bookings b
    join public.booking_dates bd on bd.booking_id = b.id and bd.date = p_date
    cross join v
    where b.service_id = p_service and b.status in ('confirmed', 'completed')
      and bd.state in ('scheduled', 'completed', 'absent')
      and (b.legs = 'both' or b.legs = p_leg)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'bookingId', r.id, 'code', r.code, 'plannedMin', r.planned, 'dateState', r.state,
      'lat', (r.pickup ->> 'lat')::float8, 'lng', (r.pickup ->> 'lng')::float8,
      'label', coalesce(r.pickup ->> 'customLabel', r.pickup ->> 'label'),
      'district', r.pickup ->> 'district',
      'parentName', (select split_part(coalesce(full_name, ''), ' ', 1) from public.profiles where id = r.parent_id),
      'parentPhone', (select phone from public.profiles where id = r.parent_id),
      'children', coalesce((select jsonb_agg(jsonb_build_object('firstName', bc.first_name, 'gender', bc.gender, 'age', bc.age))
                    from public.booking_children bc where bc.booking_id = r.id), '[]'::jsonb))
    order by r.planned, r.code), '[]'::jsonb)
  from rows r
$$;

create or replace function public.trip_json(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', t.id, 'status', t.status, 'simulated', t.simulated, 'leg', t.leg, 'date', t.date,
    'lat', t.lat, 'lng', t.lng, 'lastSeenAt', t.last_seen_at, 'startedAt', t.started_at, 'endedAt', t.ended_at,
    'plannedStartMin', t.planned_start_min, 'plannedEndMin', t.planned_end_min,
    'events', coalesce((select jsonb_agg(jsonb_build_object('bookingId', e.booking_id, 'kind', e.kind,
        'plannedMin', e.planned_min, 'lateMin', e.late_min, 'at', e.at) order by e.at, e.id)
      from public.trip_events e where e.trip_id = t.id), '[]'::jsonb))
  from public.trips t where t.id = p_trip
$$;

-- The driver's legs for a date: every service with passengers that day
create or replace function public.driver_today(p_date date default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  d date := coalesce(p_date, public.riyadh_today());
  out jsonb := '[]'::jsonb;
  s record;
  v public.service_versions%rowtype;
  v_leg text;
  stops jsonb;
  trip uuid;
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.drivers where id = uid) then raise exception 'not_driver' using errcode = 'P0001'; end if;
  for s in select sv.*, x.name_en dest_en, x.name_ar dest_ar, x.lat dest_lat, x.lng dest_lng
             from public.services sv join public.destinations x on x.id = sv.destination_id
            where sv.driver_id = uid and sv.status <> 'archived' order by sv.name loop
    v := public.service_version_on(s.id, d);
    if v.service_id is null then continue; end if;
    foreach v_leg in array array['outbound', 'return'] loop
      if (v_leg = 'outbound' and not v.outbound) or (v_leg = 'return' and not v.return_trip) then continue; end if;
      stops := public.trip_stops(s.id, d, v_leg);
      trip := null;
      select t.id into trip from public.trips t where t.service_id = s.id and t.date = d and t.leg = v_leg
       order by t.simulated, t.started_at desc limit 1;
      if jsonb_array_length(stops) = 0 and trip is null then continue; end if;
      out := out || jsonb_build_object(
        'serviceId', s.id, 'serviceName', s.name, 'leg', v_leg, 'date', d,
        'plannedStartMin', case when v_leg = 'outbound' then v.pickup_start_min else v.return_depart_min end,
        'plannedEndMin', case when v_leg = 'outbound' then v.arrive_min else v.return_end_min end,
        'start', jsonb_build_object('lat', s.start_lat, 'lng', s.start_lng),
        'destination', jsonb_build_object('nameEn', s.dest_en, 'nameAr', s.dest_ar, 'lat', s.dest_lat, 'lng', s.dest_lng),
        'path', s.path, 'stops', stops,
        'vehicleType', (select type from public.vehicles where driver_id = uid),
        'trip', case when trip is null then null else public.trip_json(trip) end);
    end loop;
  end loop;
  return jsonb_build_object('date', d, 'today', public.riyadh_today(), 'legs', out,
    'nextDate', (select min(bd.date) from public.booking_dates bd join public.bookings b on b.id = bd.booking_id
                  where b.driver_id = uid and b.status = 'confirmed' and bd.state = 'scheduled' and bd.date > d));
end;
$$;

-- Tell a parent, in the app and (if a phone is on file) by WhatsApp
create or replace function public.trip_notify(p_trip uuid, p_booking uuid, p_event text, p_data jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  p public.profiles%rowtype;
  v_kids text;
  v_driver text;
  v_dest text;
  v_body text;
  ar boolean;
begin
  select pr.* into p from public.profiles pr join public.bookings b on b.parent_id = pr.id where b.id = p_booking;
  if p.id is null then return; end if;
  ar := p.preferred_locale = 'ar';
  select string_agg(first_name, case when ar then ' و' else ' & ' end) into v_kids from public.booking_children where booking_id = p_booking;
  select case when ar then split_part(coalesce(dr.name_ar, dr.name_en), ' ', 1) else split_part(coalesce(dr.name_en, dr.name_ar), ' ', 1) end
    into v_driver from public.trips t join public.drivers dr on dr.id = t.driver_id where t.id = p_trip;
  select case when ar then x.name_ar else x.name_en end into v_dest
    from public.trips t join public.services s on s.id = t.service_id join public.destinations x on x.id = s.destination_id where t.id = p_trip;
  perform public.notify(p.id, p_event, coalesce(p_data, '{}'::jsonb) || jsonb_build_object(
      'children', (select string_agg(first_name, ' & ') from public.booking_children where booking_id = p_booking),
      'childrenAr', (select string_agg(first_name, ' و') from public.booking_children where booking_id = p_booking),
      'driver', (select split_part(coalesce(dr.name_en, dr.name_ar), ' ', 1) from public.trips t join public.drivers dr on dr.id = t.driver_id where t.id = p_trip),
      'driverAr', (select split_part(coalesce(dr.name_ar, dr.name_en), ' ', 1) from public.trips t join public.drivers dr on dr.id = t.driver_id where t.id = p_trip),
      'dest', (select x.name_en from public.trips t join public.services s on s.id = t.service_id join public.destinations x on x.id = s.destination_id where t.id = p_trip),
      'destAr', (select x.name_ar from public.trips t join public.services s on s.id = t.service_id join public.destinations x on x.id = s.destination_id where t.id = p_trip),
      'bookingId', p_booking),
    '/track?b=' || p_booking);
  if p.phone is null then return; end if;
  v_body := case p_event
    when 'trip_started' then case when ar then 'مسار: انطلق ' || v_driver || ' في رحلة ' || v_kids || '.' else 'Masar: ' || v_driver || ' has set off on ' || v_kids || '''s trip.' end
    when 'trip_near' then case when ar then 'مسار: ' || v_driver || ' على بعد دقائق من منزلك. جهّز ' || v_kids || '.' else 'Masar: ' || v_driver || ' is a few minutes away. Please get ' || v_kids || ' ready.' end
    when 'trip_arrived' then case when ar then 'مسار: وصل ' || v_driver || ' إلى بابك.' else 'Masar: ' || v_driver || ' has arrived at your door.' end
    when 'trip_boarded' then case when ar then 'مسار: ركب ' || v_kids || ' مع ' || v_driver || '.' else 'Masar: ' || v_kids || ' got in with ' || v_driver || '.' end
    when 'trip_absent' then case when ar then 'مسار: سجّل ' || v_driver || ' غياب ' || v_kids || ' اليوم.' else 'Masar: ' || v_driver || ' marked ' || v_kids || ' absent today.' end
    when 'trip_at_destination' then case when ar then 'مسار: وصل ' || v_kids || ' إلى ' || v_dest || ' بسلامة.' else 'Masar: ' || v_kids || ' arrived safely at ' || v_dest || '.' end
    when 'trip_dropped' then case when ar then 'مسار: وصل ' || v_kids || ' إلى المنزل بسلامة.' else 'Masar: dropped off at home: ' || v_kids || '.' end
    else null end;
  if v_body is not null then
    insert into public.outbox (user_id, trip_id, phone, body) values (p.id, p_trip, p.phone, v_body);
  end if;
end;
$$;

create or replace function public.driver_trip(p_trip uuid)
returns public.trips language plpgsql stable security definer set search_path = '' as $$
declare t public.trips%rowtype;
begin
  select * into t from public.trips where id = p_trip;
  if t.id is null or t.driver_id <> auth.uid() then raise exception 'not_found' using errcode = 'P0001'; end if;
  return t;
end;
$$;

-- The trip's clock. A simulation is played as if it set off on schedule and
-- runs fast (sim_speed x real time) so its times and delays read like a real day.
create or replace function public.trip_now(p_trip uuid)
returns timestamptz language sql stable security definer set search_path = '' as $$
  select case when t.simulated and t.planned_start_min is not null
    then (t.date + make_interval(mins => t.planned_start_min)) at time zone 'Asia/Riyadh'
         + (now() - t.started_at) * t.sim_speed
    else now() end
  from public.trips t where t.id = p_trip
$$;

create or replace function public.trip_event(p_trip uuid, p_booking uuid, p_kind text, p_planned int, p_lat float8, p_lng float8)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_at timestamptz := coalesce(public.trip_now(p_trip), now());
  v_late int;
begin
  v_late := case when p_planned is null then null else public.riyadh_min(v_at) - p_planned end;
  insert into public.trip_events (trip_id, booking_id, kind, planned_min, late_min, lat, lng, at)
  values (p_trip, p_booking, p_kind, p_planned, v_late, p_lat, p_lng, v_at)
  on conflict do nothing;
  return found;
end;
$$;

drop function if exists public.start_trip(uuid, date, text, boolean);
create or replace function public.start_trip(p_service uuid, p_date date, p_leg text, p_simulated boolean default false,
                                             p_sim_seconds int default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  s public.services%rowtype;
  v public.service_versions%rowtype;
  stops jsonb;
  st jsonb;
  v_trip uuid;
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  select * into s from public.services where id = p_service and driver_id = uid;
  if s.id is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_leg not in ('outbound', 'return') then raise exception 'bad_leg' using errcode = 'P0001'; end if;
  -- A real trip only runs today; a simulation can show any day
  if not p_simulated and p_date <> public.riyadh_today() then raise exception 'not_today' using errcode = 'P0001'; end if;
  v := public.service_version_on(p_service, p_date);
  stops := public.trip_stops(p_service, p_date, p_leg);
  if jsonb_array_length(stops) = 0 then raise exception 'no_passengers' using errcode = 'P0001'; end if;
  if p_simulated then
    -- One simulation per service at a time
    delete from public.trips where service_id = p_service and simulated;
  elsif exists (select 1 from public.trips where service_id = p_service and date = p_date and leg = p_leg and not simulated) then
    raise exception 'trip_already_started' using errcode = 'P0001';
  end if;
  insert into public.trips (service_id, driver_id, date, leg, simulated, sim_speed, planned_start_min, planned_end_min,
                            lat, lng, last_seen_at)
  values (p_service, uid, p_date, p_leg, p_simulated,
          -- Fit the planned trip length into the time the simulation will take
          greatest(5, least(120, coalesce(
            60.0 * (case when p_leg = 'outbound' then v.arrive_min - v.pickup_start_min else v.return_end_min - v.return_depart_min end)
              / nullif(p_sim_seconds, 0), 20))),
          case when p_leg = 'outbound' then v.pickup_start_min else v.return_depart_min end,
          case when p_leg = 'outbound' then v.arrive_min else v.return_end_min end,
          case when p_leg = 'outbound' then s.start_lat else (select lat from public.destinations where id = s.destination_id) end,
          case when p_leg = 'outbound' then s.start_lng else (select lng from public.destinations where id = s.destination_id) end,
          null)
  returning id into v_trip;
  update public.trips set last_seen_at = public.trip_now(v_trip) where id = v_trip;
  perform public.trip_event(v_trip, null, 'started',
    case when p_leg = 'outbound' then v.pickup_start_min else v.return_depart_min end, null, null);
  for st in select * from jsonb_array_elements(stops) loop
    if st ->> 'dateState' = 'absent' then continue; end if;
    perform public.trip_notify(v_trip, (st ->> 'bookingId')::uuid, 'trip_started',
      jsonb_build_object('leg', p_leg, 'tripId', v_trip, 'simulated', p_simulated));
  end loop;
  return public.trip_json(v_trip);
end;
$$;

-- The driver's phone (or the simulator) reports where the vehicle is. Being
-- near or at a stop, or at the destination, raises the events by itself.
create or replace function public.post_position(p_trip uuid, p_lat float8, p_lng float8)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  t public.trips%rowtype := public.driver_trip(p_trip);
  st jsonb;
  dist float8;
  dest record;
  b uuid;
  boarded boolean;
begin
  if t.status <> 'live' then return public.trip_json(p_trip); end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'bad_position' using errcode = 'P0001';
  end if;
  update public.trips set lat = p_lat, lng = p_lng, last_seen_at = public.trip_now(p_trip) where id = p_trip;
  for st in select * from jsonb_array_elements(public.trip_stops(t.service_id, t.date, t.leg)) loop
    b := (st ->> 'bookingId')::uuid;
    if st ->> 'dateState' = 'absent' then continue; end if;
    if exists (select 1 from public.trip_events where trip_id = p_trip and booking_id = b and kind in ('absent', 'dropped')) then continue; end if;
    dist := public.geo_dist_m(p_lat, p_lng, (st ->> 'lat')::float8, (st ->> 'lng')::float8);
    boarded := exists (select 1 from public.trip_events where trip_id = p_trip and booking_id = b and kind = 'boarded');
    -- Outbound: heading to the child's home. Return: heading home with the child aboard.
    if (t.leg = 'outbound' and not boarded) or (t.leg = 'return' and boarded) then
      if dist < 1500 and public.trip_event(p_trip, b, 'near', (st ->> 'plannedMin')::int - 5, p_lat, p_lng) then
        perform public.trip_notify(p_trip, b, 'trip_near', jsonb_build_object('leg', t.leg, 'tripId', p_trip));
      end if;
      if dist < 120 and public.trip_event(p_trip, b, 'arrived', (st ->> 'plannedMin')::int, p_lat, p_lng) then
        perform public.trip_notify(p_trip, b, 'trip_arrived', jsonb_build_object('leg', t.leg, 'tripId', p_trip));
      end if;
    end if;
  end loop;
  -- Outbound: reaching the school drops everyone on board
  if t.leg = 'outbound' then
    select x.lat, x.lng into dest from public.services s join public.destinations x on x.id = s.destination_id where s.id = t.service_id;
    if dest.lat is not null and public.geo_dist_m(p_lat, p_lng, dest.lat, dest.lng) < 200 then
      if public.trip_event(p_trip, null, 'at_destination', t.planned_end_min, p_lat, p_lng) then
        for b in select e.booking_id from public.trip_events e where e.trip_id = p_trip and e.kind = 'boarded' loop
          if public.trip_event(p_trip, b, 'dropped', t.planned_end_min, p_lat, p_lng) then
            perform public.trip_notify(p_trip, b, 'trip_at_destination', jsonb_build_object('leg', t.leg, 'tripId', p_trip));
          end if;
        end loop;
      end if;
    end if;
  end if;
  return public.trip_json(p_trip);
end;
$$;

-- The driver marks a child boarded, absent or dropped off
create or replace function public.mark_passenger(p_trip uuid, p_booking uuid, p_kind text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  t public.trips%rowtype := public.driver_trip(p_trip);
  st jsonb;
  v_planned int;
begin
  if t.status <> 'live' then raise exception 'trip_ended' using errcode = 'P0001'; end if;
  if p_kind not in ('boarded', 'absent', 'dropped') then raise exception 'bad_kind' using errcode = 'P0001'; end if;
  select x into st from jsonb_array_elements(public.trip_stops(t.service_id, t.date, t.leg)) x
   where (x ->> 'bookingId')::uuid = p_booking;
  if st is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_kind = 'dropped' and not exists (select 1 from public.trip_events where trip_id = p_trip and booking_id = p_booking and kind = 'boarded') then
    raise exception 'not_boarded' using errcode = 'P0001';
  end if;
  if p_kind = 'boarded' and exists (select 1 from public.trip_events where trip_id = p_trip and booking_id = p_booking and kind = 'absent') then
    delete from public.trip_events where trip_id = p_trip and booking_id = p_booking and kind = 'absent';
  end if;
  v_planned := case when p_kind = 'dropped' and t.leg = 'outbound' then t.planned_end_min else (st ->> 'plannedMin')::int end;
  if public.trip_event(p_trip, p_booking, p_kind, v_planned, t.lat, t.lng) then
    perform public.trip_notify(p_trip, p_booking,
      case p_kind when 'boarded' then 'trip_boarded' when 'absent' then 'trip_absent'
                  else case when t.leg = 'outbound' then 'trip_at_destination' else 'trip_dropped' end end,
      jsonb_build_object('leg', t.leg, 'tripId', p_trip));
    if p_kind = 'absent' and not t.simulated then
      update public.booking_dates set state = 'absent' where booking_id = p_booking and date = t.date and state = 'scheduled';
    end if;
  end if;
  return public.trip_json(p_trip);
end;
$$;

create or replace function public.end_trip(p_trip uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  t public.trips%rowtype := public.driver_trip(p_trip);
  b uuid;
begin
  if t.status = 'done' then return public.trip_json(p_trip); end if;
  -- Anyone still on board is dropped when the trip ends
  for b in select e.booking_id from public.trip_events e where e.trip_id = p_trip and e.kind = 'boarded'
            and not exists (select 1 from public.trip_events x where x.trip_id = p_trip and x.booking_id = e.booking_id and x.kind = 'dropped') loop
    if public.trip_event(p_trip, b, 'dropped', t.planned_end_min, t.lat, t.lng) then
      perform public.trip_notify(p_trip, b, case when t.leg = 'outbound' then 'trip_at_destination' else 'trip_dropped' end,
        jsonb_build_object('leg', t.leg, 'tripId', p_trip));
    end if;
  end loop;
  perform public.trip_event(p_trip, null, 'ended', t.planned_end_min, t.lat, t.lng);
  update public.trips set status = 'done', ended_at = public.trip_now(p_trip) where id = p_trip;
  -- A day is complete once its last leg has run
  if not t.simulated then
    update public.booking_dates bd set state = 'completed'
      from public.bookings bk
     where bk.id = bd.booking_id and bd.date = t.date and bd.state = 'scheduled'
       and bk.service_id = t.service_id
       and ((t.leg = 'return' and bk.legs in ('both', 'return')) or (t.leg = 'outbound' and bk.legs = 'outbound'))
       and exists (select 1 from public.trip_events e where e.trip_id = p_trip and e.booking_id = bk.id and e.kind = 'dropped');
  end if;
  return public.trip_json(p_trip);
end;
$$;

-- Punctuality: each stop's planned minute against when it happened
create or replace function public.driver_punctuality(p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  return jsonb_build_object(
    'onTimePct', (select round(100.0 * count(*) filter (where e.late_min <= 3) / nullif(count(*), 0))
                    from public.trip_events e join public.trips t on t.id = e.trip_id
                   where t.driver_id = uid and e.kind in ('arrived', 'at_destination') and e.late_min is not null
                     and t.date > public.riyadh_today() - p_days),
    'avgLateMin', (select round(avg(greatest(e.late_min, 0))::numeric, 1)
                    from public.trip_events e join public.trips t on t.id = e.trip_id
                   where t.driver_id = uid and e.kind in ('arrived', 'at_destination') and e.late_min is not null
                     and t.date > public.riyadh_today() - p_days),
    'rating', (select round(avg(r.stars)::numeric, 1) from public.trip_ratings r join public.bookings b on b.id = r.booking_id where b.driver_id = uid),
    'ratings', (select count(*) from public.trip_ratings r join public.bookings b on b.id = r.booking_id where b.driver_id = uid),
    'log', coalesce((select jsonb_agg(x order by x ->> 'at' desc) from (
        select jsonb_build_object('date', t.date, 'leg', t.leg, 'simulated', t.simulated, 'kind', e.kind,
          'code', (select code from public.bookings where id = e.booking_id),
          'children', (select string_agg(first_name, ', ') from public.booking_children where booking_id = e.booking_id),
          'plannedMin', e.planned_min, 'lateMin', e.late_min, 'at', e.at) x
          from public.trip_events e join public.trips t on t.id = e.trip_id
         where t.driver_id = uid and e.kind in ('started', 'arrived', 'boarded', 'at_destination', 'dropped')
           and e.planned_min is not null
         order by e.at desc limit 60) q), '[]'::jsonb));
end;
$$;

-- ---------------------------------------------------------------------------
-- Parent: follow the trip, share it, rate it
-- ---------------------------------------------------------------------------

-- What a parent (or someone holding their share link) sees: the vehicle,
-- the route, their own stop and their own child's events, never other families'.
create or replace function public.trip_view(p_booking uuid, p_shared boolean)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  b public.bookings%rowtype;
  s public.services%rowtype;
  t public.trips%rowtype;
  v public.service_versions%rowtype;
  d date := public.riyadh_today();
  my jsonb;
begin
  select * into b from public.bookings where id = p_booking;
  select * into s from public.services where id = b.service_id;
  -- The live trip, else today's latest, else the last simulation
  select * into t from public.trips where service_id = b.service_id
     and exists (select 1 from jsonb_array_elements(public.trip_stops(service_id, date, leg)) x where (x ->> 'bookingId')::uuid = b.id)
   order by (status = 'live' and (simulated or last_seen_at > now() - interval '2 hours')) desc, (date = d) desc, started_at desc limit 1;
  v := public.service_version_on(b.service_id, coalesce(t.date, d));
  if t.id is not null then
    select x into my from jsonb_array_elements(public.trip_stops(t.service_id, t.date, t.leg)) x where (x ->> 'bookingId')::uuid = b.id;
  end if;
  return jsonb_build_object(
    'bookingId', b.id, 'code', b.code, 'status', b.status, 'legs', b.legs, 'shared', p_shared,
    'children', coalesce((select jsonb_agg(jsonb_build_object('firstName', first_name, 'gender', gender)) from public.booking_children where booking_id = b.id), '[]'::jsonb),
    'pickup', jsonb_build_object('lat', (b.pickup ->> 'lat')::float8, 'lng', (b.pickup ->> 'lng')::float8),
    'serviceName', s.name, 'path', s.path,
    'destination', (select jsonb_build_object('nameEn', name_en, 'nameAr', name_ar, 'lat', lat, 'lng', lng) from public.destinations where id = s.destination_id),
    'schedule', jsonb_build_object('pickupMin', coalesce(b.est_pickup_min, v.pickup_start_min), 'arriveMin', v.arrive_min,
                                   'returnDepartMin', v.return_depart_min, 'returnEndMin', v.return_end_min),
    'driver', (select jsonb_build_object('firstNameEn', split_part(coalesce(dr.name_en, dr.name_ar), ' ', 1),
                 'firstNameAr', split_part(coalesce(dr.name_ar, dr.name_en), ' ', 1), 'photo', (select case when x.bucket = 'demo' then x.path else x.bucket || '/' || x.path end
                   from public.driver_documents x where x.driver_id = dr.id and x.kind = 'profile_photo' and x.status = 'approved' limit 1),
                 'phone', case when p_shared then null else (select phone from public.profiles where id = dr.id) end,
                 'vehicle', (select jsonb_build_object('type', vh.type, 'make', vh.make, 'model', vh.model, 'color', vh.color,
                     'plateDigits', vh.plate_digits, 'plateLetters', vh.plate_letters) from public.vehicles vh where vh.driver_id = dr.id))
               from public.drivers dr where dr.id = b.driver_id),
    'myStop', my,
    'rated', (select jsonb_build_object('stars', stars, 'comment', comment) from public.trip_ratings where booking_id = b.id and date = coalesce(t.date, d)),
    'trip', case when t.id is null then null else
      jsonb_build_object('id', t.id, 'status', t.status, 'simulated', t.simulated, 'leg', t.leg, 'date', t.date,
        'lat', t.lat, 'lng', t.lng, 'lastSeenAt', t.last_seen_at, 'startedAt', t.started_at, 'endedAt', t.ended_at,
        'plannedStartMin', t.planned_start_min, 'plannedEndMin', t.planned_end_min,
        'events', coalesce((select jsonb_agg(jsonb_build_object('bookingId', e.booking_id, 'kind', e.kind,
            'plannedMin', e.planned_min, 'lateMin', e.late_min, 'at', e.at) order by e.at, e.id)
          from public.trip_events e where e.trip_id = t.id and (e.booking_id is null or e.booking_id = b.id)), '[]'::jsonb)) end);
end;
$$;

create or replace function public.trip_live(p_booking uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.bookings where id = p_booking and (parent_id = auth.uid() or public.is_admin())) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  return public.trip_view(p_booking, false);
end;
$$;

create or replace function public.share_trip(p_booking uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_token text; v_exp timestamptz;
begin
  if not exists (select 1 from public.bookings where id = p_booking and parent_id = auth.uid() and status in ('confirmed', 'completed')) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  -- Valid until the end of today, Riyadh time
  v_exp := ((public.riyadh_today() + 1)::timestamp at time zone 'Asia/Riyadh');
  select token into v_token from public.trip_shares where booking_id = p_booking and expires_at = v_exp;
  if v_token is null then
    v_token := replace(gen_random_uuid()::text, '-', '');
    insert into public.trip_shares (token, booking_id, created_by, expires_at) values (v_token, p_booking, auth.uid(), v_exp);
  end if;
  return jsonb_build_object('token', v_token, 'expiresAt', v_exp);
end;
$$;

create or replace function public.track_shared(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_booking uuid;
begin
  select booking_id into v_booking from public.trip_shares where token = p_token and expires_at > now();
  if v_booking is null then raise exception 'link_expired' using errcode = 'P0001'; end if;
  return public.trip_view(v_booking, true);
end;
$$;

create or replace function public.rate_trip(p_booking uuid, p_date date, p_stars int, p_tags text[], p_comment text)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.bookings where id = p_booking and parent_id = auth.uid()) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.trips t where t.date = p_date and t.service_id = (select service_id from public.bookings where id = p_booking)) then
    raise exception 'no_trip' using errcode = 'P0001';
  end if;
  insert into public.trip_ratings (booking_id, date, parent_id, stars, tags, comment)
  values (p_booking, p_date, auth.uid(), greatest(1, least(5, p_stars)), coalesce(p_tags, '{}'), nullif(trim(p_comment), ''))
  on conflict (booking_id, date) do update set stars = excluded.stars, tags = excluded.tags, comment = excluded.comment, created_at = now();
  if p_stars <= 2 then
    perform public.notify_admins('low_rating', jsonb_build_object('code', (select code from public.bookings where id = p_booking),
      'stars', p_stars, 'comment', nullif(trim(p_comment), '')), '/admin/feedback');
  end if;
  return jsonb_build_object('stars', p_stars, 'comment', nullif(trim(p_comment), ''));
end;
$$;

-- ---------------------------------------------------------------------------
-- WhatsApp outbox: the driver's app asks the server to send what its trip
-- produced. Only the trip's own driver can read or mark its messages.
-- ---------------------------------------------------------------------------

create or replace function public.trip_outbox(p_trip uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare t public.trips%rowtype := public.driver_trip(p_trip);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'phone', phone, 'body', body) order by id)
    from public.outbox where trip_id = t.id and sent_at is null and error is null and created_at > now() - interval '30 minutes'), '[]'::jsonb);
end;
$$;

create or replace function public.outbox_done(p_trip uuid, p_ids bigint[], p_error text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare t public.trips%rowtype := public.driver_trip(p_trip);
begin
  update public.outbox set sent_at = case when p_error is null then now() end, error = p_error
   where trip_id = t.id and id = any (p_ids);
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin: trips, feedback and the activity log
-- ---------------------------------------------------------------------------

create or replace function public.admin_feedback()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  return jsonb_build_object(
    'avg', (select round(avg(stars)::numeric, 1) from public.trip_ratings),
    'count', (select count(*) from public.trip_ratings),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('bookingId', r.booking_id, 'code', b.code, 'date', r.date,
        'stars', r.stars, 'tags', r.tags, 'comment', r.comment, 'createdAt', r.created_at,
        'parentName', (select full_name from public.profiles where id = r.parent_id),
        'driverNameEn', (select coalesce(name_en, name_ar) from public.drivers where id = b.driver_id),
        'driverNameAr', (select coalesce(name_ar, name_en) from public.drivers where id = b.driver_id),
        'serviceName', (select name from public.services where id = b.service_id))
      order by r.stars, r.created_at desc) from public.trip_ratings r join public.bookings b on b.id = r.booking_id), '[]'::jsonb));
end;
$$;

create or replace function public.admin_activity(p_limit int default 120)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  return jsonb_build_object(
    'live', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'serviceName', s.name, 'leg', t.leg, 'simulated', t.simulated,
        'driverNameEn', coalesce(d.name_en, d.name_ar), 'driverNameAr', coalesce(d.name_ar, d.name_en),
        'startedAt', t.started_at, 'lastSeenAt', t.last_seen_at, 'lat', t.lat, 'lng', t.lng))
      from public.trips t join public.services s on s.id = t.service_id join public.drivers d on d.id = t.driver_id
      where t.status = 'live' and t.started_at > now() - interval '6 hours'), '[]'::jsonb),
    'outbox', jsonb_build_object('sent', (select count(*) from public.outbox where sent_at is not null),
                                 'waiting', (select count(*) from public.outbox where sent_at is null and error is null),
                                 'failed', (select count(*) from public.outbox where error is not null)),
    'rows', coalesce((select jsonb_agg(x order by (x ->> 'at') desc) from (
      select * from (
        select jsonb_build_object('at', b.created_at, 'kind', 'booking_requested', 'ref', b.code, 'actor', 'parent', 'amountH', b.total_h) x from public.bookings b
        union all
        select jsonb_build_object('at', b.responded_at, 'kind', case when b.status = 'rejected' then 'booking_rejected' else 'booking_accepted' end, 'ref', b.code, 'actor', 'driver') from public.bookings b where b.responded_at is not null
        union all
        select jsonb_build_object('at', b.cancelled_at, 'kind', 'booking_cancelled', 'ref', b.code, 'actor', b.cancelled_by) from public.bookings b where b.cancelled_at is not null
        union all
        select jsonb_build_object('at', py.created_at, 'kind', 'payment_' || py.status, 'ref', (select code from public.bookings where id = py.booking_id), 'actor', 'parent', 'amountH', py.amount_h, 'method', py.method) from public.payments py
        union all
        select jsonb_build_object('at', r.created_at, 'kind', 'refund', 'ref', (select code from public.bookings where id = r.booking_id), 'actor', r.initiated_by, 'amountH', r.total_h) from public.refunds r
        union all
        select jsonb_build_object('at', d.submitted_at, 'kind', 'driver_submitted', 'ref', coalesce(d.name_en, d.name_ar), 'actor', 'driver') from public.drivers d where d.submitted_at is not null
        union all
        select jsonb_build_object('at', d.reviewed_at, 'kind', 'driver_' || d.status, 'ref', coalesce(d.name_en, d.name_ar), 'actor', 'admin') from public.drivers d where d.reviewed_at is not null
        union all
        select jsonb_build_object('at', t.started_at, 'kind', case when t.simulated then 'trip_simulated' else 'trip_started' end, 'ref', s.name, 'actor', 'driver') from public.trips t join public.services s on s.id = t.service_id
        union all
        select jsonb_build_object('at', pr.run_at, 'kind', 'payout_run', 'ref', pr.n::text, 'actor', 'admin', 'amountH', pr.total_h) from (select created_at run_at, count n, total_h from public.payout_runs) pr
        union all
        select jsonb_build_object('at', o.created_at, 'kind', case when o.error is not null then 'whatsapp_failed' when o.sent_at is not null then 'whatsapp_sent' else 'whatsapp_waiting' end, 'ref', left(o.body, 80), 'actor', 'system') from public.outbox o
      ) u order by (x ->> 'at') desc limit greatest(10, least(p_limit, 500))) q), '[]'::jsonb));
end;
$$;

-- Nothing new is callable until granted below
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname in ('bookings_lead_guard', 'admin_parents', 'admin_services', 'admin_set_service_status', 'riyadh_min',
         'trip_stops', 'trip_json', 'trip_now', 'driver_today', 'trip_notify', 'driver_trip', 'trip_event', 'start_trip', 'post_position',
         'mark_passenger', 'end_trip', 'driver_punctuality', 'trip_view', 'trip_live', 'share_trip', 'track_shared',
         'rate_trip', 'trip_outbox', 'outbox_done', 'admin_feedback', 'admin_activity')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
  end loop;
end $$;

grant execute on function public.driver_today(date), public.start_trip(uuid, date, text, boolean, int), public.post_position(uuid, float8, float8),
  public.mark_passenger(uuid, uuid, text), public.end_trip(uuid), public.driver_punctuality(int), public.trip_live(uuid),
  public.share_trip(uuid), public.rate_trip(uuid, date, int, text[], text), public.trip_outbox(uuid), public.outbox_done(uuid, bigint[], text),
  public.admin_parents(), public.admin_services(), public.admin_set_service_status(uuid, text, text), public.admin_feedback(),
  public.admin_activity(int) to authenticated;
grant execute on function public.track_shared(text) to anon, authenticated;
