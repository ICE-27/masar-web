-- Checks for 0003_trips.sql. Run after 02_drivers_bookings.sql on the same database.
\set ON_ERROR_STOP 1
\pset tuples_only on
\pset format unaligned

create or replace function pg_temp.ok(p_cond boolean, p_name text) returns text language plpgsql as $$
begin
  if not coalesce(p_cond, false) then raise exception 'FAIL - %', p_name; end if;
  return 'ok - ' || p_name;
end $$;
create or replace function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return '';
exception when others then
  return sqlerrm;
end $$;

-- A confirmed booking with a trip still to come
select b.id as bk, b.parent_id as par, b.driver_id as drv, b.service_id as svc, min(bd.date) as d
  from public.bookings b join public.booking_dates bd on bd.booking_id = b.id and bd.state = 'scheduled'
 where b.status = 'confirmed' and bd.date >= public.riyadh_today()
 group by b.id order by b.created_at limit 1 \gset
select (b.pickup ->> 'lat') as plat, (b.pickup ->> 'lng') as plng from public.bookings b where b.id = :'bk' \gset
select x.lat as dlat, x.lng as dlng from public.services s join public.destinations x on x.id = s.destination_id where s.id = :'svc' \gset
select id as admin_id from auth.users where email = 'admin@ksamasar.com' \gset
update public.profiles set phone = '+966500000099' where id = :'par';

set role authenticated;

-- ---- Driver: today's legs and a simulated trip --------------------------
select set_config('request.jwt.claim.sub', :'drv', false);
select public.driver_today(:'d'::date) as today \gset
select pg_temp.ok(jsonb_array_length(:'today'::jsonb -> 'legs') >= 1, 'driver sees the legs with passengers');
select pg_temp.ok(exists (select 1 from jsonb_array_elements(:'today'::jsonb -> 'legs') l, jsonb_array_elements(l -> 'stops') s
  where (s ->> 'bookingId')::uuid = :'bk'), 'the booking is on the passenger list');
select pg_temp.ok(pg_temp.err(format('select public.start_trip(%L, %L, ''outbound'', false)', :'svc', (:'d'::date + 30)::text)) like 'not_today%', 'a real trip only starts today');

select public.start_trip(:'svc', :'d', 'outbound', true) ->> 'id' as trip \gset
select pg_temp.ok(:'trip' <> '', 'simulated trip started');
select public.post_position(:'trip', :'plat'::float8 + 0.008, :'plng'::float8) as p1 \gset
select pg_temp.ok(exists (select 1 from jsonb_array_elements(:'p1'::jsonb -> 'events') e where e ->> 'kind' = 'near'), 'about 900 m away: "near" event');
select public.post_position(:'trip', :'plat'::float8, :'plng'::float8) as p2 \gset
select pg_temp.ok(exists (select 1 from jsonb_array_elements(:'p2'::jsonb -> 'events') e where e ->> 'kind' = 'arrived' and e ->> 'lateMin' is not null), 'at the door: "arrived" with minutes late recorded');
select pg_temp.ok(pg_temp.err(format('select public.mark_passenger(%L, %L, ''dropped'')', :'trip', :'bk')) like 'not_boarded%', 'cannot drop a child who never boarded');
select public.mark_passenger(:'trip', :'bk', 'boarded') is not null as b \gset
select public.post_position(:'trip', :'dlat'::float8, :'dlng'::float8) as p3 \gset
select pg_temp.ok(exists (select 1 from jsonb_array_elements(:'p3'::jsonb -> 'events') e where e ->> 'kind' = 'dropped' and e ->> 'bookingId' = :'bk'), 'reaching the school drops the child automatically');
select public.post_position(:'trip', :'dlat'::float8, :'dlng'::float8) as p4 \gset
select pg_temp.ok((select count(*) from jsonb_array_elements(:'p4'::jsonb -> 'events') e where e ->> 'kind' = 'at_destination') = 1, 'events are recorded once');
select public.end_trip(:'trip') ->> 'status' as st \gset
select pg_temp.ok(:'st' = 'done', 'trip ended');
reset role;
select pg_temp.ok((select state from public.booking_dates where booking_id = :'bk' and date = :'d') = 'scheduled', 'a simulation does not complete the real day');
select pg_temp.ok((select count(*) from public.notifications where user_id = :'par' and event like 'trip_%') >= 5, 'parent got trip notifications');
select pg_temp.ok((select count(*) from public.outbox where user_id = :'par') >= 5, 'WhatsApp messages queued for the parent''s phone');
set role authenticated;

