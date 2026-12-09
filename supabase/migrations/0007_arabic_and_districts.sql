-- ---------------------------------------------------------------------------
-- 0007 — the Arabic page in Arabic, and districts that actually exist
--
--   1. Missing districts. A reviewer found the search saying طيبة while the
--      price said حي أحد. The cause was not the matching code: طيبة was not
--      in the table at all, so resolve_district fell back to the nearest
--      centre within 6 km, which is أحد. Thirty-five districts covered six
--      cities. This adds the ones families actually live in.
--   2. Arabic route names and driver bios. On the Arabic page the route name,
--      the driver's bio, the car colour and the year all read in English,
--      which a reviewer said "breaks the feeling that this is a Saudi
--      product". Colour and year were already translatable; the route name
--      and the bio had nowhere to put Arabic.
--
-- Only adds. Existing rows keep working: where there is no Arabic the page
-- falls back to what is there, exactly as before.
-- ---------------------------------------------------------------------------

-- 1: Arabic route name and driver bio -------------------------------------

alter table public.services add column if not exists name_ar text;
alter table public.drivers  add column if not exists bio_ar  text;

comment on column public.services.name_ar is
  'Route name in Arabic. Falls back to name when empty.';
comment on column public.drivers.bio_ar is
  'Driver bio in Arabic. Falls back to bio when empty.';

-- 2: the districts families live in, that the table was missing ------------
--
-- Coordinates are district centres, used to place a pin and to decide which
-- district an address sits in. The parent still drops the exact pin.

insert into public.districts (id, city, name_en, name_ar, lat, lng) values
  -- Dammam
  ('dm-taybah',        'Dammam', 'Taybah',            'طيبة',        26.3785, 50.0569),
  ('dm-ash-shifa',     'Dammam', 'Ash Shifa',         'الشفا',       26.3694, 50.0731),
  ('dm-az-zuhur',      'Dammam', 'Az Zuhur',          'الزهور',      26.3842, 50.0892),
  ('dm-al-manar',      'Dammam', 'Al Manar',          'المنار',      26.3611, 50.0947),
  ('dm-al-jalawiyah',  'Dammam', 'Al Jalawiyah',      'الجلوية',     26.4253, 50.0975),
  ('dm-al-adamah',     'Dammam', 'Al Adamah',         'العدامة',     26.4319, 50.1053),
  ('dm-an-nuzhah',     'Dammam', 'An Nuzhah',         'النزهة',      26.4133, 50.0872),
  ('dm-as-safa',       'Dammam', 'As Safa',           'الصفا',       26.3958, 50.0658),
  ('dm-al-wahah',      'Dammam', 'Al Wahah',          'الواحة',      26.3719, 50.0836),
  ('dm-al-fayha',      'Dammam', 'Al Fayha',          'الفيحاء',     26.4061, 50.1133),
  ('dm-ar-rawdah',     'Dammam', 'Ar Rawdah',         'الروضة',      26.3869, 50.1008),
  ('dm-badr',          'Dammam', 'Badr',              'بدر',         26.3522, 50.0789),
  ('dm-al-khalidiyah', 'Dammam', 'Al Khalidiyah',     'الخالدية',    26.4186, 50.1181),
  ('dm-al-anud',       'Dammam', 'Al Anud',           'العنود',      26.4075, 50.0747),
  -- Khobar
  ('kh-al-khuzama',    'Khobar', 'Al Khuzama',        'الخزامى',     26.2639, 50.1836),
  ('kh-as-sawari',     'Khobar', 'As Sawari',         'الصواري',     26.2419, 50.1958),
  ('kh-ar-rawabi',     'Khobar', 'Ar Rawabi',         'الروابي',     26.2531, 50.1731),
  ('kh-al-lulu',       'Khobar', 'Al Lulu',           'اللؤلؤ',      26.3017, 50.2069),
  ('kh-al-bandariyah', 'Khobar', 'Al Bandariyah',     'البندرية',    26.2922, 50.2097),
  ('kh-at-tahliyah',   'Khobar', 'At Tahliyah',       'التحلية',     26.2783, 50.1947),
  ('kh-qurtubah',      'Khobar', 'Qurtubah',          'قرطبة',       26.2456, 50.1839),
  ('kh-ishbiliyah',    'Khobar', 'Ishbiliyah',        'إشبيلية',     26.2375, 50.1894),
  ('kh-al-kurnaysh',   'Khobar', 'Al Kurnaysh',       'الكورنيش',    26.2847, 50.2142),
  -- Dhahran
  ('dh-al-hizam',      'Dhahran', 'Al Hizam',         'الحزام',      26.2719, 50.1253),
  ('dh-ar-rakah-ash',  'Dhahran', 'Ar Rakah Ash Shamaliyah', 'الراكة الشمالية', 26.3242, 50.1753),
  ('dh-al-faisaliyah', 'Dhahran', 'Al Faisaliyah',    'الفيصلية',    26.2978, 50.1631),
  -- Qatif
  ('qa-al-awjam',      'Qatif', 'Al Awjam',           'العوامية',    26.5839, 49.9958),
  ('qa-umm-al-hamam',  'Qatif', 'Umm Al Hamam',       'أم الحمام',   26.5392, 50.0231),
  ('qa-al-jarudiyah',  'Qatif', 'Al Jarudiyah',       'الجارودية',   26.5486, 49.9847),
  ('qa-anak',          'Qatif', 'Anak',               'عنك',         26.4972, 50.0219),
  -- Jubail
  ('ju-al-lulu',       'Jubail', 'Al Lulu',           'اللؤلؤ',      27.0239, 49.6539),
  ('ju-ar-rayyan',     'Jubail', 'Ar Rayyan',         'الريان',      26.9947, 49.6678),
  ('ju-al-jalmudah',   'Jubail', 'Al Jalmudah',       'الجلمودة',    27.0081, 49.6392),
  -- Al Ahsa
  ('ah-al-salmaniyah', 'Al Ahsa', 'Al Salmaniyah',    'السلمانية',   25.3881, 49.5736),
  ('ah-ar-rashidiyah', 'Al Ahsa', 'Ar Rashidiyah',    'الرشيدية',    25.3647, 49.5983),
  ('ah-al-hazm',       'Al Ahsa', 'Al Hazm',          'الحزم',       25.3542, 49.5692)
