"use client";

import { useEffect, useState } from "react";
import { useAuth } from "@/components/auth-provider";
import { Alert, Field, Input, Select, SubmitButton, Textarea } from "@/components/form";
import { IconBus, IconCalendar, IconCar, IconChart, IconCheck, IconChevron, IconClock, IconDownload, IconInbox, IconMoney, IconRoute, IconSettings, IconStar, IconUser, IconUsers, IconX } from "@/components/icons";
import { AreaShell, type AreaNavItem } from "@/components/ops/area-shell";
import { EmptyState, ErrorNote, KeyRow, LoadingBlocks, PageTitle, Panel, PlatePreview, Sar, Stat, StatusBadge, Switch, Tabs, useLoad } from "@/components/ops/bits";
import { cn } from "@/components/ui";
import type { AdminActivity, AdminBooking, AdminFeedback, AdminOverview, AdminParent, AdminRouteRequest, AdminService, BookingStatus, DocKind, DriverApplication, DriverDoc, PayoutRun, QueueItem, SettingsMap } from "@/lib/data";
import { formatClock, formatDate, formatMonth, formatStamp, riyadhDay, weekdayNames } from "@/lib/domain/dates";
import { formatSar } from "@/lib/domain/money";
import { errorText, localized, num, t, yearText } from "@/lib/format";
import { href, type Locale } from "@/lib/i18n";
import type { AppMessages } from "@/lib/messages/app.en";
import { useQueryParam, useNavigate } from "@/lib/nav";
import { formatSaudiMobile, validVatNumber } from "@/lib/validation";
import { docLabel, valueLabel } from "@/components/driver/labels";

export type AdminSection = "overview" | "drivers" | "bookings" | "parents" | "services" | "requests" | "feedback" | "activity" | "payouts" | "settings";

export function AdminArea({ locale, m, section }: { locale: Locale; m: AppMessages; section: AdminSection }) {
  const N = m.ops.admin.nav;
  const N2 = m.ops.adm2.nav;
  const items: AreaNavItem[] = [
    { key: "overview", path: "/admin", label: N.overview, icon: (p) => <IconChart {...p} /> },
    { key: "drivers", path: "/admin/drivers", label: N.drivers, icon: (p) => <IconUsers {...p} /> },
    { key: "bookings", path: "/admin/bookings", label: N.bookings, icon: (p) => <IconCalendar {...p} /> },
    { key: "parents", path: "/admin/parents", label: N2.parents, icon: (p) => <IconUser {...p} />, mobile: false },
    { key: "services", path: "/admin/services", label: N2.services, icon: (p) => <IconRoute {...p} />, mobile: false },
    // The route requests a parent or a visitor files. admin_route_requests()
    // existed with no page to show it, so nobody at Masar saw them.
    { key: "requests", path: "/admin/requests", label: N2.routeRequests, icon: (p) => <IconInbox {...p} />, mobile: false },
    { key: "feedback", path: "/admin/feedback", label: N2.feedback, icon: (p) => <IconStar {...p} />, mobile: false },
    { key: "activity", path: "/admin/activity", label: N2.activity, icon: (p) => <IconClock {...p} /> },
    { key: "payouts", path: "/admin/payouts", label: N.payouts, icon: (p) => <IconMoney {...p} />, mobile: false },
    { key: "settings", path: "/admin/settings", label: N.settings, icon: (p) => <IconSettings {...p} />, mobile: false },
  ];
  return (
    <AreaShell locale={locale} m={m} items={items} active={section} roles={["admin"]} label={m.ops.admin.title} here={items.find((i) => i.key === section)!.path} wide>
      {section === "overview" ? <Overview m={m} locale={locale} /> : null}
      {section === "drivers" ? <Drivers m={m} locale={locale} /> : null}
      {section === "bookings" ? <Bookings m={m} locale={locale} /> : null}
      {section === "parents" ? <Parents m={m} locale={locale} /> : null}
      {section === "services" ? <Services m={m} locale={locale} /> : null}
      {section === "requests" ? <RouteRequests m={m} locale={locale} /> : null}
      {section === "feedback" ? <Feedback m={m} locale={locale} /> : null}
      {section === "activity" ? <Activity m={m} locale={locale} /> : null}
      {section === "payouts" ? <Payouts m={m} locale={locale} /> : null}
      {section === "settings" ? <Settings m={m} locale={locale} /> : null}
    </AreaShell>
  );
}

