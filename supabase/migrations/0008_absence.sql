-- ---------------------------------------------------------------------------
-- 0008 — a parent can say their child is not travelling today
--
-- From the booking-flexibility interviews: "inside a running booking you can
-- record your child's absence, or cancel a single day, and the rest of the
-- month carries on unaffected." booking_dates.state already allowed 'absent'
-- — the data model anticipated this — but nothing ever set it and there was no
-- control anywhere, so a parent whose child was ill had no way to tell the
-- driver except to phone.
--
-- No money moves. The seat stays held and the driver is still paid for the
-- day: they planned the route around that child and may already have set off.
-- Whether a late absence should be refundable is a policy decision, not a
-- technical one, so this does the part that is unambiguous — telling the
-- driver not to wait at the door — and leaves the money alone.
--
-- Only adds.
-- ---------------------------------------------------------------------------

create or replace function public.parent_set_absent(p_booking uuid, p_date date, p_absent boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  b record;
  v_state text;
  v_depart timestamptz;
  v_version record;
begin
  if uid is null then
    raise exception 'not_signed_in' using errcode = 'P0001';
  end if;

  select * into b from public.bookings where id = p_booking and parent_id = uid;
  if b.id is null then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if b.status <> 'confirmed' then
    raise exception 'not_confirmed' using errcode = 'P0001';
  end if;

  select state into v_state from public.booking_dates
   where booking_id = p_booking and date = p_date;
  if v_state is null then
    raise exception 'not_found' using errcode = 'P0001';
  end if;

  -- Only a day still to come, and only between 'scheduled' and 'absent'. A day
  -- the driver cancelled, or one already completed, is not the parent's to change.
  if v_state not in ('scheduled', 'absent') then
    raise exception 'day_locked' using errcode = 'P0001', detail = v_state;
  end if;

  -- Until the vehicle sets off. After that the driver has already made the trip.
  select * into v_version from public.service_version_on(b.service_id, p_date);
  v_depart := public.riyadh_ts(p_date, coalesce(v_version.pickup_start_min, v_version.return_depart_min, 0));
  if v_depart < now() then
    raise exception 'too_late' using errcode = 'P0001';
  end if;

  update public.booking_dates
     set state = case when p_absent then 'absent' else 'scheduled' end
   where booking_id = p_booking and date = p_date;

  -- The driver needs to know whether to stop at the door.
  perform public.notify(
    b.driver_id,
    case when p_absent then 'child_absent' else 'child_returning' end,
    jsonb_build_object('code', b.code, 'date', p_date),
    '/driver/today?date=' || p_date::text);

  return public.booking_json(p_booking, 'parent');
end;
$$;

revoke all on function public.parent_set_absent(uuid, date, boolean) from public;
grant execute on function public.parent_set_absent(uuid, date, boolean) to authenticated;

comment on function public.parent_set_absent(uuid, date, boolean) is
  'Parent marks one confirmed day as absent, or puts it back. No refund: the seat stays held.';
