-- ============================================================================
-- Masar | مسار — Milestone 9: route requests ("seats to fill")
--
-- Paste this whole file into Supabase → SQL Editor → New query → Run, after
-- 0004_reviews_and_ratings.sql. Safe to run more than once.
--
-- Why this exists: four people in our study — two of them experts, all of them
-- drivers or bus owners — asked for the same thing in almost the same words.
-- They have empty seats on a route they already drive, and they want to find
-- the children who live near the stops they already make, without driving a
-- detour that makes the other children late.
--
-- A parent (or a visitor who has not signed up) records where they are, where
-- the child needs to go and on which days. Drivers whose route genuinely suits
-- that request see it on a "Seats to fill" page, nearest first, and can say
-- they are interested. Nothing personal is exposed: a driver sees the district,
-- the destination, the days and the distance from their own start point —
-- never the exact address, the phone number or the child's name.
--
-- Tables: route_requests, route_request_interest
-- RPCs:   request_route, my_route_requests, driver_route_requests,
--         driver_route_interest, admin_route_requests
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Table
-- ---------------------------------------------------------------------------

create table if not exists public.route_requests (
  id              uuid primary key default gen_random_uuid(),
  parent_id       uuid references public.profiles (id) on delete set null,
  contact_name    text not null check (char_length(contact_name) between 2 and 80),
  contact_phone   text not null check (contact_phone ~ '^05[0-9]{8}$'),
  city            text not null,
  district_id     text references public.districts (id),
  lat             double precision not null check (lat between 16 and 33),
  lng             double precision not null check (lng between 34 and 56),
  destination_id  uuid references public.destinations (id) on delete set null,
  children        smallint not null default 1 check (children between 1 and 8),
  days            smallint[] not null default '{0,1,2,3,4}',
  needs_female    boolean not null default false,
  note            text check (char_length(note) <= 400),
  status          text not null default 'open'
                    check (status in ('open', 'matched', 'closed')),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

create index if not exists route_requests_open_idx on public.route_requests (status, created_at desc);
create index if not exists route_requests_dest_idx on public.route_requests (destination_id);

drop trigger if exists route_requests_touch on public.route_requests;
create trigger route_requests_touch before update on public.route_requests
  for each row execute function public.touch_updated_at();

-- A driver saying "I can take this" — the office follows up, we do not hand
-- the family's number to a driver automatically.
create table if not exists public.route_request_interest (
  request_id  uuid not null references public.route_requests (id) on delete cascade,
  driver_id   uuid not null references public.drivers (id) on delete cascade,
  note        text check (char_length(note) <= 300),
  created_at  timestamptz not null default now(),
  primary key (request_id, driver_id)
);

alter table public.route_requests enable row level security;
alter table public.route_request_interest enable row level security;

-- Everything goes through the functions below, which decide what each side
-- may see. No direct table access from the browser.
drop policy if exists route_requests_admin on public.route_requests;
create policy route_requests_admin on public.route_requests
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists route_requests_own on public.route_requests;
create policy route_requests_own on public.route_requests
  for select to authenticated using (parent_id = auth.uid());

drop policy if exists route_interest_admin on public.route_request_interest;
create policy route_interest_admin on public.route_request_interest
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- Record a request. Open to visitors: a parent who has not signed up yet is
-- exactly the person we want to hear from.
-- ---------------------------------------------------------------------------

create or replace function public.request_route(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id    uuid;
  v_phone text := regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9]', '', 'g');
  v_days  smallint[];
begin
  if v_phone ~ '^9665[0-9]{8}$' then v_phone := '0' || substr(v_phone, 4); end if;
  if v_phone !~ '^05[0-9]{8}$' then raise exception 'phone_invalid'; end if;

  select coalesce(array_agg(x::smallint), '{0,1,2,3,4}')
    into v_days
    from jsonb_array_elements_text(coalesce(p -> 'days', '[]'::jsonb)) x
   where x::int between 0 and 6;

  -- One open request per phone number per destination: a parent filling the
  -- form twice should not look like two families to a driver.
  select id into v_id from public.route_requests
   where contact_phone = v_phone
     and destination_id is not distinct from nullif(p ->> 'destinationId', '')::uuid
     and status = 'open';

  if v_id is not null then
    update public.route_requests
       set contact_name = coalesce(nullif(p ->> 'name', ''), contact_name),
           city = coalesce(nullif(p ->> 'city', ''), city),
           district_id = coalesce(nullif(p ->> 'districtId', ''), district_id),
           lat = coalesce((p ->> 'lat')::double precision, lat),
           lng = coalesce((p ->> 'lng')::double precision, lng),
           children = coalesce((p ->> 'children')::smallint, children),
           days = v_days,
           needs_female = coalesce((p ->> 'needsFemale')::boolean, needs_female),
           note = nullif(p ->> 'note', '')
     where id = v_id;
    return jsonb_build_object('id', v_id, 'updated', true);
  end if;

  insert into public.route_requests
    (parent_id, contact_name, contact_phone, city, district_id, lat, lng,
     destination_id, children, days, needs_female, note)
  values
    (auth.uid(), coalesce(nullif(p ->> 'name', ''), 'Parent'), v_phone,
     coalesce(nullif(p ->> 'city', ''), 'Dammam'), nullif(p ->> 'districtId', ''),
     (p ->> 'lat')::double precision, (p ->> 'lng')::double precision,
     nullif(p ->> 'destinationId', '')::uuid,
     coalesce((p ->> 'children')::smallint, 1), v_days,
     coalesce((p ->> 'needsFemale')::boolean, false), nullif(p ->> 'note', ''))
  returning id into v_id;

  return jsonb_build_object('id', v_id, 'updated', false);
end;
$$;

grant execute on function public.request_route(jsonb) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- What a parent can see of their own requests.
-- ---------------------------------------------------------------------------

create or replace function public.my_route_requests()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id, 'city', r.city, 'districtId', r.district_id,
    'destination', (select jsonb_build_object('nameEn', d.name_en, 'nameAr', d.name_ar)
                      from public.destinations d where d.id = r.destination_id),
    'children', r.children, 'days', to_jsonb(r.days), 'status', r.status,
    'interested', (select count(*) from public.route_request_interest i where i.request_id = r.id),
    'createdAt', r.created_at
  ) order by r.created_at desc), '[]'::jsonb)
  from public.route_requests r
  where r.parent_id = auth.uid()