function Overview({ m, locale }: { m: AppMessages; locale: Locale }) {
  const A = m.ops.admin;
  const { backend } = useAuth();
  const o = useLoad<AdminOverview>(() => backend.adminOverview(), [backend]);
  if (o.error) return <ErrorNote m={m} error={o.error} />;
  if (!o.data) return <LoadingBlocks />;
  const d = o.data;
  const max = Math.max(1, ...d.byMonth.map((x) => x.gmvH));
  return (
    <>
      <PageTitle title={A.title} />
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <Stat label={A.gmv} value={<Sar h={d.gmvH} locale={locale} />} />
        <Stat label={A.commission} value={<Sar h={d.commissionH} locale={locale} />} tone="brand" />
        <Stat label={A.vat} value={<Sar h={d.vatH} locale={locale} />} />
        <Stat label={A.refunds} value={<Sar h={d.refundsH} locale={locale} />} />
        <Stat label={A.driverOwed} value={<Sar h={d.driverOwedH} locale={locale} />} />
        <Stat label={A.paidOut} value={<Sar h={d.paidOutH} locale={locale} />} />
        <Stat label={A.wallets} value={<Sar h={d.walletsH} locale={locale} />} />
        <Stat label={A.failed} value={num(d.failedPayments, locale)} />
      </div>
      <div className="mt-6 grid gap-5 lg:grid-cols-3">
        <Panel title={A.byMonth} className="lg:col-span-2">
          {d.byMonth.length ? (
            <ul className="space-y-3">
              {d.byMonth.map((x) => (
                <li key={x.month}>
                  <div className="flex justify-between text-sm">
                    <span>{formatMonth(`${x.month}-01`, locale)}</span>
                    <span className="text-muted"><Sar h={x.gmvH} locale={locale} /> · {A.commission}: <Sar h={x.feeH} locale={locale} /></span>
                  </div>
                  <div className="mt-1 h-3 overflow-hidden rounded-full bg-[var(--page-subtle)]">
                    <div className="h-full rounded-full bg-brand-500" style={{ width: `${(x.gmvH / max) * 100}%` }} />
                  </div>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-muted">{m.ops.wallet.none}</p>
          )}
        </Panel>
        <div className="space-y-5">
          <Panel title={A.driversByStatus}>
            <dl className="divide-y divide-[var(--line)]">
              {Object.entries(d.drivers).map(([k, v]) => (
                <KeyRow key={k} label={(m.ops.common.driverStatus as Record<string, string>)[k] ?? k}>{num(v ?? 0, locale)}</KeyRow>
              ))}
            </dl>
          </Panel>
          <Panel title={A.bookingsByStatus}>
            <dl className="divide-y divide-[var(--line)]">
              {Object.entries(d.bookings).map(([k, v]) => (
                <KeyRow key={k} label={(m.ops.common.bookingStatus as Record<string, string>)[k] ?? k}>{num(v ?? 0, locale)}</KeyRow>
              ))}
              <KeyRow label={A.parents}>{num(d.parents, locale)}</KeyRow>
              <KeyRow label={A.liveServices}>{num(d.services, locale)}</KeyRow>
            </dl>
          </Panel>
        </div>
      </div>
    </>
  );
}

/* ---- Drivers -------------------------------------------------------------- */

function Drivers({ m, locale }: { m: AppMessages; locale: Locale }) {
  const A = m.ops.admin;
  const { backend } = useAuth();
  const navigate = useNavigate();
  const [id, setId] = useState<string | null>(null);
  const qId = useQueryParam("id");
  useEffect(() => {
    if (qId) setId(qId);
  }, [qId]);
  const q = useLoad<QueueItem[]>(() => backend.adminDriverQueue(), [backend]);
  const [filter, setFilter] = useState<"todo" | "all">("todo");
  if (id) {
    return (
      <DriverReview
        m={m}
        locale={locale}
        id={id}
        onBack={() => {
          setId(null);
          navigate(href(locale, "/admin/drivers"), { replace: true });
          void q.reload();
        }}
      />
    );
  }
  const rows = (q.data ?? []).filter((r) => filter === "all" || ["submitted", "under_review", "action_needed"].includes(r.status));
  return (
    <>
      <PageTitle title={A.queue} />
      <Tabs label={A.queue} value={filter} onChange={setFilter} items={[{ value: "todo", label: A.queue, count: (q.data ?? []).filter((r) => ["submitted", "under_review"].includes(r.status)).length }, { value: "all", label: m.ops.common.all }]} />
      <ErrorNote m={m} error={q.error} className="mb-4" />
      {q.loading && !q.data ? (
        <LoadingBlocks />
      ) : !rows.length ? (
        <EmptyState text={A.queueEmpty} />
      ) : (
        <div className="overflow-x-auto rounded-2xl border border-[var(--line)] bg-[var(--card)]">
          <table className="w-full min-w-[40rem] text-sm">
            <thead className="border-b border-[var(--line)] text-start text-xs text-muted">
              <tr>
                <th className="px-4 py-3 text-start font-medium">{A.applicant}</th>
                <th className="px-4 py-3 text-start font-medium">{m.ops.search.vehicle}</th>
                <th className="px-4 py-3 text-start font-medium">{A.documents}</th>
                <th className="px-4 py-3 text-start font-medium">{m.ops.common.from}</th>
                <th className="px-4 py-3 text-end font-medium" />
              </tr>
            </thead>
            <tbody className="divide-y divide-[var(--line)]">
              {rows.map((r) => (
                <tr key={r.id}>
                  <td className="px-4 py-3">
                    <p className="font-medium">{locale === "ar" ? r.nameAr || r.nameEn : r.nameEn || r.nameAr}</p>
                    <p className="text-xs text-muted">{r.gender ? m.ops.common.genders[r.gender] : ""} · {valueLabel("city", r.city, locale)}</p>
                  </td>
                  <td className="px-4 py-3">
                    <span className="inline-flex items-center gap-1.5">{r.vehicleType === "bus" ? <IconBus width={16} height={16} /> : <IconCar width={16} height={16} />} {r.vehicle}</span>
                  </td>
                  <td className="px-4 py-3">
                    {t(A.docs, { a: num(r.docsApproved, locale), t: num(r.docsTotal, locale) })}
                    {r.docsRejected ? <span className="ms-1 text-red-600">· {num(r.docsRejected, locale)} ✕</span> : null}
                  </td>
                  <td className="px-4 py-3">
                    <StatusBadge status={r.status} label={m.ops.common.driverStatus[r.status]} />
                    <p className="mt-1 text-xs text-muted">{r.submittedAt ? formatStamp(r.submittedAt, locale) : ""}</p>
                    {r.waitingDays != null ? (
                      <p className={cn("text-xs font-semibold", r.waitingDays >= 3 ? "text-red-600" : r.waitingDays >= 1 ? "text-accent-700 dark:text-accent-300" : "text-muted")}>
                        {r.waitingDays === 0 ? m.ops.adm2.waitingToday : t(m.ops.adm2.waiting, { n: num(r.waitingDays, locale) })}
                      </p>
                    ) : null}
                  </td>
                  <td className="px-4 py-3 text-end">
                    <button type="button" onClick={() => setId(r.id)} className="min-h-10 rounded-full border border-[var(--line)] px-4 font-medium hover:border-brand-400">
                      {m.ops.common.view}
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}

function DriverReview({ m, locale, id, onBack }: { m: AppMessages; locale: Locale; id: string; onBack: () => void }) {
  const A = m.ops.admin;
  const { backend } = useAuth();
  const app = useLoad<DriverApplication>(() => backend.adminDriver(id), [backend, id]);
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  if (app.error) return <ErrorNote m={m} error={app.error} />;
  if (!app.data) return <LoadingBlocks />;
  const a = app.data;
  const d = a.driver;
  const v = a.vehicle;
  const docs = new Map(a.documents.map((x) => [x.kind, x]));
  const allApproved = a.requiredDocs.every((k) => docs.get(k)?.status === "approved");

  async function decide(decision: "approve" | "action_needed" | "suspend") {
    setBusy(decision);
    setError(null);
    try {
      app.setData(await backend.decideDriver(id, decision, note));
    } catch (e) {
      setError(errorText(m, e));
    } finally {
      setBusy(null);
    }
  }

  return (
    <>
      <button type="button" onClick={onBack} className="mb-3 inline-flex min-h-10 items-center gap-1 text-sm font-medium text-muted hover:text-[var(--ink)]">
        <IconChevron width={16} height={16} className="rotate-180 rtl:rotate-0" /> {A.queue}
      </button>
      <PageTitle title={`${d.nameEn ?? ""} · ${d.nameAr ?? ""}`} action={<StatusBadge status={d.status} label={m.ops.common.driverStatus[d.status]} />} />
      <div className="grid gap-5 xl:grid-cols-[22rem_1fr]">
        <div className="space-y-5">
          <Panel title={A.applicant}>
            <dl className="divide-y divide-[var(--line)] text-sm">
              <KeyRow label={m.ops.dw.account.gender}>{d.gender ? m.ops.common.genders[d.gender] : "—"}</KeyRow>
              <KeyRow label={m.ops.dw.account.dob}>{d.dateOfBirth ? formatDate(d.dateOfBirth, locale) : "—"}</KeyRow>
              <KeyRow label={m.ops.dw.account.nationality}>{valueLabel("nationality", d.nationality, locale) || "—"}</KeyRow>
              <KeyRow label={m.ops.dw.account.city}>{valueLabel("city", d.city, locale) || "—"}</KeyRow>
              <KeyRow label={m.ops.dw.identity.idNumber}><bdi dir="ltr">{d.idNumber}</bdi></KeyRow>
              <KeyRow label={m.ops.dw.identity.idExpiry}>{d.idExpiry ? formatDate(d.idExpiry, locale) : "—"}</KeyRow>
              <KeyRow label={m.ops.dw.identity.policeIssued}>{d.policeIssued ? formatDate(d.policeIssued, locale) : "—"}</KeyRow>
              <KeyRow label={m.ops.dw.licence.type}>{d.licenceType ? m.ops.dw.licence.types[d.licenceType] : "—"} · <bdi dir="ltr">{d.licenceNumber}</bdi></KeyRow>
              <KeyRow label={m.ops.dw.licence.expiry}>{d.licenceExpiry ? formatDate(d.licenceExpiry, locale) : "—"}</KeyRow>
              <KeyRow label={m.wizard.account.email}><bdi dir="ltr">{d.email}</bdi></KeyRow>
              <KeyRow label={m.account.phoneSection}><bdi dir="ltr">{formatSaudiMobile(d.phone)}</bdi> {d.phoneVerified ? "✓" : ""}</KeyRow>
              <KeyRow label={m.ops.dw.payout.iban}><bdi dir="ltr" className="font-mono text-xs">{d.iban}</bdi></KeyRow>
              <KeyRow label={m.ops.dw.payout.holder}>{d.accountHolder}</KeyRow>
            </dl>
          </Panel>
          {v ? (
            <Panel title={m.ops.dw.steps.vehicle}>
              <p className="flex items-center gap-2 font-medium">{v.type === "bus" ? <IconBus /> : <IconCar />} {[v.make, v.model, yearText(v.year, locale) || null, valueLabel("color", v.color, locale)].filter(Boolean).join(" · ")}</p>
              <p className="mt-1 text-sm text-muted">{t(m.ops.common.seats, { n: num(v.seats ?? 0, locale) })}</p>
              {v.plateDigits ? <div className="mt-3"><PlatePreview digits={v.plateDigits} letters={v.plateLetters ?? ""} /></div> : null}
            </Panel>
          ) : null}
          <Panel title={A.decision}>
            <Field label={A.note} optional optionalText={m.common.optional}>
              {(p) => <Textarea {...p} value={note} onChange={(e) => setNote(e.target.value)} />}
            </Field>
            {!allApproved ? <p className="mt-3 text-xs text-muted">{A.allDocsFirst}</p> : null}
            {error ? <Alert tone="error" className="mt-3">{error}</Alert> : null}
            <div className="mt-4 flex flex-wrap gap-2">
              <button type="button" disabled={!allApproved || !!busy} onClick={() => decide("approve")} className="min-h-11 rounded-full bg-brand-500 px-5 text-sm font-semibold text-white disabled:opacity-50">{A.approveDriver}</button>
              <button type="button" disabled={!!busy} onClick={() => decide("action_needed")} className="min-h-11 rounded-full border border-accent-400 px-5 text-sm font-semibold text-accent-700 dark:text-accent-300">{A.actionNeeded}</button>
              <button type="button" disabled={!!busy} onClick={() => decide("suspend")} className="min-h-11 rounded-full px-4 text-sm font-medium text-red-600">{A.suspend}</button>
            </div>
          </Panel>
        </div>
        <div>
          <h2 className="mb-3 font-semibold">{A.documents}</h2>
          <ul className="grid gap-4 md:grid-cols-2">
            {a.requiredDocs.map((k) => (
              <DocReview key={k} m={m} locale={locale} kind={k} doc={docs.get(k)} onChange={(x) => app.setData(x)} />
            ))}
          </ul>
        </div>
      </div>
    </>
  );
}

function DocReview({ m, locale, kind, doc, onChange }: { m: AppMessages; locale: Locale; kind: DocKind; doc: DriverDoc | undefined; onChange: (a: DriverApplication) => void }) {
  const [zoom, setZoom] = useState(false);
  const A = m.ops.admin;
  const { backend } = useAuth();
  const [url, setUrl] = useState<string | null>(null);
  const [reason, setReason] = useState<keyof typeof A.rejectReasons>("blurry");
  const [other, setOther] = useState("");
  const [rejecting, setRejecting] = useState(false);
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    let alive = true;
    if (doc) backend.fileUrl(doc).then((u) => alive && setUrl(u));
    return () => {
      alive = false;
    };
  }, [doc, backend]);
  const pdf = doc?.path.endsWith(".pdf");
  return (
    <li className={cn("overflow-hidden rounded-2xl border bg-[var(--card)]", doc?.status === "approved" ? "border-brand-300 dark:border-brand-800" : doc?.status === "rejected" ? "border-red-300 dark:border-red-900" : "border-[var(--line)]")}>
      <div className="flex items-center justify-between gap-2 border-b border-[var(--line)] px-4 py-2.5">
        <p className="text-sm font-semibold">{docLabel(m, kind)}</p>
        {doc ? <StatusBadge status={doc.status === "approved" ? "approved" : doc.status === "rejected" ? "rejected" : "pending"} label={m.ops.dw.upload[doc.status]} /> : <span className="text-xs text-red-600">{A.missingDoc}</span>}
      </div>
      <div className="flex aspect-[4/3] items-center justify-center bg-[var(--page-subtle)]">
        {doc && url ? (
          pdf ? (
            <a href={url} target="_blank" rel="noreferrer" className="text-sm font-semibold text-brand-600 underline">{A.pdf}</a>
          ) : (
            <button type="button" onClick={() => setZoom(true)} aria-label={`${m.ops.adm2.zoom}: ${docLabel(m, kind)}`} className="h-full w-full cursor-zoom-in">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={url} alt={docLabel(m, kind)} className="h-full w-full object-contain" />
            </button>
          )
        ) : null}
      </div>
      {doc ? (
        <div className="space-y-2 px-4 py-3">
          {doc.expiry ? <p className="text-xs text-muted">{m.ops.dw.vehicle.expiry}: {formatDate(doc.expiry, locale)}</p> : null}
          {doc.status === "rejected" && doc.rejectReason ? <p className="text-xs text-red-600">{doc.rejectReason}</p> : null}
          {rejecting ? (
            <div className="space-y-2">
              <Select value={reason} onChange={(e) => setReason(e.target.value as keyof typeof A.rejectReasons)} className="min-h-10 py-2 text-sm">
                {(Object.keys(A.rejectReasons) as (keyof typeof A.rejectReasons)[]).map((r) => <option key={r} value={r}>{A.rejectReasons[r]}</option>)}
              </Select>
              <Input value={other} onChange={(e) => setOther(e.target.value)} placeholder={m.ops.common.note} className="min-h-10 py-2 text-sm" />
              <div className="flex gap-2">
                <button
                  type="button"
                  disabled={busy}
                  onClick={async () => {
                    setBusy(true);
                    try {
                      onChange(await backend.reviewDocument(doc.id, false, [A.rejectReasons[reason], other.trim()].filter(Boolean).join(" — ")));
                      setRejecting(false);
                    } finally {
                      setBusy(false);
                    }
                  }}
                  className="min-h-10 rounded-full bg-red-600 px-4 text-sm font-semibold text-white"
                >
                  {A.rejectDoc}
                </button>
                <button type="button" onClick={() => setRejecting(false)} className="min-h-10 px-3 text-sm text-muted">{m.common.cancel}</button>
              </div>
            </div>
          ) : (
            <div className="flex gap-2">
              <button
                type="button"
                disabled={busy || doc.status === "approved"}
                onClick={async () => {
                  setBusy(true);
                  try {
                    onChange(await backend.reviewDocument(doc.id, true, ""));
                  } finally {
                    setBusy(false);
                  }
                }}
                className="inline-flex min-h-10 items-center gap-1 rounded-full bg-brand-500 px-4 text-sm font-semibold text-white disabled:opacity-40"
              >
                <IconCheck width={14} height={14} /> {A.approve}
              </button>
              <button type="button" onClick={() => setRejecting(true)} className="inline-flex min-h-10 items-center gap-1 rounded-full border border-[var(--line)] px-4 text-sm font-medium hover:border-red-300 hover:text-red-600">
                <IconX width={14} height={14} /> {A.rejectDoc}
              </button>
            </div>
          )}
        </div>
      ) : null}
      {zoom && url ? <Lightbox m={m} url={url} alt={docLabel(m, kind)} onClose={() => setZoom(false)} /> : null}
    </li>
  );
}

function Lightbox({ m, url, alt, onClose }: { m: AppMessages; url: string; alt: string; onClose: () => void }) {
  useEffect(() => {
    const esc = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    document.addEventListener("keydown", esc);
    const prev = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      document.removeEventListener("keydown", esc);
      document.body.style.overflow = prev;
    };
  }, [onClose]);
  return (
    <div role="dialog" aria-modal="true" aria-label={alt} className="fixed inset-0 z-[1000] flex flex-col bg-black/90 p-3 sm:p-6" onClick={onClose}>
      <div className="flex items-center justify-between gap-3 text-white">
        <p className="font-semibold">{alt}</p>
        <div className="flex gap-2">
          <a href={url} target="_blank" rel="noreferrer" onClick={(e) => e.stopPropagation()} className="min-h-10 rounded-full border border-white/40 px-4 py-2 text-sm">{m.ops.admin.openFile}</a>
          <button type="button" onClick={onClose} aria-label={m.ops.adm2.close} className="grid h-10 w-10 place-items-center rounded-full bg-white/15"><IconX /></button>
        </div>
      </div>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={url} alt={alt} onClick={(e) => e.stopPropagation()} className="mx-auto mt-3 min-h-0 w-auto max-w-full flex-1 object-contain" />
    </div>
  );
}

/* ---- Bookings ------------------------------------------------------------- */

function Bookings({ m, locale }: { m: AppMessages; locale: Locale }) {
  const A = m.ops.admin;
  const B = m.ops.adm2;
  const C = m.ops.common;
  const { backend } = useAuth();
  const list = useLoad<AdminBooking[]>(() => backend.adminBookings(), [backend]);
  const [q, setQ] = useState("");
  const [st, setSt] = useState<BookingStatus | "all">("all");
  const [open, setOpen] = useState<string | null>(null);
  const rows = (list.data ?? []).filter((b) => {
    if (st !== "all" && b.status !== st) return false;
    const needle = q.trim().toLowerCase();
    if (!needle) return true;
    return [b.code, b.serviceName, b.parentName, b.parentPhone, b.driverName, b.driverNameEn, ...b.children.map((c) => c.firstName)]
      .filter(Boolean)
      .some((x) => String(x).toLowerCase().includes(needle));
  });
  const counts = (list.data ?? []).reduce<Record<string, number>>((a, b) => ({ ...a, [b.status]: (a[b.status] ?? 0) + 1 }), {});
  return (
    <>
      <PageTitle title={A.bookingsTitle} />
      <div className="mb-4 flex flex-wrap gap-2">
        <Input value={q} onChange={(e) => setQ(e.target.value)} placeholder={B.search} aria-label={B.search} className="max-w-xs min-h-11 py-2" />
        <Select value={st} onChange={(e) => setSt(e.target.value as BookingStatus | "all")} aria-label={B.allStatuses} className="max-w-[14rem] min-h-11 py-2">
          <option value="all">{B.allStatuses} ({num(list.data?.length ?? 0, locale)})</option>
          {(Object.keys(C.bookingStatus) as BookingStatus[]).map((k) => (
            <option key={k} value={k}>{C.bookingStatus[k]} ({num(counts[k] ?? 0, locale)})</option>
          ))}
        </Select>
      </div>
      <ErrorNote m={m} error={list.error} className="mb-4" />
      {!list.data ? (
        <LoadingBlocks />
      ) : !rows.length ? (
        <EmptyState text={m.ops.bk.empty} />
      ) : (
        <div className="overflow-x-auto rounded-2xl border border-[var(--line)] bg-[var(--card)]">
          <table className="w-full min-w-[56rem] text-sm">
            <thead className="border-b border-[var(--line)] text-xs text-muted">
              <tr>
                {[A.cols.code, m.ops.adm2.status, A.cols.trip, A.cols.driver, A.cols.days, A.cols.total, A.cols.fee, ""].map((h, i) => (
                  <th key={i} className="px-4 py-3 text-start font-medium">{h}</th>
                ))}
              </tr>
            </thead>
            <tbody className="divide-y divide-[var(--line)]">
              {rows.map((b) => (
                <BookingRow key={b.id} m={m} locale={locale} b={b} open={open === b.id} onToggle={() => setOpen(open === b.id ? null : b.id)} />
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}

function BookingRow({ m, locale, b, open, onToggle }: { m: AppMessages; locale: Locale; b: AdminBooking; open: boolean; onToggle: () => void }) {
  const B = m.ops.adm2;
  const C = m.ops.common;
  const paid = b.paidH > 0;
  return (
    <>
      <tr className={cn(open && "bg-[var(--page-subtle)]")}>
        <td className="px-4 py-3"><bdi dir="ltr" className="font-mono text-xs">{b.code}</bdi><p className="text-xs text-muted">{formatStamp(b.createdAt, locale)}</p></td>
        {/* A reviewer could not see the status without scrolling the table
            sideways, so it sits next to the code now. */}
        <td className="px-4 py-3"><StatusBadge status={b.status} label={C.bookingStatus[b.status]} /></td>
        <td className="px-4 py-3"><p className="font-medium">{b.serviceName}</p><p className="text-xs text-muted">{b.parentName ?? b.parentFirstName} · {b.children.map((c) => c.firstName).join(locale === "ar" ? "، " : ", ")}</p></td>
        <td className="px-4 py-3">{(locale === "ar" ? b.driverName : b.driverNameEn) ?? "—"}</td>
        <td className="px-4 py-3">{num(b.bookedDays, locale)}</td>
        <td className="px-4 py-3">
          {paid ? <Sar h={b.paidH} locale={locale} /> : <span className="text-muted" title={formatSar(b.totalH, locale)}>{B.unpaid}</span>}
          {b.refundedH ? <p className="text-xs text-accent-700 dark:text-accent-300">{B.refunded}: {formatSar(b.refundedH, locale)}</p> : null}
        </td>
        <td className="px-4 py-3">{paid ? <Sar h={b.feeH ?? 0} locale={locale} /> : <span className="text-muted">{B.unpaid}</span>}</td>
        <td className="px-4 py-3 text-end">
          <button type="button" onClick={onToggle} aria-expanded={open} className="min-h-10 rounded-full border border-[var(--line)] px-4 text-sm font-medium hover:border-brand-400">{open ? B.hide : B.details}</button>
        </td>
      </tr>
      {open ? (
        <tr className="bg-[var(--page-subtle)]">
          <td colSpan={8} className="px-4 pb-5">
            <div className="grid gap-4 md:grid-cols-3">
              <div>
                <p className="mb-2 text-xs font-semibold text-muted">{B.timeline}</p>
                <ul className="space-y-1 text-sm">
                  <li>{B.requested}: {formatStamp(b.createdAt, locale)}</li>
                  {b.respondedAt ? <li>{B.responded}: {formatStamp(b.respondedAt, locale)}</li> : null}
                  {b.paidAt ? <li>{B.paidAt}: {formatStamp(b.paidAt, locale)}</li> : null}
                  {b.cancelledAt ? <li>{B.cancelledAt}: {formatStamp(b.cancelledAt, locale)}{b.cancelReason ? ` · ${b.cancelReason}` : ""}</li> : null}
                  {b.rejectReason ? <li className="text-red-600">{b.rejectReason}</li> : null}
                  <li className="text-muted">{formatDate(b.firstDate, locale)} – {formatDate(b.lastDate, locale)} · {C.serviceTypes[b.serviceType]} · {C.legs[b.legs]}</li>
                  {b.district ? <li className="text-muted">{locale === "ar" ? b.district.nameAr : b.district.nameEn}</li> : null}
                </ul>
              </div>
              <div>
                <p className="mb-2 text-xs font-semibold text-muted">{B.payments}</p>
                {b.payments.length ? (
                  <ul className="space-y-1 text-sm">
                    {b.payments.map((p, i) => (
                      <li key={i} className={cn(p.status === "failed" && "text-red-600")}>
                        {formatSar(p.amountH, locale)} · {(m.ops.pay.methods as Record<string, string>)[p.method] ?? p.method}{p.last4 ? ` •${p.last4}` : ""} · {p.status === "failed" ? m.ops.adm2.kinds.payment_failed : B.paid} · {formatStamp(p.createdAt, locale)}
                      </li>
                    ))}
                  </ul>
                ) : (
                  <p className="text-sm text-muted">{B.noPayments}</p>
                )}
                <p className="mt-2 text-xs text-muted">{B.parent}: <bdi dir="ltr">{b.parentPhone ? formatSaudiMobile(b.parentPhone) : "—"}</bdi></p>
              </div>
              <div>
                <p className="mb-2 text-xs font-semibold text-muted">{B.invoices}</p>
                {b.invoices.length ? (
                  <ul className="space-y-1 text-sm">
                    {b.invoices.map((i) => (
                      <li key={i.id}>
                        <a href={`${href(locale, "/invoice")}?id=${i.id}`} className="font-mono text-brand-700 underline dark:text-brand-300"><bdi dir="ltr">{i.number}</bdi></a> · {formatSar(i.totalH, locale)}
                      </li>
                    ))}
                  </ul>
                ) : (
                  <p className="text-sm text-muted">—</p>
                )}
              </div>
            </div>
          </td>
        </tr>
      ) : null}
    </>
  );
}

/* ---- Parents, services, feedback, activity --------------------------------- */

function Parents({ m, locale }: { m: AppMessages; locale: Locale }) {
  const B = m.ops.adm2;
  const { backend } = useAuth();
  const list = useLoad<AdminParent[]>(() => backend.adminParents(), [backend]);
  const [q, setQ] = useState("");
  const rows = (list.data ?? []).filter((p) => !q.trim() || [p.name, p.email, p.phone, p.city].filter(Boolean).some((x) => String(x).toLowerCase().includes(q.trim().toLowerCase())));
  return (
    <>
      <PageTitle title={B.parentsTitle} subtitle={list.data ? num(list.data.length, locale) : undefined} />
      <Input value={q} onChange={(e) => setQ(e.target.value)} placeholder={B.search} aria-label={B.search} className="mb-4 max-w-xs min-h-11 py-2" />
      <ErrorNote m={m} error={list.error} className="mb-4" />
      {!list.data ? <LoadingBlocks /> : !rows.length ? <EmptyState text="—" /> : (
        <div className="overflow-x-auto rounded-2xl border border-[var(--line)] bg-[var(--card)]">
          <table className="w-full min-w-[48rem] text-sm">
            <thead className="border-b border-[var(--line)] text-xs text-muted">
              <tr>{[B.cols.name, B.cols.contact, B.cols.kids, B.cols.bookings, B.cols.paid, B.cols.joined].map((h) => <th key={h} className="px-4 py-3 text-start font-medium">{h}</th>)}</tr>
            </thead>
            <tbody className="divide-y divide-[var(--line)]">
              {rows.map((p) => (
                <tr key={p.id}>
                  <td className="px-4 py-3"><p className="font-medium">{p.name ?? "—"}</p><p className="text-xs text-muted">{valueLabel("city", p.city, locale)}{!p.onboarded ? <span className="ms-1 text-accent-700 dark:text-accent-300">· {B.onboarding}</span> : null}</p></td>
                  <td className="px-4 py-3"><bdi dir="ltr" className="block text-xs">{p.email}</bdi><bdi dir="ltr" className="block text-xs text-muted">{p.phone ? formatSaudiMobile(p.phone) : "—"}{p.phoneVerified ? " ✓" : ""}</bdi></td>
                  <td className="px-4 py-3">{num(p.children, locale)}</td>
                  <td className="px-4 py-3">{num(p.bookings, locale)}{p.activeBookings ? <span className="text-xs text-brand-700 dark:text-brand-300"> ({num(p.activeBookings, locale)} {m.ops.common.bookingStatus.confirmed})</span> : null}</td>
                  <td className="px-4 py-3">{p.paidH ? <Sar h={p.paidH} locale={locale} /> : "—"}</td>
                  <td className="px-4 py-3 text-xs text-muted">{formatStamp(p.createdAt, locale, false)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}

function Services({ m, locale }: { m: AppMessages; locale: Locale }) {
  const B = m.ops.adm2;
  const { backend } = useAuth();
  const list = useLoad<AdminService[]>(() => backend.adminServices(), [backend]);
  const [q, setQ] = useState("");
  const [busy, setBusy] = useState<string | null>(null);
  const [reason, setReason] = useState<Record<string, string>>({});
  const [error, setError] = useState<string | null>(null);
  const rows = (list.data ?? []).filter((s) => s.status !== "archived" && (!q.trim() || [s.name, s.driverNameEn, s.driverNameAr, s.destination?.nameEn, s.destination?.nameAr].filter(Boolean).some((x) => String(x).toLowerCase().includes(q.trim().toLowerCase()))));
  async function setStatus(s: AdminService, status: "active" | "paused") {
    setBusy(s.id);
    setError(null);
    try {
      list.setData(await backend.setServiceStatus(s.id, status, reason[s.id]));
    } catch (e) {
      setError(errorText(m, e));
    } finally {
      setBusy(null);
    }
  }
  return (
    <>
      <PageTitle title={B.servicesTitle} />
      <Input value={q} onChange={(e) => setQ(e.target.value)} placeholder={B.search} aria-label={B.search} className="mb-4 max-w-xs min-h-11 py-2" />
      <ErrorNote m={m} error={list.error} className="mb-4" />
      {error ? <Alert tone="error" className="mb-4">{error}</Alert> : null}
      {!list.data ? <LoadingBlocks /> : (
        <ul className="grid gap-4 md:grid-cols-2">
          {rows.map((s) => (
            <li key={s.id} className="rounded-2xl border border-[var(--line)] bg-[var(--card)] p-4">
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <p className="font-semibold">{localized(locale, s.nameAr, s.name)}</p>
                  <p className="text-xs text-muted">
                    {(locale === "ar" ? s.driverNameAr : s.driverNameEn) ?? "—"} · {s.destination ? (locale === "ar" ? s.destination.nameAr : s.destination.nameEn) : ""}
                  </p>
                </div>
                <StatusBadge status={s.status === "active" ? "approved" : "pending"} label={s.status === "active" ? m.ops.svc.active : m.ops.svc.paused} />
              </div>
              <p className="mt-2 text-sm text-muted">
                {s.vehicleType === "bus" ? <IconBus width={15} height={15} className="inline" /> : <IconCar width={15} height={15} className="inline" />} {t(m.ops.common.seats, { n: num(s.seats ?? 0, locale) })} · {t(B.families, { n: num(s.families, locale) })} · {t(B.coverage, { n: num(s.coverage, locale) })}
                {s.minDailyH ? ` · ${t(B.fromPrice, { p: formatSar(s.minDailyH, locale) })}` : ""}
                {s.rating != null ? ` · ${num(s.rating, locale)}★ (${num(s.ratings, locale)})` : ""}
              </p>
              <div className="mt-3 flex flex-wrap items-center gap-2">
                {s.status === "active" ? (
                  <>
                    <Input value={reason[s.id] ?? ""} onChange={(e) => setReason((r) => ({ ...r, [s.id]: e.target.value }))} placeholder={B.pauseReason} aria-label={B.pauseReason} className="min-h-10 flex-1 py-2 text-sm" />
                    <button type="button" disabled={busy === s.id} onClick={() => setStatus(s, "paused")} className="min-h-10 rounded-full border border-red-300 px-4 text-sm font-semibold text-red-600">{B.pause}</button>
                  </>
                ) : (
                  <button type="button" disabled={busy === s.id} onClick={() => setStatus(s, "active")} className="min-h-10 rounded-full bg-brand-500 px-4 text-sm font-semibold text-white">{B.resume}</button>
                )}
              </div>
            </li>
          ))}
        </ul>
      )}
    </>
  );
}

function Feedback({ m, locale }: { m: AppMessages; locale: Locale }) {
  const B = m.ops.adm2;
  const T = m.ops.trip;
  const { backend } = useAuth();
  const f = useLoad<AdminFeedback>(() => backend.adminFeedback(), [backend]);
  if (f.error) return <ErrorNote m={m} error={f.error} />;
  if (!f.data) return <LoadingBlocks />;
  return (
    <>
      <PageTitle title={B.feedbackTitle} subtitle={B.lowFirst} />
      <div className="mb-5 grid max-w-2xl grid-cols-2 gap-3 sm:grid-cols-3">
        <Stat label={B.avg} value={f.data.avg != null ? `${num(f.data.avg, locale)} ★` : "—"} tone="brand" />
        <Stat label={B.count} value={num(f.data.count, locale)} />
        <Stat label={B.lowCount} value={num(f.data.rows.filter((r) => r.stars <= 2).length, locale)} />
      </div>
      <TagBreakdown m={m} locale={locale} rows={f.data.rows} />
      {!f.data.rows.length ? <EmptyState text={B.feedbackEmpty} /> : (
        <ul className="space-y-3">
          {f.data.rows.map((r) => (
            <li key={r.bookingId + r.date} className={cn("rounded-2xl border bg-[var(--card)] p-4", r.stars <= 2 ? "border-red-300 dark:border-red-900" : "border-[var(--line)]")}>
              <div className="flex flex-wrap items-center justify-between gap-2">
                <p className="font-semibold"><span className={r.stars <= 2 ? "text-red-600" : "text-accent-600"}>{"★".repeat(r.stars)}</span><span className="text-slate-300">{"★".repeat(5 - r.stars)}</span> · {r.serviceName}</p>
                <p className="text-xs text-muted"><bdi dir="ltr">{r.code}</bdi> · {formatDate(r.date, locale)}</p>
              </div>
              <p className="mt-1 text-sm text-muted">{r.parentName} → {(locale === "ar" ? r.driverNameAr : r.driverNameEn) ?? ""}</p>
              {r.tags.length ? <p className="mt-2 flex flex-wrap gap-1">{r.tags.map((k) => <span key={k} className="rounded-full bg-[var(--page-subtle)] px-2 py-0.5 text-xs">{(T.rateTags as Record<string, string>)[k] ?? k}</span>)}</p> : null}
              {r.comment ? <p className="mt-2 text-sm">“{r.comment}”</p> : null}
            </li>
          ))}
        </ul>
      )}
    </>
  );
}

/**
 * Families waiting for a route nobody drives yet, and which drivers put their
 * hand up. The function behind this existed from the start; there was no page,
 * so the requests sat unread.
 */
function RouteRequests({ m, locale }: { m: AppMessages; locale: Locale }) {
  const B = m.ops.adm2;
  const R = m.ops.routeReq;
  const { backend } = useAuth();
  const list = useLoad<AdminRouteRequest[]>(() => backend.adminRouteRequests(), [backend]);
  const [q, setQ] = useState("");
  const [st, setSt] = useState<"open" | "matched" | "closed" | "all">("open");
  const days = weekdayNames(locale, "short");
  const rows = (list.data ?? []).filter((r) => {
    if (st !== "all" && r.status !== st) return false;
    const needle = q.trim().toLowerCase();
    if (!needle) return true;
    return [r.name, r.phone, r.city, r.destination?.nameEn, r.destination?.nameAr, r.note]
      .filter(Boolean)
      .some((x) => String(x).toLowerCase().includes(needle));
  });
  const counts = (list.data ?? []).reduce<Record<string, number>>((a, r) => ({ ...a, [r.status]: (a[r.status] ?? 0) + 1 }), {});
  return (
    <>
      <PageTitle title={B.routeRequests} subtitle={B.routeRequestsHint} />
      <div className="mb-4 flex flex-wrap gap-2">
        <Input value={q} onChange={(e) => setQ(e.target.value)} placeholder={B.search} aria-label={B.search} className="max-w-xs min-h-11 py-2" />
        <Select value={st} onChange={(e) => setSt(e.target.value as typeof st)} aria-label={B.allStatuses} className="max-w-[14rem] min-h-11 py-2">
          <option value="all">{B.allStatuses} ({num(list.data?.length ?? 0, locale)})</option>
          {(["open", "matched", "closed"] as const).map((k) => (
            <option key={k} value={k}>{R.statuses[k]} ({num(counts[k] ?? 0, locale)})</option>
          ))}
        </Select>
      </div>
      <ErrorNote m={m} error={list.error} className="mb-4" />
      {!list.data ? <LoadingBlocks /> : !rows.length ? <EmptyState text={B.routeRequestsEmpty} /> : (
        <ul className="grid gap-4 xl:grid-cols-2">
          {rows.map((r) => (
            <li key={r.id} className="rounded-2xl border border-[var(--line)] bg-[var(--card)] p-4">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div className="min-w-0">
                  <p className="font-semibold">{r.destination ? (locale === "ar" ? r.destination.nameAr : r.destination.nameEn) : "—"}</p>
                  <p className="mt-0.5 text-sm text-muted">
                    {valueLabel("city", r.city, locale)} · {t(B.childrenN, { n: num(r.children, locale) })}
                  </p>
                </div>
                <StatusBadge
                  status={r.status === "open" ? "pending" : r.status === "matched" ? "confirmed" : "draft"}
                  label={R.statuses[r.status]}
                />
              </div>
              <p className="mt-2 text-sm">{r.days.map((d) => days[d]).join(" · ")}</p>
              <p className="mt-1 text-xs text-muted">
                {r.name} · <bdi dir="ltr">{formatSaudiMobile(r.phone)}</bdi> · {formatStamp(r.createdAt, locale, false)}
              </p>
              {r.note ? <p className="mt-2 text-sm text-muted">“{r.note}”</p> : null}
              {r.interest.length ? (
                <div className="mt-3 border-t border-[var(--line)] pt-3">
                  <p className="text-xs font-semibold text-muted">{t(B.driversInterested, { n: num(r.interest.length, locale) })}</p>
                  <ul className="mt-1.5 space-y-1 text-sm">
                    {r.interest.map((i) => (
                      <li key={i.driverId}>
                        {(locale === "ar" ? i.nameAr : i.nameEn) ?? "—"}
                        {i.note ? <span className="text-muted"> — {i.note}</span> : null}
                      </li>
                    ))}
                  </ul>
                </div>
              ) : (
                <p className="mt-3 border-t border-[var(--line)] pt-3 text-sm text-muted">{B.noDriverYet}</p>
              )}
            </li>
          ))}
        </ul>
      )}
    </>
  );
}

/**
 * What parents complain about, counted. The ratings page listed every review's
 * tags but never added them up, so a problem reported twenty times looked no
 * different from one reported once. Low ratings are counted separately,
 * because "late" on a five-star review is not the same signal as "late" on a
 * one-star one.
 */
function TagBreakdown({ m, locale, rows }: { m: AppMessages; locale: Locale; rows: AdminFeedback["rows"] }) {
  const B = m.ops.adm2;
  const T = m.ops.trip;
  const tally = new Map<string, { all: number; low: number }>();
  for (const r of rows) {
    for (const tag of r.tags) {
      const cur = tally.get(tag) ?? { all: 0, low: 0 };
      cur.all += 1;
      if (r.stars <= 2) cur.low += 1;
      tally.set(tag, cur);
    }
  }
  const ranked = [...tally.entries()].sort((a, b) => b[1].low - a[1].low || b[1].all - a[1].all).slice(0, 8);
  if (!ranked.length) return null;
  const max = Math.max(...ranked.map(([, v]) => v.all));
  return (
    <Panel title={B.commonThemes} className="mb-5">
      <p className="mb-3 text-sm text-muted">{B.commonThemesHint}</p>
      <ul className="space-y-2">
        {ranked.map(([tag, v]) => (
          <li key={tag} className="grid grid-cols-[10rem_1fr_auto] items-center gap-3 text-sm">
            <span className="truncate font-medium">{(T.rateTags as Record<string, string>)[tag] ?? tag}</span>
            <span className="h-2.5 overflow-hidden rounded-full bg-[var(--page-subtle)]">
              <span
                className={cn("block h-full rounded-full", v.low > 0 ? "bg-red-500" : "bg-brand-500")}
                style={{ width: `${Math.round((v.all / max) * 100)}%` }}
              />
            </span>
            <span className="tabular-nums text-muted">
              {num(v.all, locale)}
              {v.low > 0 ? <span className="ms-1.5 font-semibold text-red-600 dark:text-red-400">({num(v.low, locale)} ★≤2)</span> : null}
            </span>
          </li>
        ))}
      </ul>
    </Panel>
  );
}

function Activity({ m, locale }: { m: AppMessages; locale: Locale }) {
  const B = m.ops.adm2;
  const T = m.ops.trip;
  const { backend } = useAuth();
  const a = useLoad<AdminActivity>(() => backend.adminActivity(), [backend]);
  useEffect(() => {
    const id = setInterval(() => void a.reload(), 15000);
    return () => clearInterval(id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  if (a.error) return <ErrorNote m={m} error={a.error} />;
  if (!a.data) return <LoadingBlocks />;
  const kinds = B.kinds as Record<string, string>;
  const actors = B.actors as Record<string, string>;
  return (
    <>
      <PageTitle title={B.activityTitle} subtitle={t(B.whatsapp, { sent: num(a.data.outbox.sent, locale), waiting: num(a.data.outbox.waiting, locale), failed: num(a.data.outbox.failed, locale) })} />
      <Panel title={B.liveNow} className="mb-5">
        {a.data.live.length ? (
          <ul className="space-y-2">
            {a.data.live.map((x) => (
              <li key={x.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
                <span><span className="font-semibold">{x.serviceName}</span> · {(locale === "ar" ? x.driverNameAr : x.driverNameEn) ?? ""} · {m.ops.common.legs[x.leg]}</span>
                <span className="flex items-center gap-2"><LiveBadge label={x.simulated ? T.demo : T.live} /> <span className="text-xs text-muted">{x.lastSeenAt ? t(T.lastSeen, { time: formatClock(x.lastSeenAt, locale) }) : ""}</span></span>
              </li>
            ))}
          </ul>
        ) : (
          <p className="text-sm text-muted">{B.noLive}</p>
        )}
      </Panel>
      <div className="overflow-x-auto rounded-2xl border border-[var(--line)] bg-[var(--card)]">
        <table className="w-full min-w-[40rem] text-sm">
          <tbody className="divide-y divide-[var(--line)]">
            {a.data.rows.map((r, i) => (
              <tr key={i}>
                <td className="whitespace-nowrap px-4 py-2.5 text-xs text-muted">{formatStamp(r.at, locale)}</td>
                <td className="px-4 py-2.5 font-medium">{kinds[r.kind] ?? r.kind}</td>
                <td className="px-4 py-2.5"><bdi>{r.ref}</bdi></td>
                <td className="px-4 py-2.5 text-xs text-muted">{r.actor ? actors[r.actor] ?? r.actor : ""}</td>
                <td className="px-4 py-2.5 text-end">{r.amountH != null ? <Sar h={r.amountH} locale={locale} /> : null}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}

function LiveBadge({ label }: { label: string }) {
  return (
    <span className="inline-flex items-center gap-1 rounded-full bg-red-50 px-2 py-0.5 text-xs font-bold text-red-700 dark:bg-red-950/40 dark:text-red-300">
      <span className="h-1.5 w-1.5 animate-pulse rounded-full bg-red-500" /> {label}
    </span>
  );
}

/* ---- Payouts -------------------------------------------------------------- */

function Payouts({ m, locale }: { m: AppMessages; locale: Locale }) {
  const A = m.ops.admin;
  const { backend } = useAuth();
  const runs = useLoad<PayoutRun[]>(() => backend.payoutRuns(), [backend]);
  const [last, setLast] = useState<PayoutRun | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  function csv(run: PayoutRun) {
    const rows = [["driver", "account_holder", "bank", "iban", "amount_sar", "status"], ...(run.rows ?? []).map((r) => [r.name, r.accountHolder ?? "", r.bankName ?? "", r.iban ?? "", (r.amountH / 100).toFixed(2), r.status])];
    const text = rows.map((r) => r.map((c) => `"${String(c).replace(/"/g, '""')}"`).join(",")).join("\n");
    const blob = new Blob(["﻿" + text], { type: "text/csv;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `masar-payouts-${new Date().toISOString().slice(0, 10)}.csv`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  return (
    <>
      <PageTitle title={A.payoutsTitle} subtitle={A.payoutsText} />
      <div className="flex flex-wrap gap-3">
        <button
          type="button"
          disabled={busy}
          onClick={async () => {
            setBusy(true);
            setError(null);
            try {
              const r = await backend.payoutRun();
              setLast(r);
              await runs.reload();
            } catch (e) {
              setError(errorText(m, e));
            } finally {
              setBusy(false);
            }
          }}
          className="min-h-12 rounded-full bg-brand-500 px-6 font-semibold text-white disabled:opacity-60"
        >
          {busy ? m.common.loading : A.runPayouts}
        </button>
        {last ? (
          <button type="button" onClick={() => csv(last)} className="inline-flex min-h-12 items-center gap-2 rounded-full border border-[var(--line)] px-5 font-medium">
            <IconDownload width={18} height={18} /> {A.downloadCsv}
          </button>
        ) : null}
      </div>
      {error ? <Alert tone="error" className="mt-4">{error}</Alert> : null}
      {last ? (
        <Panel className="mt-5" title={t(A.lastRun, { n: num(last.count, locale), amount: formatSar(last.totalH, locale) })}>
          <ul className="divide-y divide-[var(--line)] text-sm">
            {(last.rows ?? []).map((r) => (
              <li key={r.driverId} className="flex justify-between gap-3 py-2">
                <span>{r.name} · <bdi dir="ltr" className="text-muted">{r.iban?.slice(0, 4)}••••{r.iban?.slice(-4)}</bdi></span>
                <Sar h={r.amountH} locale={locale} className="font-semibold" />
              </li>
            ))}
          </ul>
        </Panel>
      ) : null}
      <Panel className="mt-5" title={m.ops.earn.payouts}>
        {(runs.data ?? []).length ? (
          <ul className="divide-y divide-[var(--line)] text-sm">
            {(runs.data ?? []).map((r) => (
              <li key={r.id} className="flex justify-between gap-3 py-2">
                <span>{r.createdAt ? formatDate(riyadhDay(r.createdAt), locale) : ""} · {num(r.count, locale)}</span>
                <Sar h={r.totalH} locale={locale} className="font-semibold" />
              </li>
            ))}
          </ul>
        ) : (
          <p className="text-sm text-muted">{A.noRuns}</p>
        )}
      </Panel>
    </>
  );
}

/* ---- Settings ------------------------------------------------------------- */

const PCT_KEYS = ["masar_fee_rate", "vat_rate"];
const NUM_KEYS = ["discount_t1_days", "discount_t1_pct", "discount_t2_days", "discount_t2_pct", "request_hold_hours", "payment_hold_hours", "hold_cutoff_hours", "schedule_notice_days", "cancel_notice_days", "max_vehicle_age", "min_driver_age", "min_lead_days"];

function Settings({ m, locale }: { m: AppMessages; locale: Locale }) {
  const A = m.ops.admin;
  const { backend } = useAuth();
  const s = useLoad<SettingsMap>(() => backend.adminSettings(), [backend]);
  const [f, setF] = useState<Record<string, string | boolean>>({});
  const [holidays, setHolidays] = useState<{ from: string; to: string; name?: string }[]>([]);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState<{ tone: "success" | "error"; text: string } | null>(null);
  useEffect(() => {
    if (!s.data) return;
    const d = s.data;
    const x: Record<string, string | boolean> = {};
    for (const k of PCT_KEYS) x[k] = String(Math.round(Number(d[k] ?? 0) * 10000) / 100);
    for (const k of NUM_KEYS) x[k] = String(d[k] ?? "");
    x.wallet_demo_h = String(Number(d.wallet_demo_h ?? 0) / 100);
    x.vat_number = d.vat_number ? String(d.vat_number) : "";
    x.vat_on_fee = d.vat_on_fee === true;
    x.demo_mode = d.demo_mode === true;
    setF(x);
    setHolidays(Array.isArray(d.holidays) ? (d.holidays as { from: string; to: string; name?: string }[]) : []);
  }, [s.data]);
  if (s.error) return <ErrorNote m={m} error={s.error} />;
  if (!s.data) return <LoadingBlocks />;
  const label = (k: string) => (A.settings as Record<string, string>)[k] ?? k;
  return (
    <>
      <PageTitle title={A.settingsTitle} />
      <form
        onSubmit={async (e) => {
          e.preventDefault();
          setBusy(true);
          setMsg(null);
          try {
            const out: SettingsMap = {};
            for (const k of PCT_KEYS) out[k] = Number(f[k]) / 100;
            for (const k of NUM_KEYS) out[k] = Number(f[k]);
            out.wallet_demo_h = Math.round(Number(f.wallet_demo_h) * 100);
            const vatRaw = f.vat_number ? String(f.vat_number).trim() : "";
            if (vatRaw && !validVatNumber(vatRaw)) {
              setMsg({ tone: "error", text: A.vatNumberInvalid });
              setBusy(false);
              return;
            }
            out.vat_number = vatRaw || null;
            out.vat_on_fee = !!f.vat_on_fee;
            out.demo_mode = !!f.demo_mode;
            out.holidays = holidays.filter((h) => h.from && h.to);
            await backend.saveSettings(out);
            setMsg({ tone: "success", text: A.settingsSaved });
          } catch (err) {
            setMsg({ tone: "error", text: errorText(m, err) });
          } finally {
            setBusy(false);
          }
        }}
        className="space-y-5"
      >
        {/* Until this is set, every invoice Masar issues is a receipt, not a
            tax invoice. A reviewer found the field empty with nothing saying so. */}
        {!f.vat_number || !validVatNumber(String(f.vat_number)) ? (
          <Alert tone="warning">{A.vatNumberMissing}</Alert>
        ) : null}
        <Panel>
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {PCT_KEYS.map((k) => (
              <Field key={k} label={`${label(k)} (${A.percent})`}>{(p) => <Input {...p} type="number" step="0.01" dir="ltr" value={String(f[k] ?? "")} onChange={(e) => setF((x) => ({ ...x, [k]: e.target.value }))} />}</Field>
            ))}
            {NUM_KEYS.map((k) => (
              <Field key={k} label={label(k)}>{(p) => <Input {...p} type="number" dir="ltr" value={String(f[k] ?? "")} onChange={(e) => setF((x) => ({ ...x, [k]: e.target.value }))} />}</Field>
            ))}
            <Field label={label("wallet_demo_h")}>{(p) => <Input {...p} type="number" dir="ltr" value={String(f.wallet_demo_h ?? "")} onChange={(e) => setF((x) => ({ ...x, wallet_demo_h: e.target.value }))} />}</Field>
            <Field label={label("vat_number")} hint={A.vatNumberHint} error={f.vat_number && !validVatNumber(String(f.vat_number)) ? A.vatNumberInvalid : undefined}>
              {(p) => <Input {...p} dir="ltr" inputMode="numeric" maxLength={15} className="rtl:text-right" value={String(f.vat_number ?? "")} onChange={(e) => setF((x) => ({ ...x, vat_number: e.target.value.replace(/\D/g, "").slice(0, 15) }))} />}
            </Field>
          </div>
          <div className="mt-4 grid gap-x-8 sm:grid-cols-2">
            {(["vat_on_fee", "demo_mode"] as const).map((k) => (
              <div key={k} className="flex items-center justify-between gap-3 py-2">
                <span className="text-sm font-medium">{label(k)}</span>
                <Switch checked={!!f[k]} label={label(k)} onChange={(v) => setF((x) => ({ ...x, [k]: v }))} />
              </div>
            ))}
          </div>
        </Panel>
        <Panel title={label("holidays")}>
          <ul className="space-y-2">
            {holidays.map((h, i) => (
              <li key={i} className="grid gap-2 sm:grid-cols-[1fr_1fr_2fr_auto]">
                <Input type="date" aria-label={A.holidayFrom} value={h.from} onChange={(e) => setHolidays((x) => x.map((y, j) => (j === i ? { ...y, from: e.target.value } : y)))} />
                <Input type="date" aria-label={A.holidayTo} value={h.to} onChange={(e) => setHolidays((x) => x.map((y, j) => (j === i ? { ...y, to: e.target.value } : y)))} />
                <Input aria-label={A.holidayName} placeholder={A.holidayName} value={h.name ?? ""} onChange={(e) => setHolidays((x) => x.map((y, j) => (j === i ? { ...y, name: e.target.value } : y)))} />
                <button type="button" aria-label={m.common.delete} onClick={() => setHolidays((x) => x.filter((_, j) => j !== i))} className="inline-flex h-12 w-12 items-center justify-center rounded-full text-muted hover:text-red-600"><IconX /></button>
              </li>
            ))}
          </ul>
          <button type="button" onClick={() => setHolidays((x) => [...x, { from: "", to: "", name: "" }])} className="mt-3 min-h-10 text-sm font-medium text-brand-600 dark:text-brand-300">+ {A.addHoliday}</button>
        </Panel>
        {msg ? <Alert tone={msg.tone}>{msg.text}</Alert> : null}
        <SubmitButton busy={busy} busyText={m.common.saving}>{m.common.save}</SubmitButton>
      </form>
      <p className="mt-4 text-xs text-muted">{locale === "ar" ? "تُطبق النسب الجديدة على الحجوزات الجديدة فقط؛ تحتفظ كل فاتورة بالنسب التي صدرت بها." : "New rates apply to new bookings only; every booking keeps the rates it was made with."}</p>
    </>
  );
}