on conflict (id) do nothing;

-- 3: Arabic for the demo data, so the Arabic page reads as Arabic ----------
--
-- The route name is rebuilt from the districts it covers and its destination,
-- all of which already have Arabic names, so this stays true if the English
-- name is later edited.

-- Two districts named, then "and others", or a six-district route produces a
-- name too long to read on a card.
update public.services s
   set name_ar = (
     select string_agg(x.name_ar, ' و') || case when max(x.total) > 2 then ' وغيرها' else '' end
       from (
         select d.name_ar,
                count(*) over () as total,
                row_number() over (order by d.name_ar) as rn
           from public.service_coverage c
           join public.districts d on d.id = c.district_id
          where c.service_id = s.id
       ) x
      where x.rn <= 2
   ) || ' ← ' || (select d.name_ar from public.destinations d where d.id = s.destination_id)
 where s.name_ar is null
   and exists (select 1 from public.service_coverage c where c.service_id = s.id);

-- Any route with no coverage rows still gets the destination at least.
update public.services s
   set name_ar = (select d.name_ar from public.destinations d where d.id = s.destination_id)
 where s.name_ar is null;

-- Arabic bios for the demo drivers who have an English one.
update public.drivers set bio_ar = 'أوصل طلاب المدارس في الدمام منذ اثني عشر عامًا. مرافِقة على متن كل رحلة.'
 where bio_ar is null and bio = 'School runs in Dammam for twelve years. Female supervisor on board every trip.';
update public.drivers set bio_ar = 'أم لثلاثة أطفال. قيادة هادئة وحذرة، وفي الموعد دائمًا.'
 where bio_ar is null and bio = 'Mother of three. Calm, careful driving and always on time.';

-- 4: service_json and driver_public hand the Arabic to the browser ---------

create or replace function public.service_name_for(p_service uuid, p_locale text)
returns text language sql stable security definer set search_path = '' as $$
  select case when p_locale = 'ar' then coalesce(nullif(s.name_ar, ''), s.name)
              else s.name end
    from public.services s where s.id = p_service
$$;

grant execute on function public.service_name_for(uuid, text) to anon, authenticated;
-- ---------------------------------------------------------------------------
-- The functions above, re-created with name_ar and bio_ar threaded through.
-- Generated by supabase/tools/patch_0007.js.
-- ---------------------------------------------------------------------------

create or replace function public.service_json(p_id uuid, p_days integer DEFAULT 42)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id', s.id, 'driverId', s.driver_id, 'name', s.name, 'nameAr', s.name_ar,
     'kind', s.kind, 'status', s.status,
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

create or replace function public.driver_public(p_driver uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id', d.id,
    'firstNameEn', split_part(coalesce(d.name_en, d.name_ar, ''), ' ', 1),
    'firstNameAr', split_part(coalesce(d.name_ar, d.name_en, ''), ' ', 1),
    'gender', d.gender, 'city', d.city, 'languages', to_jsonb(d.languages),
    'bio', d.bio, 'bioAr', d.bio_ar,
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
        'nationality', d.nationality, 'city', d.city, 'bio', d.bio, 'bioAr', d.bio_ar,
        'languages', to_jsonb(d.languages),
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
      bio_ar = coalesce(nullif(trim(s ->> 'bioAr'), ''), bio_ar),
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

  return public.service_json(v_id, 60);
end;
$function$;

-- ---------------------------------------------------------------------------
-- The admin service list also shows the Arabic route name.
-- ---------------------------------------------------------------------------
create or replace function public.admin_services()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_admin() then raise exception 'not_admin' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', s.id, 'name', s.name, 'nameAr', s.name_ar, 'kind', s.kind, 'status', s.status, 'accepts', s.accepts,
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
$function$;
