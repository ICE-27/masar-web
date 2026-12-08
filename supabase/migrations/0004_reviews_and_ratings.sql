-- ============================================================================
-- Masar | مسار — Milestone 8: driver ratings, reviews and demo rating history
--
-- Paste this whole file into Supabase → SQL Editor → New query → Run, after
-- 0003_trips.sql. Safe to run more than once.
--
-- What it adds:
--   * driver_public() now carries rating, ratings count, age and the five most
--     recent parent comments, so a parent can tell drivers apart.
--   * seed_ratings() builds a short rating history for the demo drivers, so
--     the demo does not show "New on Masar" on every card.
--     Run it once after seed_demo():  select public.seed_ratings();
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Demo ratings.
--
-- A mother in our interviews said every driver read "New on Masar", so she had
-- no way to choose between them. This gives each approved demo driver a short
-- history of finished bookings with real ratings behind them, so the ratings,
-- the comments and the averages on the site are produced by the same queries
-- that will run in production.
--
--   select public.seed_ratings();
--
-- Safe to run again: it does nothing once the ratings are in place.
-- ---------------------------------------------------------------------------

create or replace function public.seed_ratings()
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_parent   uuid;
  v_addr     uuid;
  r          record;
  v_booking  uuid;
  v_day      date;
  i          int;
  n          int := 0;
  v_stars    smallint;
  v_comment  text;
  v_tags     text[];
  -- Comments are written the way the parents in our study spoke: short,
  -- concrete, about punctuality, care and communication.
  c_ar text[] := array[
    'ملتزم بالوقت، وينبهني إذا تأخر.',
    'بنتي ترتاح معه، والمرافِقة منتبهة.',
    'يوصل قبل الجرس دائمًا. ما عندي ملاحظة.',
    'سائق هادئ ومحترم، والباص نظيف.',
    'تأخر مرة بسبب الزحام لكنه اتصل وأخبرني.',
    'أفضل من السائق الخاص اللي كان عندنا.',
    'ينتظر عند الباب لين يركب الولد.',
    'التواصل ممتاز والوصول في وقته.'
  ];
  c_en text[] := array[
    'On time every morning, and he calls if there is traffic.',
    'My daughter is comfortable with him and the attendant watches the children.',
    'Always at the school before the bell.',
    'Calm, polite, and the bus is clean.',
    'Late once because of roadworks, but he rang me first.',
    'Better than the private driver we had before.',
    'Waits at the gate until my son is inside.',
    'Good communication and arrives when he says he will.'
  ];
  -- Stored as comma-joined strings so the list can have rows of different
  -- lengths; split back into an array when the row is written.
  tagsets text[] := array[
    'on_time,careful',
    'friendly,clean_vehicle',
    'on_time',
    'careful,good_communication',
    'on_time,friendly'
  ];
begin
  if exists (select 1 from public.trip_ratings limit 1) then
    return 'Ratings already seeded — nothing to do.';
  end if;

  select id into v_parent from public.profiles where role = 'parent' order by created_at limit 1;
  if v_parent is null then
    return 'Run seed_demo first: there is no demo parent to attach the ratings to.';
  end if;
  select id into v_addr from public.addresses where parent_id = v_parent order by created_at limit 1;

  -- One finished booking per approved driver's first service, set a few weeks
  -- back so it cannot collide with the live demo bookings.
  for r in
    select s.id as service_id, s.driver_id, d.created_at
      from public.services s
      join public.drivers d on d.id = s.driver_id
     where d.status = 'approved'
     order by s.created_at
  loop
    v_day := public.riyadh_today() - 35;
    v_booking := gen_random_uuid();

    insert into public.bookings (
      id, code, parent_id, driver_id, service_id, status, service_type, legs,
      address_id, pickup, children_count, units, seats_needed,
      first_date, last_date, booked_days,
      rate_h, line_h, discount_pct, discount_h, driver_h,
      vat_bp, vat_h, fee_bp, fee_h, total_h,
      confirmed_at, created_at, updated_at
    )
    values (
      v_booking,
      public.short_code('MSR'),
      v_parent, r.driver_id, r.service_id, 'completed', 'shared_bus', 'both',
      v_addr,
      jsonb_build_object('label', 'Home', 'lat', 26.4207, 'lng', 50.0888),
      1, 1, 1,
      v_day, v_day + 18, 14,
      1800, 25200, 5, 1260, 23940,
      1500, 3591, 1000, 2394, 29925,
      now() - interval '36 days', now() - interval '40 days', now() - interval '18 days'
    );

    -- Three to five rated days per driver, spread across the booking.
    for i in 1 .. (3 + (abs(hashtext(r.driver_id::text)) % 3)) loop
      -- Mostly fours and fives, with the occasional three: a wall of fives
      -- reads as fake and would not help a parent choose.
      v_stars := case (abs(hashtext(r.driver_id::text || i::text)) % 10)
                   when 0 then 3
                   when 1 then 4
                   when 2 then 4
                   when 3 then 4
                   else 5
                 end;
      v_comment := case when i % 2 = 1
                        then c_ar[1 + (abs(hashtext(r.driver_id::text || i::text)) % array_length(c_ar, 1))]
                        else c_en[1 + (abs(hashtext(r.driver_id::text || i::text)) % array_length(c_en, 1))]
                   end;
      v_tags := string_to_array(
        tagsets[1 + (abs(hashtext(r.driver_id::text || i::text)) % array_length(tagsets, 1))], ',');

      insert into public.trip_ratings (booking_id, date, parent_id, stars, tags, comment, created_at)
      values (v_booking, v_day + (i * 3), v_parent, v_stars, coalesce(v_tags, '{}'), v_comment,
              now() - ((20 - i) || ' days')::interval)
      on conflict (booking_id, date) do nothing;
      n := n + 1;
    end loop;
  end loop;

  return 'Seeded ' || n || ' ratings across the approved demo drivers.';
