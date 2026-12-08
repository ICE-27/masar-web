import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { ResetForm } from "@/components/parent/password-reset";
import { getMessages, isLocale, locales } from "@/lib/i18n";

export function generateStaticParams() {
  return locales.map((locale) => ({ locale }));
}

export async function generateMetadata({ params }: { params: Promise<{ locale: string }> }): Promise<Metadata> {
  const { locale } = await params;
  return { title: locale === "ar" ? "كلمة مرور جديدة" : "New password", robots: { index: false, follow: false } };
}

export default async function Page({ params }: { params: Promise<{ locale: string }> }) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  return <ResetForm locale={locale} m={getMessages(locale).app} />;
}
