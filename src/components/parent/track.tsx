"use client";

import { useEffect, useRef, useState } from "react";
import { useAuth } from "@/components/auth-provider";
import { Alert, Textarea } from "@/components/form";
import { IconBell, IconCheck, IconPhone, IconStar } from "@/components/icons";
import { AppLink as Link } from "@/components/link";
import { RouteMap, useIsDark } from "@/components/map/route-map-lazy";
import { Avatar, ErrorNote, LoadingBlocks, Panel, PlatePreview } from "@/components/ops/bits";
import { LiveDot, PunctualLine, eventFor, stopStatus } from "@/components/trips/trip-bits";
import { valueLabel } from "@/components/driver/labels";
import { Button, ButtonLink, cn } from "@/components/ui";
import type { TripEventKind, TripView } from "@/lib/data";
import { formatClock, formatDate, formatTime, riyadhToday } from "@/lib/domain/dates";
import { etaMinutes } from "@/lib/domain/trip-sim";
import { errorText, num, t } from "@/lib/format";
import { href, type Locale } from "@/lib/i18n";
import type { AppMessages } from "@/lib/messages/app.en";
import { useQueryParam } from "@/lib/nav";

export function TrackPage({ locale, m }: { locale: Locale; m: AppMessages }) {
  const T = m.ops.trip;
  const { backend, status } = useAuth();
  const bookingId = useQueryParam("b");
  const token = useQueryParam("t");
  const [view, setView] = useState<TripView | null>(null);
  const [error, setError] = useState<unknown>(null);
  const seen = useRef<number | null>(null);
  const [alerts, setAlerts] = useState<"off" | "on" | "blocked">("off");

  useEffect(() => {
    if (typeof Notification !== "undefined" && Notification.permission === "granted") setAlerts("on");
  }, []);

  useEffect(() => {
    if (!token && !bookingId) return;
    if (bookingId && !token && status !== "signed-in") return;
    let alive = true;
    const load = async () => {
      try {
        const v = token ? await backend.trackShared(token) : await backend.tripLive(bookingId!);
        if (!alive) return;
        setView(v);
        setError(null);
        const n = v.trip?.events.length ?? 0;
        if (seen.current != null && n > seen.current && typeof Notification !== "undefined" && Notification.permission === "granted") {
          const h = headline(m, locale, v);
          try {
            new Notification(h.title, { body: h.sub ?? "", tag: `masar-${v.bookingId}`, icon: "/icon-192.png" });
            navigator.vibrate?.(200);
          } catch {
            /* some phones only allow notifications from a service worker */
          }
        }
        seen.current = n;
      } catch (e) {
        if (alive) setError(e);
      }
    };
    void load();
    const id = setInterval(() => void load(), 3000);
    return () => {
      alive = false;
      clearInterval(id);
    };
  }, [backend, bookingId, token, status, m, locale]);

  if (bookingId && !token && status === "signed-out") {
    return (
      <Shell>
        <Alert tone="info">
          <ButtonLink href={`${href(locale, "/login")}?next=${encodeURIComponent(`${href(locale, "/track")}?b=${bookingId}`)}`} size="sm">{m.auth.loginCta}</ButtonLink>
        </Alert>
      </Shell>
    );
  }
  if (error) {
    const code = (error as { code?: string })?.code ?? String((error as Error)?.message ?? "");
    return (
      <Shell>
        {/link_expired/.test(code) ? <Alert tone="warning">{T.expired}</Alert> : <ErrorNote m={m} error={error} />}
      </Shell>
    );
  }
  if (!view) {
    return (
      <Shell>
        <LoadingBlocks n={3} />
      </Shell>
    );
  }
  return <TrackView m={m} locale={locale} v={view} alerts={alerts} setAlerts={setAlerts} />;
}

function Shell({ children }: { children: React.ReactNode }) {
  return <div className="container-page max-w-3xl py-6 sm:py-10">{children}</div>;
}

function names(v: TripView, locale: Locale) {
  return v.children.map((c) => c.firstName).join(locale === "ar" ? " و" : " & ");
}