end;
$$;

revoke all on function public.seed_ratings() from public, anon, authenticated;
create or replace function public.driver_public(p_driver uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', d.id,
    'firstNameEn', split_part(coalesce(d.name_en, d.name_ar, ''), ' ', 1),
    'firstNameAr', split_part(coalesce(d.name_ar, d.name_en, ''), ' ', 1),
    'gender', d.gender, 'city', d.city, 'languages', to_jsonb(d.languages), 'bio', d.bio,
    'yearsExperience', d.years_experience, 'memberSince', d.approved_at,
    'photo', (select case when x.bucket = 'demo' then x.path else x.bucket || '/' || x.path end
                from public.driver_documents x where x.driver_id = d.id and x.kind = 'profile_photo' and x.status = 'approved'),
    'verified', d.status = 'approved',
    'checks', coalesce((select jsonb_agg(distinct case
        when x.kind in ('id_front', 'id_back', 'selfie') then 'identity'
        when x.kind = 'police' then 'police'
        when x.kind = 'licence' then 'licence'
        when x.kind in ('istimara', 'insurance', 'fahas') then 'vehicle'
        when x.kind = 'tga_card' then 'tga'
        when x.kind = 'first_aid' then 'first_aid' end)
      from public.driver_documents x where x.driver_id = d.id and x.status = 'approved'
        and x.kind not in ('profile_photo', 'car_front', 'car_back', 'car_side', 'car_interior')), '[]'::jsonb),
    'carPhotos', coalesce((select jsonb_agg(case when x.bucket = 'demo' then x.path else x.bucket || '/' || x.path end order by x.kind)
      from public.driver_documents x where x.driver_id = d.id and x.status = 'approved'
        and x.kind in ('car_front', 'car_back', 'car_side', 'car_interior')), '[]'::jsonb),
    'completedTrips', (select count(*) from public.booking_dates bd join public.bookings b on b.id = bd.booking_id
                        where b.driver_id = d.id and bd.state = 'completed'),
    -- Parents could not choose between drivers while every card read "New on
    -- Masar", so the star average and the count travel with the driver.
    'rating', (select round(avg(r.stars)::numeric, 1)
                 from public.trip_ratings r join public.bookings b on b.id = r.booking_id
                where b.driver_id = d.id),
    'ratings', (select count(*)
                  from public.trip_ratings r join public.bookings b on b.id = r.booking_id
                 where b.driver_id = d.id),
    -- One parent asked for the driver's age next to their experience.
    'age', case when d.date_of_birth is null then null
                else extract(year from age(d.date_of_birth))::int end,
    -- The five most recent comments. No parent names and no child names: a
    -- parent reading reviews should not learn who else rides the bus.
    'reviews', coalesce((
      select jsonb_agg(x order by x ->> 'at' desc)
        from (select jsonb_build_object('stars', r.stars, 'comment', r.comment,
                                        'tags', to_jsonb(r.tags), 'at', r.created_at) as x
                from public.trip_ratings r
                join public.bookings b on b.id = r.booking_id
               where b.driver_id = d.id and r.comment is not null
               order by r.created_at desc limit 5) q
    ), '[]'::jsonb),
    'vehicle', (select jsonb_build_object('type', v.type, 'make', v.make, 'model', v.model, 'year', v.year,
        'color', v.color, 'seats', v.seats, 'carCategory', v.car_category, 'busType', v.bus_type, 'ac', v.ac,
        'gps', v.gps, 'cameras', v.cameras, 'seatbelts', v.seatbelts, 'femaleAttendant', v.female_attendant,
        'wheelchair', v.wheelchair) from public.vehicles v where v.driver_id = d.id)
  )
  from public.drivers d where d.id = p_driver
$$;
