"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useAuth } from "@/components/auth-provider";
import { Alert } from "@/components/form";
import { IconBus, IconCar, IconCheck, IconClock, IconPhone, IconRoute, IconStar, IconX } from "@/components/icons";
import { RouteMap, useIsDark } from "@/components/map/route-map-lazy";
import { EmptyState, ErrorNote, LoadingBlocks, PageTitle, Panel, Stat, useLoad } from "@/components/ops/bits";
import { LiveDot, PunctualLine, StatusChip, eventFor, stopStatus } from "@/components/trips/trip-bits";
import { Button, cn } from "@/components/ui";
import type { DriverToday, Punctuality, TodayLeg, TripState } from "@/lib/data";
import { addDays, formatDate, formatTime, riyadhToday } from "@/lib/domain/dates";
import { buildSimRoute, type SimPoint, type Waypoint } from "@/lib/domain/trip-sim";
import { errorText, num, t } from "@/lib/format";
import type { Locale } from "@/lib/i18n";
import type { AppMessages } from "@/lib/messages/app.en";
import { useQueryParam } from "@/lib/nav";
import { formatSaudiMobile } from "@/lib/validation";

const legKey = (l: { serviceId: string; leg: string }) => `${l.serviceId}:${l.leg}`;

const TICK_MS = 1100;

/** The points a simulation drives through, and roughly how long it will take. */
function simPlan(leg: TodayLeg): { route: SimPoint[]; seconds: number } {
  const homes: Waypoint[] = leg.stops.filter((s) => s.dateState !== "absent").map((s) => ({ lat: s.lat, lng: s.lng, kind: "stop", ref: s.bookingId }));
  const school = leg.destination.lat != null && leg.destination.lng != null ? { lat: leg.destination.lat, lng: leg.destination.lng } : null;
  const wps: Waypoint[] =
    leg.leg === "outbound"
      ? [{ ...leg.start, kind: "start" }, ...homes, ...(school ? [{ ...school, kind: "dest" as const }] : [])]
      : [...(school ? [{ ...school, kind: "start" as const }] : []), ...homes, { ...leg.start, kind: "dest" }];
  const route = buildSimRoute(leg.path, wps);
  return { route, seconds: Math.round((route.length * TICK_MS + homes.length * 3 * TICK_MS) / 1000) };
}

