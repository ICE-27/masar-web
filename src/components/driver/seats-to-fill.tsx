"use client";

import { useState } from "react";
import { useAuth } from "@/components/auth-provider";
import { Alert } from "@/components/form";
import { IconUsers } from "@/components/icons";
import { EmptyState, ErrorNote, LoadingBlocks, Panel, useLoad } from "@/components/ops/bits";
import { Button } from "@/components/ui";
import { weekdayNames } from "@/lib/domain/dates";
import { errorText, num, t } from "@/lib/format";
import type { Locale } from "@/lib/i18n";
import type { AppMessages } from "@/lib/messages/app.en";

/**
 * "Seats to fill" — families waiting on a route this driver already drives.
 *
 * Four of the drivers and bus owners we interviewed asked for exactly this:
 * they have empty seats and want the children who live near the stops they
 * already make, without a detour that makes the other children late. So every
 * row leads with the distance from where their own service starts, and with
 * how many seats that service has free.
 *
 * A driver never sees the address, the phone number or the child's name — the
 * district and the school are enough to judge the detour, and Masar makes the
 * introduction once the driver puts their hand up.
 */
export function SeatsToFill({ m, locale }: { m: AppMessages; locale: Locale }) {
  const L = m.ops.leads;
  const { backend, status } = useAuth();
  const [km, setKm] = useState(6);
  const list = useLoad(
    () => (status === "signed-in" ? backend.driverRouteRequests(km) : Promise.resolve([])),
    [backend, status, km],
  );
  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const days = weekdayNames(locale, "short");

  async function raise(id: string) {
    setBusy(id);
    setErr(null);
    try {
      await backend.driverRouteInterest(id);
      list.reload();
    } catch (e) {
      setErr(errorText(m, e));
    } finally {
      setBusy(null);
    }
  }

  return (
    <section>
      <header className="mb-5">
        <h1 className="text-2xl font-bold tracking-tight">{L.title}</h1>
        <p className="mt-1.5 text-sm leading-relaxed text-muted">{L.subtitle}</p>
      </header>

      <div className="mb-5 flex flex-wrap items-center gap-2">
        <span className="text-sm text-muted">{L.within}</span>
        {[3, 6, 10, 15].map((n) => (
          <button
            key={n}
            type="button"
            onClick={() => setKm(n)}
            aria-pressed={km === n}
            className={
              km === n
                ? "min-h-10 rounded-full border border-brand-500 bg-brand-500 px-4 text-sm font-semibold text-white"
                : "min-h-10 rounded-full border border-[var(--line)] px-4 text-sm hover:border-brand-400"
            }
          >
            {t(L.km, { n: num(n, locale) })}
          </button>
        ))}
      </div>

      {err ? <Alert tone="error">{err}</Alert> : null}

      {list.loading ? (
        <LoadingBlocks />
      ) : list.error ? (
        <ErrorNote m={m} error={list.error} />
      ) : !list.data?.length ? (
        <EmptyState text={L.empty} icon={<IconUsers />} />
      ) : (
        <ul className="space-y-3">
          {list.data.map((r) => (
            <li key={r.id}>
              <Panel>
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="min-w-0">
                    <p className="text-base font-semibold">
                      {r.destination
                        ? locale === "ar"
                          ? r.destination.nameAr
                          : r.destination.nameEn
                        : r.city}
                    </p>
                    <p className="mt-1 text-sm text-muted">
                      {r.district ? (locale === "ar" ? r.district.nameAr : r.district.nameEn) : r.city}
                      {" · "}
                      {t(L.children, { n: num(r.children, locale) })}
                      {" · "}
                      {r.days.map((d) => days[d]).join(" ")}
                    </p>
                    <p className="mt-1 text-sm">
                      <span className="font-semibold text-brand-600 dark:text-brand-300">
                        {t(L.away, { n: num(r.distanceKm, locale) })}
                      </span>
                      {" · "}
                      <span className="text-muted">
                        {r.serviceName} · {t(L.seatsFree, { n: num(r.seatsFree, locale) })}
                      </span>
                    </p>
                    {r.needsFemale ? (
                      <p className="mt-1 text-sm font-medium text-accent-700 dark:text-accent-300">{L.needsFemale}</p>
                    ) : null}
                    {r.note ? <p className="mt-2 text-sm">“{r.note}”</p> : null}
                  </div>

                  <div className="shrink-0">
                    {r.interested ? (
                      <span className="inline-flex min-h-11 items-center rounded-full bg-brand-50 px-4 text-sm font-semibold text-brand-700 dark:bg-brand-900/40 dark:text-brand-300">
                        {L.raised}
                      </span>
                    ) : (
                      <Button type="button" onClick={() => raise(r.id)} disabled={busy === r.id}>
                        {busy === r.id ? m.common.saving : L.raise}
                      </Button>
                    )}
                  </div>
                </div>
              </Panel>
            </li>
          ))}
        </ul>
      )}

      <p className="mt-5 text-sm leading-relaxed text-muted">{L.privacy}</p>
    </section>
  );
}