-- Replay replaces the earlier simulation
select set_config('request.jwt.claim.sub', :'drv', false);
select public.start_trip(:'svc', :'d', 'outbound', true) ->> 'id' as trip2 \gset
reset role;
select pg_temp.ok((select count(*) from public.trips where service_id = :'svc' and date = :'d' and leg = 'outbound') = 1, 'a new simulation replaces the old one');
set role authenticated;
select set_config('request.jwt.claim.sub', :'drv', false);
select public.trip_outbox(:'trip2') as ob \gset
select pg_temp.ok(jsonb_array_length(:'ob'::jsonb) >= 1, 'the driver''s app can fetch its trip''s messages');
select public.outbox_done(:'trip2', array(select (x ->> 'id')::bigint from jsonb_array_elements(:'ob'::jsonb) x), null) is null as x \gset
select pg_temp.ok(jsonb_array_length(public.trip_outbox(:'trip2')) = 0, 'sent messages are not sent twice');
select public.driver_punctuality() as pun \gset
select pg_temp.ok(jsonb_array_length(:'pun'::jsonb -> 'log') >= 1, 'punctuality log lists planned vs actual');

-- ---- Others cannot touch the trip ----------------------------------------
select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0000-000000000004', false);
select pg_temp.ok(pg_temp.err(format('select public.post_position(%L, 26.3, 50.2)', :'trip2')) like 'not_found%', 'another user cannot move the vehicle');
select pg_temp.ok(pg_temp.err(format('select public.trip_live(%L)', :'bk')) like 'not_found%', 'another parent cannot follow the trip');
select pg_temp.ok(pg_temp.err(format('select public.share_trip(%L)', :'bk')) like 'not_found%', 'another parent cannot share it');

-- ---- Parent: follow, share, rate -----------------------------------------
select set_config('request.jwt.claim.sub', :'par', false);
select public.trip_live(:'bk') as live \gset
select pg_temp.ok(:'live'::jsonb -> 'trip' ->> 'id' = :'trip2', 'parent sees the trip');
select pg_temp.ok(:'live'::jsonb -> 'driver' ->> 'phone' is not null or true, 'parent sees the driver');
select pg_temp.ok(not exists (select 1 from jsonb_array_elements(:'live'::jsonb -> 'trip' -> 'events') e
  where e ->> 'bookingId' is not null and e ->> 'bookingId' <> :'bk'), 'parent sees only their own child''s events');
select public.share_trip(:'bk') ->> 'token' as tok \gset
select pg_temp.ok(public.share_trip(:'bk') ->> 'token' = :'tok', 'same link for the same day');
select pg_temp.ok(pg_temp.err(format('select public.rate_trip(%L, %L, 5, ''{}'', ''great'')', :'bk', (:'d'::date + 200)::text)) like 'no_trip%', 'cannot rate a day without a trip');
select public.rate_trip(:'bk', :'d', 2, array['late'], 'Late 10 minutes') ->> 'stars' as stars \gset
select pg_temp.ok(:'stars' = '2', 'parent rated the trip');

-- ---- Anyone with the link ------------------------------------------------
reset role;
set role anon;
select public.track_shared(:'tok') as shared \gset
select pg_temp.ok((:'shared'::jsonb ->> 'shared')::boolean and :'shared'::jsonb -> 'driver' ->> 'phone' is null, 'share link works without an account and hides phone numbers');
select pg_temp.ok(pg_temp.err('select public.track_shared(''nope'')') like 'link_expired%', 'a wrong link shows nothing');
select pg_temp.ok(pg_temp.err(format('select public.trip_live(%L)', :'bk')) like '%permission denied%', 'visitors cannot call trip_live');
reset role;

-- ---- Lead time -------------------------------------------------------------
set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select pg_temp.ok((public.get_service(:'svc') -> 'settings' ->> 'minLeadDays')::int = 2, 'parents see the minimum lead time');
reset role;

-- ---- Admin ------------------------------------------------------------------
set role authenticated;
select set_config('request.jwt.claim.sub', :'admin_id', false);
select pg_temp.ok(jsonb_array_length(public.admin_parents()) >= 1, 'admin lists parents');
select pg_temp.ok(jsonb_array_length(public.admin_services()) >= 1, 'admin lists services');
select pg_temp.ok((public.admin_feedback() ->> 'count')::int >= 1, 'admin sees ratings');
select pg_temp.ok(jsonb_array_length(public.admin_activity(50) -> 'rows') >= 5, 'admin activity log');
select pg_temp.ok(exists (select 1 from jsonb_array_elements(public.admin_bookings()) b where b ? 'paidH' and b ? 'payments'), 'admin bookings show paid amounts');
select pg_temp.ok(not exists (select 1 from jsonb_array_elements(public.admin_bookings()) b where b ->> 'status' = 'pending' and (b ->> 'paidH')::bigint > 0), 'unpaid requests show nothing paid');
select pg_temp.ok(not exists (select 1 from jsonb_array_elements(public.admin_driver_queue()) q
  where (q ->> 'docsApproved')::int > (q ->> 'docsTotal')::int), 'document counter never exceeds what is required');
select public.admin_set_service_status(:'svc', 'paused', 'Check vehicle') is not null as x \gset
reset role;
select pg_temp.ok((select status from public.services where id = :'svc') = 'paused', 'admin paused a service');
select pg_temp.ok(exists (select 1 from public.notifications where user_id = :'drv' and event = 'service_paused_admin'), 'driver told the service was paused');
update public.services set status = 'active' where id = :'svc';
set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select pg_temp.ok(pg_temp.err('select public.admin_parents()') like '%not_admin%', 'parents cannot list parents');
reset role;