export function TripDay({ m, locale }: { m: AppMessages; locale: Locale }) {
  const T = m.ops.trip;
  const { backend } = useAuth();
  const qDate = useQueryParam("date");
  const [date, setDate] = useState<string | null>(null);
  useEffect(() => {
    if (qDate && /^\d{4}-\d{2}-\d{2}$/.test(qDate)) setDate(qDate);
  }, [qDate]);
  const day = useLoad<DriverToday>(() => backend.driverToday(date), [backend, date]);
  const pun = useLoad<Punctuality>(() => backend.punctuality(), [backend]);
  const [open, setOpen] = useState<{ key: string; simulate: boolean } | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  if (day.error) return <ErrorNote m={m} error={day.error} />;
  if (!day.data) return <LoadingBlocks />;
  const d = day.data;
  const isToday = d.date === d.today;
  const openLeg = open ? d.legs.find((l) => legKey(l) === open.key) : null;

  async function begin(l: TodayLeg, simulate: boolean) {
    setBusy(legKey(l) + simulate);
    setError(null);
    try {
      const trip = await backend.startTrip(l.serviceId, l.date, l.leg, simulate, simulate ? simPlan(l).seconds : undefined);
      day.setData((x) => (x ? { ...x, legs: x.legs.map((y) => (legKey(y) === legKey(l) ? { ...y, trip } : y)) } : x));
      void backend.sendTripMessages(trip.id);
      setOpen({ key: legKey(l), simulate });
    } catch (e) {
      setError(errorText(m, e));
    } finally {
      setBusy(null);
    }
  }

  if (openLeg && openLeg.trip) {
    return (
      <LiveTrip
        m={m}
        locale={locale}
        leg={openLeg}
        trip={openLeg.trip}
        simulate={open!.simulate && openLeg.trip.simulated}
        onTrip={(trip) => day.setData((x) => (x ? { ...x, legs: x.legs.map((y) => (legKey(y) === open!.key ? { ...y, trip } : y)) } : x))}
        onClose={() => {
          setOpen(null);
          void day.reload();
          void pun.reload();
        }}
      />
    );
  }

  return (
    <>
      <PageTitle title={T.title} subtitle={isToday ? T.subtitleToday : t(T.subtitleOther, { date: formatDate(d.date, locale, "weekday") })} />
      <div className="mb-5 flex flex-wrap items-center gap-2">
        <DayChip active={isToday} onClick={() => setDate(null)}>{T.today}</DayChip>
        {d.nextDate ? <DayChip active={d.date === d.nextDate} onClick={() => setDate(d.nextDate)}>{formatDate(d.nextDate, locale, "weekday")}</DayChip> : null}
        <input
          type="date"
          aria-label={T.title}
          value={d.date}
          min={addDays(riyadhToday(), -7)}
          onChange={(e) => e.target.value && setDate(e.target.value)}
          className="min-h-10 rounded-full border border-[var(--line)] bg-[var(--card)] px-3 text-sm"
        />
      </div>
      {error ? <Alert tone="error" className="mb-4">{error}</Alert> : null}

      {!d.legs.length ? (
        <EmptyState icon={<IconRoute />} text={<>{T.none}{d.nextDate ? <><br />{t(T.next, { date: formatDate(d.nextDate, locale, "weekday") })}</> : null}</>} />
      ) : (
        <ul className="grid gap-4 lg:grid-cols-2">
          {d.legs.map((l) => {
            const dest = locale === "ar" ? l.destination.nameAr : l.destination.nameEn;
            const live = l.trip?.status === "live";
            const done = l.trip?.status === "done";
            const kids = l.stops.filter((s) => s.dateState !== "absent").reduce((n, s) => n + s.children.length, 0);
            return (
              <li key={legKey(l)} className="rounded-2xl border border-[var(--line)] bg-[var(--card)] p-5">
                <div className="flex items-start justify-between gap-3">
                  <div className="min-w-0">
                    <p className="text-xs font-semibold uppercase tracking-wide text-brand-600 dark:text-brand-300">{l.serviceName}</p>
                    <h2 className="mt-0.5 text-lg font-bold">{t(l.leg === "outbound" ? T.morning : T.afternoon, { dest })}</h2>
                    <p className="mt-1 flex items-center gap-1.5 text-sm text-muted">
                      <IconClock width={15} height={15} /> {t(T.window, { from: formatTime(l.plannedStartMin, locale), to: formatTime(l.plannedEndMin, locale) })} · {t(T.passengers, { n: num(kids, locale) })}
                    </p>
                  </div>
                  {live ? <LiveDot label={l.trip!.simulated ? T.demo : T.live} demo={l.trip!.simulated} /> : done ? <span className="rounded-full bg-brand-50 px-2.5 py-1 text-xs font-semibold text-brand-700 dark:bg-brand-900/40 dark:text-brand-200">{T.done}</span> : null}
                </div>
                <ol className="mt-4 space-y-1.5">
                  {l.stops.map((s, i) => (
                    <li key={s.bookingId} className="flex items-center justify-between gap-2 text-sm">
                      <span className="min-w-0 truncate">
                        <span className="me-2 inline-grid h-5 w-5 place-items-center rounded-full bg-brand-50 text-[11px] font-bold text-brand-700 dark:bg-brand-900/40 dark:text-brand-200">{num(i + 1, locale)}</span>
                        {s.children.map((c) => c.firstName).join(locale === "ar" ? "، " : ", ")}
                        <span className="text-muted"> · {formatTime(s.plannedMin, locale)}</span>
                      </span>
                      {l.trip ? <StatusChip m={m} s={s.dateState === "absent" ? "absent" : stopStatus(l.trip, s.bookingId)} /> : null}
                    </li>
                  ))}
                </ol>
                <div className="mt-5 flex flex-wrap gap-2">
                  {live ? (
                    <Button onClick={() => setOpen({ key: legKey(l), simulate: l.trip!.simulated })}>{T.resume}</Button>
                  ) : isToday && !(done && !l.trip!.simulated) ? (
                    <Button disabled={!!busy} onClick={() => begin(l, false)}>{busy === legKey(l) + "false" ? m.common.loading : T.start}</Button>
                  ) : null}
                  {!live ? (
                    <Button variant="secondary" disabled={!!busy} onClick={() => begin(l, true)}>
                      {busy === legKey(l) + "true" ? m.common.loading : l.trip?.simulated ? T.replay : T.simulate}
                    </Button>
                  ) : null}
                </div>
                {!live ? <p className="mt-2 text-xs text-muted">{T.simulateHint}</p> : null}
              </li>
            );
          })}
        </ul>
      )}

      <PunctualityPanel m={m} locale={locale} p={pun.data} />
    </>
  );
}

