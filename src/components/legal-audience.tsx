"use client";

import { useState } from "react";
import { LegalSection } from "@/components/page-header";
import { cn } from "@/components/ui";
import type { Locale } from "@/lib/i18n";

type Audience = "both" | "parent" | "driver";

export type TermsSection = {
  title: string;
  body: string;
  audience?: Audience;
};

/**
 * The terms as one list read as a single block, and a reviewer could not tell
 * which rules bound her as a parent and which bound the driver. The sections
 * are the same; this lets a reader keep only their own side, and every section
 * says who it binds.
 */
export function TermsSections({
  sections,
  labels,
}: {
  sections: readonly TermsSection[];
  labels: {
    title: string;
    all: string;
    parent: string;
    driver: string;
    note: string;
    bindsBoth: string;
    bindsParent: string;
    bindsDriver: string;
  };
  locale?: Locale;
}) {
  const [who, setWho] = useState<"all" | "parent" | "driver">("all");

  const tabs = [
    { key: "all", label: labels.all },
    { key: "parent", label: labels.parent },
    { key: "driver", label: labels.driver },
  ] as const;

  const shown = sections.filter((s) => {
    const a = s.audience ?? "both";
    if (who === "all") return true;
    return a === "both" || a === who;
  });

  const binds = (a: Audience) =>
    a === "parent" ? labels.bindsParent : a === "driver" ? labels.bindsDriver : labels.bindsBoth;

  return (
    <>
      <div className="not-prose mb-8 rounded-2xl border border-[var(--line)] bg-[var(--page-subtle)] p-4 sm:p-5">
        <p className="text-sm font-semibold">{labels.title}</p>
        <div role="tablist" aria-label={labels.title} className="mt-3 flex flex-wrap gap-2">
          {tabs.map((tab) => (
            <button
              key={tab.key}
              type="button"
              role="tab"
              aria-selected={who === tab.key}
              onClick={() => setWho(tab.key)}
              className={cn(
                "min-h-11 rounded-full border px-4 text-sm font-semibold transition",
                who === tab.key
                  ? "border-brand-500 bg-brand-500 text-white"
                  : "border-[var(--line)] bg-[var(--card)] hover:border-brand-400",
              )}
            >
              {tab.label}
            </button>
          ))}
        </div>
        <p className="mt-3 text-sm leading-relaxed text-muted">{labels.note}</p>
      </div>

      {shown.map((section, i) => (
        <div key={section.title}>
          <p className="not-prose mb-1 text-xs font-semibold uppercase tracking-[0.1em] text-brand-600 dark:text-brand-300">
            {binds(section.audience ?? "both")}
          </p>
          <LegalSection index={i + 1} title={section.title} body={section.body} />
        </div>
      ))}
    </>
  );
}