$$;

grant execute on function public.my_route_requests() to authenticated;

-- ---------------------------------------------------------------------------
-- "Seats to fill": open requests that suit a driver's own routes.
--
-- A request is offered to a driver when it goes to a destination the driver
-- already serves, and its pickup point is within `p_km` of where that service
-- starts. That is the drivers' own test — "near the stops I already make" —
-- rather than anything the driver has to configure.
-- ---------------------------------------------------------------------------

create or replace function public.driver_route_requests(p_km numeric default 6)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  out jsonb;
begin
  if not exists (select 1 from public.drivers where id = uid and status = 'approved') then
    raise exception 'not_approved';
  end if;

  select coalesce(jsonb_agg(x order by (x ->> 'distanceKm')::numeric), '[]'::jsonb)
    into out
  from (
    select distinct on (r.id) jsonb_build_object(
      'id', r.id,
      'city', r.city,
      -- District, never the street: the driver is deciding whether the detour
      -- works, not visiting the house.
      'district', (select jsonb_build_object('nameEn', g.name_en, 'nameAr', g.name_ar)
                     from public.districts g where g.id = r.district_id),
      'destination', (select jsonb_build_object('nameEn', d.name_en, 'nameAr', d.name_ar)
                        from public.destinations d where d.id = r.destination_id),
      'children', r.children,
      'days', to_jsonb(r.days),
      'needsFemale', r.needs_female,
      'note', r.note,
      'serviceId', s.id,
      'serviceName', s.name,
      'seatsFree', greatest(public.seat_capacity(s.id, public.riyadh_today()) - public.seats_taken(s.id, public.riyadh_today()), 0),
      'distanceKm', round((public.geo_dist_m(r.lat, r.lng, s.start_lat, s.start_lng) / 1000)::numeric, 1),
      'interested', exists (select 1 from public.route_request_interest i
                             where i.request_id = r.id and i.driver_id = uid),
      'createdAt', r.created_at
    ) as x
    from public.route_requests r
    join public.services s
      on s.driver_id = uid
     and s.status = 'active'
     and s.destination_id = r.destination_id
    where r.status = 'open'
      and (r.needs_female = false
           or exists (select 1 from public.drivers dd where dd.id = uid and dd.gender = 'female')
           or exists (select 1 from public.vehicles vv where vv.driver_id = uid and vv.female_attendant))
      and public.geo_dist_m(r.lat, r.lng, s.start_lat, s.start_lng) <= p_km * 1000
    order by r.id, public.geo_dist_m(r.lat, r.lng, s.start_lat, s.start_lng)
  ) q;

  return out;