/** The one line a parent needs: where things stand right now. */
function headline(m: AppMessages, locale: Locale, v: TripView): { title: string; sub?: string; tone: "wait" | "move" | "near" | "ok" | "muted" } {
  const T = m.ops.trip;
  const driver = v.driver ? (locale === "ar" ? v.driver.firstNameAr : v.driver.firstNameEn) : "";
  const kids = names(v, locale);
  const dest = v.destination ? (locale === "ar" ? v.destination.nameAr : v.destination.nameEn) : "";
  const trip = v.trip;
  const today = riyadhToday();
  if (!trip || (trip.status === "done" && trip.date !== today && !trip.simulated)) {
    return { title: t(T.notStarted, { driver, time: formatTime(v.schedule.pickupMin, locale) }), tone: "wait" };
  }
  const st = stopStatus(trip, v.bookingId);
  const home = v.pickup;
  const car = trip.lat != null && trip.lng != null ? { lat: trip.lat, lng: trip.lng } : null;
  if (st === "absent") return { title: t(T.markedAbsent, { children: kids, n: v.children.length }), tone: "muted" };
  if (trip.leg === "outbound") {
    if (st === "dropped") return { title: t(T.arrivedDest, { children: kids, dest }), tone: "ok" };
    if (st === "boarded") {
      const eta = car && v.destination?.lat != null ? etaMinutes(car, { lat: v.destination.lat, lng: v.destination.lng! }) : null;
      return { title: t(T.onBoard, { children: kids, n: v.children.length }), sub: eta ? `${dest} · ${t(T.etaMin, { n: num(eta, locale) })}` : undefined, tone: "ok" };
    }
    if (st === "arrived") return { title: t(T.atDoor, { driver }), tone: "near" };
    if (trip.status === "done") return { title: T.finished, tone: "muted" };
    const eta = car ? etaMinutes(car, home) : null;
    if (st === "near") return { title: t(T.nearHome, { driver }), sub: eta ? t(T.etaMin, { n: num(eta, locale) }) : undefined, tone: "near" };
    return { title: t(T.onTheWay, { driver }), sub: eta ? t(T.etaMin, { n: num(eta, locale) }) : undefined, tone: "move" };
  }
  // Return leg
  if (st === "dropped") return { title: t(T.droppedHome, { children: kids, n: v.children.length }), tone: "ok" };
  if (st === "waiting") {
    if (trip.status === "done") return { title: T.finished, tone: "muted" };
    return { title: t(T.notStartedReturn, { dest, time: formatTime(v.schedule.returnDepartMin, locale) }), tone: "wait" };
  }
  if (st === "arrived") return { title: t(T.atDoor, { driver }), tone: "near" };
  const eta = car ? etaMinutes(car, home) : null;
  return { title: t(st === "near" ? T.nearHome : T.onBoard, { driver, children: kids, n: v.children.length }), sub: eta ? t(T.etaMin, { n: num(eta, locale) }) : undefined, tone: st === "near" ? "near" : "move" };
}

const KIND_ORDER: TripEventKind[] = ["started", "near", "arrived", "boarded", "absent", "at_destination", "dropped", "ended"];

