/**
 * Finding a place by name, without a paid map service.
 *
 * Three reports from the interviews drive this file:
 *   - "the map doesn't search for places" — OpenStreetMap knows Saudi streets
 *     but almost none of the schools, malls and hospitals people navigate by.
 *   - "put a nearby landmark instead of the school" — parents would rather
 *     name something everyone knows than type an address.
 *   - "the National Address should be required and searchable".
 *
 * So a query is matched against what Masar already holds — its destinations,
 * its districts and a landmark list — before any network call, and a Saudi
 * National Address is recognised and used for what it can honestly give us.
 */
import type { PlaceResult } from "./geo";
import type { Locale } from "./i18n";
import { LANDMARKS, type Landmark } from "./data/landmarks";

/**
 * Arabic written one way, searched another. Strips the harakat and tatweel,
 * folds the alef forms together, ya/alef-maqsura and ta-marbuta/ha, and drops
 * punctuation. "مدرسه الظهران" then matches "مدارس الظهران الأهلية".
 */
export function foldArabic(s: string): string {
  return s
    .toLowerCase()
    .replace(/[ً-ْـٰ]/g, "")
    .replace(/[أإآٱ]/g, "ا")
    .replace(/ى/g, "ي")
    .replace(/ة/g, "ه")
    .replace(/[ﻻﻷﻹﻵ]/g, "لا")
    .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim();
}

/** Every word typed has to appear somewhere in the candidate, in any order. */
export function matchesAllWords(haystack: string, query: string): boolean {
  const words = foldArabic(query).split(" ").filter(Boolean);
  if (!words.length) return false;
  const hay = foldArabic(haystack);
  return words.every((w) => hay.includes(w));
}

/**
 * A Saudi National Address short code: four letters then four digits, as in
 * RQQA6922. Spaces and case are forgiven.
 */
const SHORT_CODE = /^([A-Za-z]{4})\s*(\d{4})$/;

export function parseNationalAddress(input: string): string | null {
  const m = SHORT_CODE.exec(input.trim());
  return m ? `${m[1].toUpperCase()}${m[2]}` : null;
}

export function isNationalAddress(input: string): boolean {
  return parseNationalAddress(input) !== null;
}

/** A 5-digit Saudi postal code, which narrows a search to a city. */
const POSTAL = /^\d{5}$/;

export interface GazetteerEntry {
  id: string;
  nameEn: string;
  nameAr: string;
  city?: string;
  cityAr?: string;
  lat: number;
  lng: number;
  /** Shown as the result's second line, instead of the city. */
  kindLabel?: string;
}

export interface LocalSearchSources {
  /** Masar's own schools, clubs and centres. */
  destinations?: GazetteerEntry[];
  /** Districts, so a parent can type "أحد" and land in the right place. */
  districts?: GazetteerEntry[];
  /** Landmarks; defaults to the built-in list. */
  landmarks?: Landmark[];
}

function entryToResult(e: GazetteerEntry, locale: Locale, tag: string, prefix: string): PlaceResult {
  const ar = locale === "ar";
  const title = (ar ? e.nameAr : e.nameEn) || e.nameEn || e.nameAr;
  const place = ar ? e.cityAr ?? e.city ?? "" : e.city ?? "";
  const subtitle = [tag, place].filter(Boolean).join(ar ? " · " : " · ");
  return { id: `${prefix}${e.id}`, title, subtitle, lat: e.lat, lng: e.lng };
}

const KIND_LABELS: Record<string, { en: string; ar: string }> = {
  mall: { en: "Shopping mall", ar: "مركز تجاري" },
  hospital: { en: "Hospital", ar: "مستشفى" },
  university: { en: "University", ar: "جامعة" },
  school: { en: "School", ar: "مدرسة" },
  park: { en: "Park or waterfront", ar: "منتزه أو واجهة بحرية" },
  mosque: { en: "Mosque", ar: "مسجد" },
  stadium: { en: "Stadium", ar: "استاد" },
  landmark: { en: "Landmark", ar: "معلم" },
  transport: { en: "Transport", ar: "نقل" },
};

/**
 * Places Masar can name without asking anyone. Ordered so the most specific
 * thing a parent is likely to mean comes first: a Masar destination, then a
 * landmark, then a district.
 */
export function searchLocalPlaces(query: string, locale: Locale, sources: LocalSearchSources = {}): PlaceResult[] {
  const q = query.trim();
  if (q.length < 2) return [];
  const ar = locale === "ar";

  // A postal code on its own only tells us the city, which the district list
  // already covers better, so it is not treated as a place.
  if (POSTAL.test(q)) return [];

  const out: PlaceResult[] = [];

  for (const d of sources.destinations ?? []) {
    if (matchesAllWords(`${d.nameAr} ${d.nameEn} ${d.city ?? ""}`, q)) {
      out.push(entryToResult(d, locale, ar ? "وجهة في مسار" : "On Masar", "md-"));
    }
  }

  for (const l of sources.landmarks ?? LANDMARKS) {
    if (matchesAllWords(`${l.nameAr} ${l.nameEn} ${l.city} ${l.cityAr}`, q)) {
      const k = KIND_LABELS[l.kind];
      out.push(
        entryToResult(
          { id: l.id, nameEn: l.nameEn, nameAr: l.nameAr, city: l.city, cityAr: l.cityAr, lat: l.lat, lng: l.lng },
          locale,
          k ? (ar ? k.ar : k.en) : "",
          "ml-",
        ),
      );
    }
  }

  for (const d of sources.districts ?? []) {
    if (matchesAllWords(`${d.nameAr} ${d.nameEn} ${d.city ?? ""}`, q)) {
      out.push(entryToResult(d, locale, ar ? "حي" : "District", "mq-"));
    }
  }

  // One result per name and spot
  const seen = new Set<string>();
  return out
    .filter((r) => {
      const key = `${foldArabic(r.title)}|${r.lat.toFixed(3)},${r.lng.toFixed(3)}`;
      if (seen.has(key)) return false;
      seen.add(key);
      return true;
    })
    .slice(0, 8);
}

/** Ready to hand to PlaceSearch's `extra`. */
export function localPlaceSource(locale: Locale, sources: LocalSearchSources) {
  return (query: string) => searchLocalPlaces(query, locale, sources);
}