function DayChip({ active, onClick, children }: { active: boolean; onClick: () => void; children: React.ReactNode }) {
  return (
    <button type="button" onClick={onClick} aria-pressed={active} className={cn("min-h-10 rounded-full px-4 text-sm font-medium", active ? "bg-brand-500 text-white" : "border border-[var(--line)] bg-[var(--card)] hover:border-brand-400")}>
      {children}
    </button>
  );
}

export function PunctualityPanel({ m, locale, p }: { m: AppMessages; locale: Locale; p: Punctuality | null }) {
  const T = m.ops.trip;
  if (!p) return null;
  return (
    <div className="mt-8 space-y-4">
      <h2 className="text-lg font-bold">{T.punctualityTitle}</h2>
      <div className="grid grid-cols-3 gap-3">
        <Stat label={T.onTimePct} value={p.onTimePct != null ? `${num(p.onTimePct, locale)}${locale === "ar" ? "٪" : "%"}` : "—"} tone="brand" />
        <Stat label={T.avgLate} value={p.avgLateMin != null ? t(T.minutes, { n: num(p.avgLateMin, locale) }) : "—"} />
        <Stat label={T.rating} value={p.rating != null ? <span className="inline-flex items-center gap-1">{num(p.rating, locale)} <IconStar width={16} height={16} className="text-accent-500" /></span> : T.noRating} />
      </div>
      <Panel title={T.logTitle}>
        {p.log.length ? (
          <ul className="divide-y divide-[var(--line)]">
            {p.log.map((e, i) => (
              <li key={i} className="flex flex-wrap items-center justify-between gap-2 py-2.5 text-sm">
                <span className="min-w-0">
                  <span className="font-medium">{e.children ?? T.kinds[e.kind].replace(/^./, (c) => c.toUpperCase())}</span>
                  <span className="text-muted"> · {formatDate(e.date, locale, "short")}{e.simulated ? ` · ${T.demo}` : ""}</span>
                </span>
                <PunctualLine m={m} locale={locale} e={e} />
              </li>
            ))}
          </ul>
        ) : (
          <p className="text-sm text-muted">{T.logEmpty}</p>
        )}
      </Panel>
    </div>
  );
}

/* ---- The live trip -------------------------------------------------------- */