function TrackView({ m, locale, v, alerts, setAlerts }: { m: AppMessages; locale: Locale; v: TripView; alerts: "off" | "on" | "blocked"; setAlerts: (a: "off" | "on" | "blocked") => void }) {
  const T = m.ops.trip;
  const { backend } = useAuth();
  const dark = useIsDark();
  const [copied, setCopied] = useState(false);
  const trip = v.trip;
  const h = headline(m, locale, v);
  const driver = v.driver ? (locale === "ar" ? v.driver.firstNameAr : v.driver.firstNameEn) : "";
  const dest = v.destination ? (locale === "ar" ? v.destination.nameAr : v.destination.nameEn) : "";
  const veh = v.driver?.vehicle;
  const live = trip?.status === "live";

  const markers = [
    { id: "home", lat: v.pickup.lat, lng: v.pickup.lng, kind: "home" as const },
    ...(v.destination?.lat != null && v.destination.lng != null ? [{ id: "dest", lat: v.destination.lat, lng: v.destination.lng, kind: "dest" as const, label: dest }] : []),
    ...(trip && trip.lat != null && trip.lng != null && trip.status === "live" ? [{ id: "vehicle", lat: trip.lat, lng: trip.lng, kind: (veh?.type ?? "car") as "car" | "bus" }] : []),
  ];

  const events = (trip?.events ?? [])
    .filter((e) => e.kind !== "at_destination" && (e.kind !== "ended" || trip?.status === "done"))
    .sort((a, b) => a.at.localeCompare(b.at) || KIND_ORDER.indexOf(a.kind) - KIND_ORDER.indexOf(b.kind));

  async function share() {
    try {
      const r = await backend.shareTrip(v.bookingId);
      const url = `${window.location.origin}${href(locale, "/track")}?t=${r.token}`;
      const text = t(T.shareText, { children: names(v, locale) });
      if (navigator.share) {
        await navigator.share({ title: "Masar", text, url });
      } else {
        await navigator.clipboard.writeText(url);
        setCopied(true);
      }
    } catch {
      /* the share sheet was dismissed */
    }
  }

  async function enableAlerts() {
    if (typeof Notification === "undefined") return setAlerts("blocked");
    const p = await Notification.requestPermission();
    setAlerts(p === "granted" ? "on" : "blocked");
  }

  const tone = {
    wait: "bg-[var(--card)] border-[var(--line)]",
    move: "bg-brand-50 border-brand-200 dark:bg-brand-900/30 dark:border-brand-800",
    near: "bg-accent-50 border-accent-300 dark:bg-accent-700/20 dark:border-accent-700",
    ok: "bg-brand-500 border-brand-500 text-white",
    muted: "bg-[var(--page-subtle)] border-[var(--line)]",
  }[h.tone];

  return (
    <div className="container-page max-w-5xl py-5 sm:py-8">
      {v.shared ? <Alert tone="info" className="mb-4">{T.sharedBanner}</Alert> : (
        <Link href={`${href(locale, "/account/booking")}?id=${v.bookingId}`} className="mb-3 inline-block text-sm font-medium text-muted hover:text-[var(--ink)]">← {v.serviceName}</Link>
      )}
      <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
        <h1 className="text-2xl font-bold tracking-tight">{T.trackTitle}</h1>
        {live ? <LiveDot label={trip!.simulated ? T.demo : T.live} demo={trip!.simulated} /> : null}
      </div>

      <div className="grid gap-5 lg:grid-cols-[1fr_22rem]">
        <div className="space-y-4">
          <section className={cn("rounded-2xl border p-5", tone)} aria-live="polite">
            <p className="text-xl font-bold leading-snug">{h.title}</p>
            {h.sub ? <p className={cn("mt-1 text-sm", h.tone === "ok" ? "text-white/85" : "text-muted")}>{h.sub}</p> : null}
            {trip?.lastSeenAt && live ? <p className={cn("mt-2 text-xs", h.tone === "ok" ? "text-white/75" : "text-muted")}>{t(T.lastSeen, { time: formatClock(trip.lastSeenAt, locale) })}</p> : null}
          </section>

          <div className="overflow-hidden rounded-2xl border border-[var(--line)]">
            <RouteMap routes={v.path.length > 1 ? [{ id: "r", path: v.path }] : []} markers={markers} fitKey={`${v.bookingId}:${trip?.id ?? ""}`} label={T.trackTitle} dark={dark} attribution={m.location.attribution} className="h-72 sm:h-[26rem]" />
          </div>
          {trip?.simulated ? <p className="text-xs text-muted">{T.demoNote}</p> : null}

          <div className="flex flex-wrap gap-2">
            {!v.shared ? <Button variant="secondary" onClick={share}>{T.share}</Button> : null}
            <Button variant="secondary" onClick={enableAlerts} disabled={alerts === "on"}>
              <IconBell width={18} height={18} /> {alerts === "on" ? T.alertsOn : T.alerts}
            </Button>
          </div>
          {copied ? <Alert tone="success">{T.copied}</Alert> : null}
          {alerts === "blocked" ? <Alert tone="warning">{T.alertsBlocked}</Alert> : null}

          {!v.shared && trip?.status === "done" && stopStatus(trip, v.bookingId) !== "absent" ? <RateCard m={m} locale={locale} v={v} /> : null}
        </div>

        <aside className="space-y-4">
          {v.driver ? (
            <Panel>
              <div className="flex items-center gap-3">
                <Avatar name={driver} url={backend.mediaUrl(v.driver.photo)} size={52} />
                <div className="min-w-0">
                  <p className="font-bold">{driver}</p>
                  {veh ? <p className="text-sm text-muted">{[veh.make, veh.model].filter(Boolean).join(" ")}{veh.color ? ` · ${valueLabel("color", veh.color, locale)}` : ""}</p> : null}
                </div>
              </div>
              {veh?.plateDigits ? <div className="mt-3"><PlatePreview digits={veh.plateDigits} letters={veh.plateLetters ?? ""} size="sm" /></div> : null}
              {v.driver.phone ? (
                <a href={`tel:${v.driver.phone}`} className="mt-3 inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-full border border-[var(--line)] font-medium hover:border-brand-400">
                  <IconPhone width={18} height={18} /> {driver}
                </a>
              ) : null}
            </Panel>
          ) : null}

          <Panel title={T.timeline}>
            {events.length ? (
              <ol className="space-y-3">
                {events.map((e, i) => (
                  <li key={i} className="flex gap-3">
                    <span className="mt-0.5 grid h-6 w-6 shrink-0 place-items-center rounded-full bg-brand-500 text-white"><IconCheck width={14} height={14} /></span>
                    <div className="min-w-0">
                      <p className="text-sm font-semibold">{T.kinds[e.kind]} · <span className="font-normal text-muted">{formatClock(e.at, locale)}</span></p>
                      {e.plannedMin != null && ["arrived", "boarded", "at_destination", "dropped"].includes(e.kind) ? <PunctualLine m={m} locale={locale} e={e} className="text-muted" /> : null}
                    </div>
                  </li>
                ))}
              </ol>
            ) : (
              <p className="text-sm text-muted">{t(T.notStarted, { driver, time: formatTime(v.schedule.pickupMin, locale) })}</p>
            )}
            {trip && !eventFor(trip, null, "ended") ? null : trip ? <p className="mt-3 text-xs text-muted">{formatDate(trip.date, locale, "weekday")}</p> : null}
          </Panel>
        </aside>
      </div>
    </div>
  );
}

