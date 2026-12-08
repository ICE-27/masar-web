"use client";

import { cn } from "@/components/ui";
import type { TripEvent, TripEventKind, TripState } from "@/lib/data";
import { formatClock, formatTime } from "@/lib/domain/dates";
import { num, t } from "@/lib/format";
import type { Locale } from "@/lib/i18n";
import type { AppMessages } from "@/lib/messages/app.en";

export type StopStatus = "waiting" | "near" | "arrived" | "boarded" | "absent" | "dropped";

/** Where one family's stop stands, from the trip's events. */
export function stopStatus(trip: TripState | null, bookingId: string): StopStatus {
  if (!trip) return "waiting";
  const has = (k: TripEventKind) => trip.events.some((e) => e.bookingId === bookingId && e.kind === k);
  if (has("absent")) return "absent";
  if (has("dropped")) return "dropped";
  if (has("boarded")) return "boarded";
  if (has("arrived")) return "arrived";
  if (has("near")) return "near";
  return "waiting";
}

export function eventFor(trip: TripState | null, bookingId: string | null, kind: TripEventKind): TripEvent | undefined {
  return trip?.events.find((e) => e.bookingId === bookingId && e.kind === kind);
}

/** "2 min late" / "on time" / "3 min early" */
export function lateText(m: AppMessages, locale: Locale, lateMin: number | null | undefined): string {
  if (lateMin == null) return "";
  const T = m.ops.trip;
  if (lateMin >= 2) return t(T.late, { n: num(lateMin, locale) });
  if (lateMin <= -2) return t(T.early, { n: num(-lateMin, locale) });
  return T.onTime;
}

export function lateTone(lateMin: number | null | undefined): string {
  if (lateMin == null) return "text-muted";
  if (lateMin >= 6) return "text-red-600 dark:text-red-400";
  if (lateMin >= 2) return "text-accent-700 dark:text-accent-300";
  return "text-brand-700 dark:text-brand-300";
}

/** "Due 7:13, arrived 7:15 · 2 min late" */
export function PunctualLine({ m, locale, e, className }: { m: AppMessages; locale: Locale; e: { kind: TripEventKind; plannedMin: number | null; lateMin: number | null; at: string }; className?: string }) {
  const T = m.ops.trip;
  return (
    <span className={cn("text-xs", className)}>
      {t(T.logLine, { planned: formatTime(e.plannedMin, locale), kind: T.kinds[e.kind], actual: formatClock(e.at, locale) })}
      {e.lateMin != null ? <span className={cn("ms-1 font-semibold", lateTone(e.lateMin))}>· {lateText(m, locale, e.lateMin)}</span> : null}
    </span>
  );
}

const TONES: Record<StopStatus, string> = {
  waiting: "bg-[var(--page-subtle)] text-muted",
  near: "bg-accent-50 text-accent-700 dark:bg-accent-700/20 dark:text-accent-200",
  arrived: "bg-accent-100 text-accent-800 dark:bg-accent-700/30 dark:text-accent-100",
  boarded: "bg-brand-100 text-brand-800 dark:bg-brand-900/50 dark:text-brand-100",
  absent: "bg-slate-100 text-slate-600 line-through dark:bg-slate-800 dark:text-slate-300",
  dropped: "bg-brand-500 text-white",
};

export function StatusChip({ m, s }: { m: AppMessages; s: StopStatus }) {
  return <span className={cn("inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-semibold", TONES[s])}>{m.ops.trip.status[s]}</span>;
}

export function LiveDot({ label, demo }: { label: string; demo?: boolean }) {
  return (
    <span className={cn("inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-bold", demo ? "bg-accent-100 text-accent-800 dark:bg-accent-700/30 dark:text-accent-100" : "bg-red-50 text-red-700 dark:bg-red-950/40 dark:text-red-300")}>
      <span className={cn("h-2 w-2 animate-pulse rounded-full", demo ? "bg-accent-500" : "bg-red-500")} />
      {label}
    </span>
  );
}
