"use client";

import { useMemo, useState, type FormEvent } from "react";
import { useAuth } from "@/components/auth-provider";
import { Alert, Field, Select } from "@/components/form";
import { Button } from "@/components/ui";
import { useLoad } from "@/components/ops/bits";
import { weekdayNames } from "@/lib/domain/dates";
import { errorText, num, t } from "@/lib/format";
import type { Locale } from "@/lib/i18n";
import type { AppMessages } from "@/lib/messages/app.en";

/**
 * "No driver covers my street yet" — the other half of the drivers' ask.
 *
 * A family records where they are and where the child needs to go, and every
 * driver whose route starts near them sees it on their own Seats to fill page.
 * Open to visitors: the parents who most need this have not signed up yet,
 * because nothing on the site covered their neighbourhood.
 */
export function RouteRequestForm({ m, locale }: { m: AppMessages; locale: Locale }) {
  const R = m.ops.routeReq;
  const { backend, profile } = useAuth();
  const geo = useLoad(
    async () => ({
      districts: await backend.listDistricts(),
      destinations: await backend.listDestinationsGeo(),
    }),
    [backend],
  );

  const [name, setName] = useState(profile?.fullName ?? "");
  const [phone, setPhone] = useState(profile?.phone ?? "");
  const [districtId, setDistrictId] = useState("");
  const [destinationId, setDestinationId] = useState("");
  const [children, setChildren] = useState(1);
  const [days, setDays] = useState<number[]>([0, 1, 2, 3, 4]);
  const [needsFemale, setNeedsFemale] = useState(false);
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [done, setDone] = useState(false);

  const dayNames = weekdayNames(locale, "short");
  const district = useMemo(
    () => geo.data?.districts.find((d) => d.id === districtId) ?? null,
    [geo.data, districtId],
  );

  async function submit(e: FormEvent) {
    e.preventDefault();
    setErr(null);
    if (!district) return setErr(R.pickDistrict);
    if (!/^05\d{8}$/.test(phone.replace(/\D/g, ""))) return setErr(R.phoneInvalid);
    setBusy(true);
    try {
      await backend.requestRoute({
        name: name.trim() || "Parent",
        phone: phone.replace(/\D/g, ""),
        city: district.city,
        districtId: district.id,
        // The district centre is enough for a driver to judge the detour, and
        // it means a family can ask without handing over their address.
        lat: district.lat,
        lng: district.lng,
        destinationId: destinationId || null,
        children,
        days,
        needsFemale,
        note: note.trim() || undefined,
      });
      setDone(true);
    } catch (e2) {
      setErr(errorText(m, e2));
    } finally {
      setBusy(false);
    }
  }

  if (done) {
    return (
      <Alert tone="success">
        <p className="font-semibold">{R.doneTitle}</p>
        <p className="mt-1">{R.doneBody}</p>
      </Alert>
    );
  }

  return (
    <form onSubmit={submit} className="space-y-4">
      {err ? <Alert tone="error">{err}</Alert> : null}

      <Field label={R.name}>
        {(p) => (
          <input
            {...p}
            value={name}
            onChange={(e) => setName(e.target.value)}
            autoComplete="name"
            className="h-11 w-full rounded-xl border border-[var(--line)] bg-[var(--page)] px-3"
          />
        )}
      </Field>

      <Field label={R.phone} hint={R.phoneHint}>
        {(p) => (
          <input
            {...p}
            value={phone}
            onChange={(e) => setPhone(e.target.value)}
            inputMode="tel"
            dir="ltr"
            autoComplete="tel"
            className="h-11 w-full rounded-xl border border-[var(--line)] bg-[var(--page)] px-3"
          />
        )}
      </Field>

      <Field label={R.district}>
        {(p) => (
          <Select {...p} value={districtId} onChange={(e) => setDistrictId(e.target.value)}>
            <option value="">{R.pickDistrict}</option>
            {(geo.data?.districts ?? []).map((d) => (
              <option key={d.id} value={d.id}>
                {(locale === "ar" ? d.nameAr : d.nameEn) + " · " + d.city}
              </option>
            ))}
          </Select>
        )}
      </Field>

      <Field label={R.destination} hint={R.destinationHint}>
        {(p) => (
          <Select {...p} value={destinationId} onChange={(e) => setDestinationId(e.target.value)}>
            <option value="">{R.anyDestination}</option>
            {(geo.data?.destinations ?? []).map((d) => (
              <option key={d.id} value={d.id}>
                {locale === "ar" ? d.nameAr : d.nameEn}
              </option>
            ))}
          </Select>
        )}
      </Field>

      <Field label={R.children}>
        {(p) => (
          <Select {...p} value={String(children)} onChange={(e) => setChildren(Number(e.target.value))}>
            {[1, 2, 3, 4, 5].map((n) => (
              <option key={n} value={n}>
                {num(n, locale)}
              </option>
            ))}
          </Select>
        )}
      </Field>

      <fieldset>
        <legend className="mb-2 text-sm font-semibold">{R.days}</legend>
        <div className="flex flex-wrap gap-2">
          {[0, 1, 2, 3, 4, 5, 6].map((d) => {
            const on = days.includes(d);
            return (
              <button
                key={d}
                type="button"
                aria-pressed={on}
                onClick={() => setDays((xs) => (on ? xs.filter((x) => x !== d) : [...xs, d].sort()))}
                className={
                  on
                    ? "min-h-11 min-w-11 rounded-full border border-brand-500 bg-brand-500 px-3 text-sm font-semibold text-white"
                    : "min-h-11 min-w-11 rounded-full border border-[var(--line)] px-3 text-sm hover:border-brand-400"
                }
              >
                {dayNames[d]}
              </button>
            );
          })}
        </div>
      </fieldset>

      <label className="flex items-start gap-3 text-sm">
        <input
          type="checkbox"
          checked={needsFemale}
          onChange={(e) => setNeedsFemale(e.target.checked)}
          className="mt-1 h-5 w-5 rounded border-[var(--line)]"
        />
        <span>{R.needsFemale}</span>
      </label>

      <Field label={R.note} hint={R.noteHint}>
        {(p) => (
          <textarea
            {...p}
            value={note}
            onChange={(e) => setNote(e.target.value)}
            rows={3}
            maxLength={400}
            className="w-full rounded-xl border border-[var(--line)] bg-[var(--page)] p-3"
          />
        )}
      </Field>

      <Button type="submit" disabled={busy} size="lg" className="w-full">
        {busy ? m.common.saving : R.submit}
      </Button>
      <p className="text-sm leading-relaxed text-muted">{t(R.privacy, { n: num(0, locale) })}</p>
    </form>
  );
}
