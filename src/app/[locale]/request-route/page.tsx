import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { PageHeader } from "@/components/page-header";
import { RouteRequestForm } from "@/components/parent/route-request-form";
import { Card } from "@/components/ui";
import { getMessages, isLocale, locales } from "@/lib/i18n";

export function generateStaticParams() {
  return locales.map((locale) => ({ locale }));
}

export async function generateMetadata({ params }: { params: Promise<{ locale: string }> }): Promise<Metadata> {
  const { locale } = await params;
  if (!isLocale(locale)) return {};
  const m = getMessages(locale);
  return { title: m.app.ops.routeReq.title, description: m.app.ops.routeReq.subtitle };
}

export default async function Page({ params }: { params: Promise<{ locale: string }> }) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const m = getMessages(locale);
  const R = m.app.ops.routeReq;

  return (
    <>
      <PageHeader eyebrow={m.nav.findRide} title={R.title} subtitle={R.subtitle} />
      <div className="container-page py-14 sm:py-20">
        <Card className="mx-auto max-w-2xl p-6 sm:p-8">
          <RouteRequestForm m={m.app} locale={locale} />
        </Card>
      </div>
    </>
  );
}
