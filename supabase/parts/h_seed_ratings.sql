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