const TAGS = ["on_time", "safe", "friendly", "clean", "late", "rude", "unsafe"] as const;

function RateCard({ m, locale, v }: { m: AppMessages; locale: Locale; v: TripView }) {
  const T = m.ops.trip;
  const { backend } = useAuth();
  const [stars, setStars] = useState(v.rated?.stars ?? 0);
  const [tags, setTags] = useState<string[]>([]);
  const [comment, setComment] = useState(v.rated?.comment ?? "");
  const [done, setDone] = useState(!!v.rated);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  if (done) return <Alert tone="success">{T.rateThanks}</Alert>;
  return (
    <Panel title={T.rateTitle}>
      <div className="flex gap-1" role="radiogroup" aria-label={T.rateTitle}>
        {[1, 2, 3, 4, 5].map((n) => (
          <button key={n} type="button" role="radio" aria-checked={stars === n} aria-label={num(n, locale)} onClick={() => setStars(n)} className="grid h-11 w-11 place-items-center rounded-full hover:bg-accent-50">
            <IconStar width={28} height={28} className={n <= stars ? "fill-accent-400 text-accent-500" : "text-slate-300"} />
          </button>
        ))}
      </div>
      <div className="mt-3 flex flex-wrap gap-1.5">
        {TAGS.map((k) => {
          const on = tags.includes(k);
          return (
            <button key={k} type="button" aria-pressed={on} onClick={() => setTags(on ? tags.filter((x) => x !== k) : [...tags, k])} className={cn("min-h-9 rounded-full border px-3 text-sm", on ? "border-brand-500 bg-brand-50 font-semibold text-brand-700 dark:bg-brand-900/40 dark:text-brand-200" : "border-[var(--line)]")}>
              {T.rateTags[k]}
            </button>
          );
        })}
      </div>
      <Textarea className="mt-3" rows={2} placeholder={T.rateComment} aria-label={T.rateComment} value={comment} onChange={(e) => setComment(e.target.value)} />
      {error ? <Alert tone="error" className="mt-3">{error}</Alert> : null}
      <Button
        className="mt-3"
        disabled={!stars || busy}
        onClick={async () => {
          setBusy(true);
          setError(null);
          try {
            await backend.rateTrip(v.bookingId, v.trip!.date, stars, tags, comment);
            setDone(true);
          } catch (e) {
            setError(errorText(m, e));
          } finally {
            setBusy(false);
          }
        }}
      >
        {T.rateSend}
      </Button>
    </Panel>
  );
}
