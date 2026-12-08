"use client";

import { useEffect, useState, type FormEvent, type ReactNode } from "react";
import { useAuth } from "@/components/auth-provider";
import { Alert, Field, Input, PasswordInput, SubmitButton } from "@/components/form";
import { AppLink as Link } from "@/components/link";
import { Logo } from "@/components/logo";
import { errorText, t } from "@/lib/format";
import { href, type Locale } from "@/lib/i18n";
import type { AppMessages } from "@/lib/messages/app.en";
import { useNavigate } from "@/lib/nav";
import { signUpSchema } from "@/lib/validation";

function Card({ locale, title, subtitle, children, m }: { locale: Locale; title: string; subtitle: string; children: ReactNode; m: AppMessages }) {
  return (
    <div className="mesh-hero min-h-[calc(100dvh-4rem)] py-10 sm:py-16">
      <div className="container-page max-w-md">
        <div className="rounded-3xl border border-[var(--line)] bg-[var(--card)] p-6 shadow-[var(--shadow-soft)] sm:p-8">
          <div className="mb-6 flex justify-center">
            <Logo locale={locale} />
          </div>
          <h1 className="text-center text-2xl font-bold tracking-tight">{title}</h1>
          <p className="mt-2 text-center text-sm text-muted">{subtitle}</p>
          {children}
          <div className="mt-6 border-t border-[var(--line)] pt-5 text-center text-sm">
            <Link href={href(locale, "/login")} className="font-semibold text-brand-600 underline underline-offset-4 dark:text-brand-300">
              {m.auth.backToLogin}
            </Link>
          </div>
        </div>
      </div>
    </div>
  );
}

export function ForgotForm({ locale, m }: { locale: Locale; m: AppMessages }) {
  const A = m.auth;
  const { backend } = useAuth();
  const [email, setEmail] = useState("");
  const [sent, setSent] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    const v = email.trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v)) {
      setError(errorText(m, "emailInvalid"));
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await backend.requestPasswordReset(v, `${window.location.origin}${href(locale, "/reset")}`);
      setSent(v);
    } catch (err) {
      setError(errorText(m, err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Card locale={locale} m={m} title={A.forgotTitle} subtitle={A.forgotSubtitle}>
      {sent ? (
        <Alert tone="success" className="mt-6">{t(A.forgotSent, { email: sent })}</Alert>
      ) : (
        <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
          <Field label={A.email}>
            {(p) => <Input {...p} type="email" inputMode="email" autoComplete="email" dir="ltr" className="rtl:text-right" value={email} onChange={(e) => setEmail(e.target.value)} />}
          </Field>
          {error ? <Alert tone="error">{error}</Alert> : null}
          <SubmitButton busy={busy} busyText={m.common.loading} className="w-full">{A.forgotCta}</SubmitButton>
        </form>
      )}
    </Card>
  );
}

export function ResetForm({ locale, m }: { locale: Locale; m: AppMessages }) {
  const A = m.auth;
  const { backend, status, refresh } = useAuth();
  const navigate = useNavigate();
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  // The link signs the user in from the URL; give it a moment before calling it expired.
  const [waited, setWaited] = useState(false);
  useEffect(() => {
    const id = setTimeout(() => setWaited(true), 2500);
    return () => clearTimeout(id);
  }, []);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    const r = signUpSchema.shape.password.safeParse(password);
    if (!r.success) {
      setError(errorText(m, r.error.issues[0]?.message ?? "passwordWeak"));
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await backend.setNewPassword(password);
      setDone(true);
      await refresh();
      setTimeout(() => navigate(href(locale, "/login"), { replace: true }), 1200);
    } catch (err) {
      setError(errorText(m, err));
    } finally {
      setBusy(false);
    }
  }

  const ready = status === "signed-in";
  return (
    <Card locale={locale} m={m} title={A.resetTitle} subtitle={A.resetSubtitle}>
      {done ? (
        <Alert tone="success" className="mt-6">{A.resetDone}</Alert>
      ) : !ready && waited ? (
        <Alert tone="error" className="mt-6">
          {A.resetExpired}{" "}
          <Link href={href(locale, "/forgot")} className="font-semibold underline">{A.forgotCta}</Link>
        </Alert>
      ) : (
        <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
          <Field label={A.newPassword}>
            {(p) => <PasswordInput {...p} autoComplete="new-password" value={password} onChange={(e) => setPassword(e.target.value)} showLabel={A.show} hideLabel={A.hide} />}
          </Field>
          {error ? <Alert tone="error">{error}</Alert> : null}
          <SubmitButton busy={busy} busyText={m.common.saving} className="w-full" disabled={!ready}>{A.resetCta}</SubmitButton>
        </form>
      )}
    </Card>
  );
}
