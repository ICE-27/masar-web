import type { AppMessages } from "./messages/app.en";
import type { DataError } from "./data/types";

/** "Step {n} of {total}" + {n: 2, total: 4} -> "Step 2 of 4" */
const PLURAL_AR = new Intl.PluralRules("ar");
const toAscii = (v: string) => v.replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d))).replace(/[٬,]/g, "");

/**
 * Fill {name} placeholders. A placeholder can also choose a form by count:
 * {n:one|two|few|many|other}, where # is the formatted number. Arabic needs
 * all five (١ مقعد، ٢ مقعدان، ٣–١٠ مقاعد، ١١–٩٩ مقعدًا، ١٠٠ مقعد).
 */
export function t(template: string, vars: Record<string, string | number> = {}): string {
  return template.replace(/\{(\w+)(?::([^{}]+))?\}/g, (whole, k: string, forms?: string) => {
    if (!(k in vars)) return whole;
    const shown = String(vars[k]);
    if (!forms) return shown;
    const n = Number(toAscii(shown));
    const list = forms.split("|");
    const idx = Number.isFinite(n) ? { one: 0, two: 1, few: 2, many: 3, other: 4, zero: 4 }[PLURAL_AR.select(n)] : 4;
    return (list[Math.min(idx, list.length - 1)] ?? list[list.length - 1]).replace("#", shown);
  });
}

/** "{n} days"-style counts with the right Arabic form; English adds an s. */
export function count(n: number, locale: "ar" | "en", ar: string, en: [string, string]): string {
  return locale === "ar" ? t(`{n:${ar}}`, { n: num(n, locale) }) : `${num(n, locale)} ${n === 1 ? en[0] : en[1]}`;
}

/** Message for a validation key or a DataError, never a raw provider message. */
export function errorText(
  m: AppMessages,
  error: string | DataError | unknown,
): string {
  const errors = m.errors as Record<string, string>;
  if (typeof error === "string") return errors[error] ?? errors.unknown;
  if (error && typeof error === "object" && "code" in error) {
    const e = error as DataError;
    const text = errors[e.code] ?? errors.unknown;
    return t(text, { s: e.detail ?? "30" });
  }
  return errors.unknown;
}

/** Arabic-Indic digits in Arabic, Latin in English. */
export function num(n: number, locale: "ar" | "en"): string {
  return new Intl.NumberFormat(locale === "ar" ? "ar-SA-u-nu-arab" : "en-US", { useGrouping: false }).format(n);
}

/**
 * A field that may be written in either language. Prefers the page's own
 * language and falls back to whatever is there, so a route named only in
 * English still shows on the Arabic page rather than showing nothing.
 *
 * A reviewer found route names, driver bios, the car colour and the year all
 * reading in English on the Arabic page, which "breaks the feeling that this
 * is a Saudi product".
 */
export function localized(locale: "ar" | "en", ar: string | null | undefined, en: string | null | undefined): string {
  const a = (ar ?? "").trim();
  const e = (en ?? "").trim();
  return locale === "ar" ? a || e : e || a;
}

/**
 * A model year, in the page's digits and without a thousands separator.
 * num(2022) in Arabic gives ٢٬٠٢٢, which reads as a quantity rather than a
 * year — a reviewer picked this out alongside the untranslated car colour.
 */
export function yearText(year: number | null | undefined, locale: "ar" | "en"): string {
  if (year === null || year === undefined) return "";
  return num(year, locale).replace(/[٬, \s]/g, "");
}