end;
$$;

grant execute on function public.driver_route_requests(numeric) to authenticated;

-- ---------------------------------------------------------------------------
-- A driver puts their hand up. Masar's office makes the introduction; the
-- family's number is never handed over automatically.
-- ---------------------------------------------------------------------------

create or replace function public.driver_route_interest(p_request uuid, p_note text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if not exists (select 1 from public.drivers where id = uid and status = 'approved') then
    raise exception 'not_approved';
  end if;
  if not exists (select 1 from public.route_requests where id = p_request and status = 'open') then
    raise exception 'not_found';
  end if;

  insert into public.route_request_interest (request_id, driver_id, note)
  values (p_request, uid, nullif(p_note, ''))
  on conflict (request_id, driver_id) do update set note = excluded.note;

  return jsonb_build_object('ok', true);
end;
$$;

grant execute on function public.driver_route_interest(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Admin view: every open request and who put their hand up.
-- ---------------------------------------------------------------------------

create or replace function public.admin_route_requests()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', r.id, 'name', r.contact_name, 'phone', r.contact_phone,
      'city', r.city, 'districtId', r.district_id,
      'destination', (select jsonb_build_object('nameEn', d.name_en, 'nameAr', d.name_ar)
                        from public.destinations d where d.id = r.destination_id),
      'children', r.children, 'days', to_jsonb(r.days), 'status', r.status,
      'note', r.note, 'createdAt', r.created_at,
      'interest', coalesce((select jsonb_agg(jsonb_build_object(
          'driverId', i.driver_id,
          'nameEn', dr.name_en, 'nameAr', dr.name_ar,
          'note', i.note, 'at', i.created_at) order by i.created_at)
        from public.route_request_interest i
        join public.drivers dr on dr.id = i.driver_id
       where i.request_id = r.id), '[]'::jsonb)
    ) order by r.created_at desc), '[]'::jsonb)
    from public.route_requests r
  );
end;
$$;

grant execute on function public.admin_route_requests() to authenticated;

-- ---------------------------------------------------------------------------
-- A few waiting families for the demo, placed near the start of each approved
-- driver's own route so the "Seats to fill" page has something in it.
--   select public.seed_route_requests();
-- ---------------------------------------------------------------------------

create or replace function public.seed_route_requests()
returns text language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0; v_names text[] := array['Um Nasser', 'Abu Rakan', 'Um Jana', 'Abu Yazeed', 'Um Shahad'];
begin
  if exists (select 1 from public.route_requests limit 1) then
    return 'Route requests already seeded — nothing to do.';
  end if;
  for r in
    select s.id, s.driver_id, s.destination_id, s.start_lat, s.start_lng,
           (select g.id from public.districts g order by public.geo_dist_m(g.lat, g.lng, s.start_lat, s.start_lng) limit 1) as district_id,
           (select g.city from public.districts g order by public.geo_dist_m(g.lat, g.lng, s.start_lat, s.start_lng) limit 1) as city
      from public.services s
      join public.drivers d on d.id = s.driver_id and d.status = 'approved'
     where s.status = 'active' and s.destination_id is not null
     order by s.created_at limit 5
  loop
    n := n + 1;
    insert into public.route_requests
      (contact_name, contact_phone, city, district_id, lat, lng, destination_id,
       children, days, needs_female, note)
    values (
      v_names[n], '05' || lpad((10000000 + n * 137)::text, 8, '0'),
      r.city, r.district_id,
      r.start_lat + ((n % 3) - 1) * 0.012,
      r.start_lng + ((n % 2) - 1) * 0.011,
      r.destination_id,
      1 + (n % 3),
      '{0,1,2,3,4}',
      n % 2 = 0,
      case n % 3
        when 0 then 'Two girls. I would rather have a female attendant on the bus.'
        when 1 then 'We are three minutes from the main road, the driver does not need to come inside.'
        else 'Mornings only for now; we collect in the afternoon.'
      end);
  end loop;
  return 'Seeded ' || n || ' waiting families.';
end;
$$;

revoke all on function public.seed_route_requests() from public, anon, authenticated;