function LiveTrip({
  m,
  locale,
  leg,
  trip,
  simulate,
  onTrip,
  onClose,
}: {
  m: AppMessages;
  locale: Locale;
  leg: TodayLeg;
  trip: TripState;
  simulate: boolean;
  onTrip: (t: TripState) => void;
  onClose: () => void;
}) {
  const T = m.ops.trip;
  const { backend } = useAuth();
  const dark = useIsDark();
  const [error, setError] = useState<string | null>(null);
  const [gps, setGps] = useState<"off" | "on" | "denied">("off");
  const [running, setRunning] = useState(simulate && trip.status === "live");
  const [sent, setSent] = useState(0);
  const [waOff, setWaOff] = useState(false);
  const tripRef = useRef(trip);
  tripRef.current = trip;
  const dest = locale === "ar" ? leg.destination.nameAr : leg.destination.nameEn;
  const vehicleKind: "car" | "bus" = leg.vehicleType ?? "car";
  const [confirmEnd, setConfirmEnd] = useState(false);

  const push = useCallback(
    async (p: Promise<TripState>) => {
      try {
        const before = tripRef.current.events.length;
        const next = await p;
        onTrip(next);
        if (next.events.length > before) {
          const r = await backend.sendTripMessages(next.id);
          if (r.sent) setSent((n) => n + r.sent);
          if (r.skipped === "not_configured") setWaOff(true);
        }
        return next;
      } catch (e) {
        setError(errorText(m, e));
        return null;
      }
    },
    [backend, m, onTrip],
  );

  // ---- Simulation: drive the route on a timer
  const route = useMemo<SimPoint[]>(
    () => simPlan(leg).route,
    // The stops don't change during a trip; rebuild only for another leg
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [leg.serviceId, leg.leg, leg.date],
  );
  const idx = useRef<number | null>(null);

  useEffect(() => {
    if (!running) return;
    // Resume where the vehicle is (first run: nearest point to its last position)
    if (idx.current == null) {
      idx.current = 0;
      const cur = tripRef.current;
      if (cur.lat != null && cur.lng != null && cur.events.length > 1) {
        let best = Infinity;
        route.forEach((p, k) => {
          const d = Math.abs(p.lat - cur.lat!) + Math.abs(p.lng - cur.lng!);
          if (d < best) {
            best = d;
            idx.current = k;
          }
        });
      }
    }
    let pause = 0;
    let stopped = false;
    let inFlight = false;
    const tick = async () => {
      if (stopped || inFlight) return;
      if (pause > 0) {
        pause--;
        return;
      }
      inFlight = true;
      try {
        // Return trip: everyone gets in at the school first
        const i = idx.current ?? 0;
        if (leg.leg === "return" && i === 0) {
          for (const s of leg.stops) {
            if (s.dateState === "absent" || stopStatus(tripRef.current, s.bookingId) !== "waiting") continue;
            await push(backend.markPassenger(tripRef.current.id, s.bookingId, "boarded"));
          }
        }
        const p = route[i];
        if (!p) {
          await push(backend.endTrip(tripRef.current.id));
          setRunning(false);
          return;
        }
        await push(backend.postPosition(tripRef.current.id, p.lat, p.lng));
        if (p.at?.kind === "stop" && p.at.ref) {
          const ref = p.at.ref;
          await new Promise((r) => setTimeout(r, TICK_MS * 1.5));
          const st = stopStatus(tripRef.current, ref);
          if (leg.leg === "outbound" && st !== "boarded" && st !== "absent") await push(backend.markPassenger(tripRef.current.id, ref, "boarded"));
          if (leg.leg === "return" && st === "boarded") await push(backend.markPassenger(tripRef.current.id, ref, "dropped"));
          pause = 1;
        }
        if (p.at?.kind === "dest") pause = 1;
        idx.current = i + 1;
      } finally {
        inFlight = false;
      }
    };
    const id = setInterval(() => void tick(), TICK_MS);
    void tick();
    return () => {
      stopped = true;
      clearInterval(id);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [running, route]);

  // ---- Real trip: share the phone's location while live
  useEffect(() => {
    if (simulate || trip.status !== "live" || !("geolocation" in navigator)) return;
    let last = 0;
    const id = navigator.geolocation.watchPosition(
      (pos) => {
        setGps("on");
        const now = Date.now();
        if (now - last < 5000) return;
        last = now;
        void push(backend.postPosition(tripRef.current.id, pos.coords.latitude, pos.coords.longitude));
      },
      (err) => setGps(err.code === err.PERMISSION_DENIED ? "denied" : "off"),
      { enableHighAccuracy: true, maximumAge: 4000, timeout: 20000 },
    );
    return () => navigator.geolocation.clearWatch(id);
  }, [simulate, trip.status, backend, push]);

  const live = trip.status === "live";
  const atDest = eventFor(trip, null, "at_destination");
  const markers = [
    ...leg.stops.map((s, i) => ({ id: s.bookingId, lat: s.lat, lng: s.lng, kind: "stop" as const, n: i + 1, label: s.children.map((c) => c.firstName).join(", ") })),
    ...(leg.destination.lat != null && leg.destination.lng != null ? [{ id: "dest", lat: leg.destination.lat, lng: leg.destination.lng, kind: "dest" as const, label: dest }] : []),
    ...(trip.lat != null && trip.lng != null ? [{ id: "vehicle", lat: trip.lat, lng: trip.lng, kind: vehicleKind }] : []),
  ];

  return (
    <>
      <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
        <div className="min-w-0">
          <p className="text-xs font-semibold text-brand-600 dark:text-brand-300">{leg.serviceName}</p>
          <h1 className="text-xl font-bold">{t(leg.leg === "outbound" ? T.morning : T.afternoon, { dest })}</h1>
        </div>
        {live ? <LiveDot label={trip.simulated ? T.demo : T.live} demo={trip.simulated} /> : <span className="rounded-full bg-brand-50 px-3 py-1 text-sm font-semibold text-brand-700 dark:bg-brand-900/40 dark:text-brand-200">{T.done}</span>}
      </div>

      {error ? <Alert tone="error" className="mb-3">{error}</Alert> : null}
      {!simulate && live && gps !== "on" ? <Alert tone={gps === "denied" ? "warning" : "info"} className="mb-3">{gps === "denied" ? T.gpsDenied : T.gpsOff}</Alert> : null}

      <div className="overflow-hidden rounded-2xl border border-[var(--line)]">
        <RouteMap routes={leg.path.length > 1 ? [{ id: "r", path: leg.path }] : []} markers={markers} fitKey={trip.id} label={T.trackTitle} dark={dark} attribution={m.location.attribution} className="h-72 sm:h-96" />
      </div>
      <p className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-muted">
        {sent ? <span>{t(T.whatsapp, { n: num(sent, locale) })}</span> : null}
        {waOff ? <span>{T.whatsappOff}</span> : null}
        {atDest ? <PunctualLine m={m} locale={locale} e={atDest} /> : null}
      </p>

      <ol className="mt-4 space-y-3">
        {leg.stops.map((s, i) => {
          const st = s.dateState === "absent" ? "absent" : stopStatus(trip, s.bookingId);
          const arrived = eventFor(trip, s.bookingId, "arrived");
          const names = s.children.map((c) => c.firstName).join(locale === "ar" ? "، " : ", ");
          return (
            <li key={s.bookingId} className={cn("rounded-2xl border bg-[var(--card)] p-4", st === "arrived" ? "border-accent-300" : "border-[var(--line)]")}>
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0">
                  <p className="font-semibold">
                    <span className="me-2 inline-grid h-6 w-6 place-items-center rounded-full bg-brand-500 text-xs font-bold text-white">{num(i + 1, locale)}</span>
                    {names}
                  </p>
                  <p className="mt-1 text-xs text-muted">
                    {t(T.due, { time: formatTime(s.plannedMin, locale) })}{s.label ? ` · ${(m.location.labels as Record<string, string>)[s.label] ?? s.label}` : ""}{s.district ? ` · ${s.district}` : ""}
                  </p>
                  {arrived ? <PunctualLine m={m} locale={locale} e={arrived} className="mt-1 block" /> : null}
                </div>
                <StatusChip m={m} s={st} />
              </div>
              {live && !simulate ? (
                <div className="mt-3 flex flex-wrap gap-2">
                  {st !== "boarded" && st !== "dropped" && st !== "absent" ? (
                    <>
                      <Button size="sm" onClick={() => void push(backend.markPassenger(trip.id, s.bookingId, "boarded"))}>
                        <IconCheck width={16} height={16} /> {T.boarded}
                      </Button>
                      {leg.leg === "outbound" ? (
                        <Button size="sm" variant="secondary" onClick={() => void push(backend.markPassenger(trip.id, s.bookingId, "absent"))}>
                          <IconX width={16} height={16} /> {T.absent}
                        </Button>
                      ) : null}
                    </>
                  ) : null}
                  {st === "absent" && s.dateState !== "absent" ? (
                    <Button size="sm" variant="secondary" onClick={() => void push(backend.markPassenger(trip.id, s.bookingId, "boarded"))}>{T.undoAbsent}</Button>
                  ) : null}
                  {st === "boarded" && leg.leg === "return" ? (
                    <Button size="sm" onClick={() => void push(backend.markPassenger(trip.id, s.bookingId, "dropped"))}>
                      <IconCheck width={16} height={16} /> {T.dropped}
                    </Button>
                  ) : null}
                  {s.parentPhone ? (
                    <a href={`tel:${s.parentPhone}`} className="inline-flex min-h-11 items-center gap-1.5 rounded-full border border-[var(--line)] px-4 text-sm font-medium" aria-label={`${T.call} ${formatSaudiMobile(s.parentPhone)}`}>
                      <IconPhone width={16} height={16} /> {T.call}
                    </a>
                  ) : null}
                </div>
              ) : null}
            </li>
          );
        })}
      </ol>

      <div className="sticky bottom-20 z-10 mt-6 flex flex-wrap gap-2 rounded-2xl border border-[var(--line)] bg-[var(--card)]/95 p-3 backdrop-blur lg:bottom-4">
        {live && simulate ? (
          <Button variant="secondary" onClick={() => setRunning((r) => !r)}>{running ? T.stop : T.simulate}</Button>
        ) : null}
        {live ? (
          <Button
            variant={simulate ? "secondary" : "primary"}
            onClick={() => {
              if (!simulate && !confirmEnd) {
                setConfirmEnd(true);
                return;
              }
              setRunning(false);
              void push(backend.endTrip(trip.id));
            }}
          >
            {confirmEnd ? T.endConfirm : T.end}
          </Button>
        ) : null}
        <Button variant="ghost" onClick={onClose}>
          {vehicleKind === "bus" ? <IconBus width={18} height={18} /> : <IconCar width={18} height={18} />} {m.ops.trip.title}
        </Button>
      </div>
    </>
  );
}
