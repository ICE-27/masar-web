import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { LegalPage } from "@/components/page-header";
import { TermsSections } from "@/components/legal-audience";
import { getMessages, isLocale, locales } from "@/lib/i18n";

export function generateStaticParams() {
  return locales.map((locale) => ({ locale }));
}

export async function generateMetadata({
  params,
}: {
  params: Promise<{ locale: string }>;
}): Promise<Metadata> {
  const { locale } = await params;
  if (!isLocale(locale)) return {};
  const m = getMessages(locale);
  return { title: m.legal.terms.title, description: m.legal.terms.intro };
}

export default async function TermsPage({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const m = getMessages(locale);
  const page = m.legal.terms;

  return (
    <LegalPage
      title={page.title}
      intro={page.intro}
      banner={m.legal.demoBanner}
      updatedLabel={m.legal.updated}
      locale={locale}
    >
      <TermsSections
        sections={page.sections}
        locale={locale}
        labels={{
          title: m.legal.audienceTitle,
          all: m.legal.audienceAll,
          parent: m.legal.audienceParent,
          driver: m.legal.audienceDriver,
          note: m.legal.audienceNote,
          bindsBoth: m.legal.bindsBoth,
          bindsParent: m.legal.bindsParent,
          bindsDriver: m.legal.bindsDriver,
        }}
      />
    </LegalPage>
  );
}
