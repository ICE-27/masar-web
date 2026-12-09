import type { DocKind, DriverApplication } from "@/lib/data";
import type { AppMessages } from "@/lib/messages/app.en";

export function docLabel(m: AppMessages, kind: DocKind): string {
  const D = m.ops.dw;
  const map: Record<DocKind, string> = {
    profile_photo: D.account.photo,
    id_front: D.identity.idImage,
    id_back: D.identity.idBack,
    selfie: D.identity.selfie,
    police: D.identity.police,
    licence: D.licence.image,
    istimara: D.vehicle.istimara,
    insurance: D.vehicle.insurance,
    fahas: D.vehicle.fahas,
    tga_card: D.vehicle.tga,
    first_aid: D.vehicle.firstAid,
    car_front: D.vehicle.front,
    car_back: D.vehicle.back,
    car_side: D.vehicle.side,
    car_interior: D.vehicle.interior,
  };
  return map[kind];
}

/**
 * Why Masar asks for each document. Drivers asked outright why a police
 * clearance from the last 12 months, a first-aid certificate and passenger
 * insurance were needed, so the reason now sits under each upload.
 */
export function docWhy(m: AppMessages, kind: DocKind): string {
  return m.ops.dw.why[kind];
}

/** Documents only a bus driver is asked for — the car list is two shorter. */
export const BUS_ONLY_DOCS: DocKind[] = ["tga_card", "first_aid"];

export function isBusOnlyDoc(kind: DocKind): boolean {
  return BUS_ONLY_DOCS.includes(kind);
}

export type WizardSection = "account" | "identity" | "vehicle" | "pricing" | "payout" | "review";
/** The 7 steps of the driver application (the licence is asked with the vehicle, since the vehicle decides its type). */
/**
 * "Hours" used to sit between payout and review. A driver declares when they
 * drive by publishing a route, so asking for a weekly window first asked for
 * the same thing twice — and then refused the route when the two disagreed.
 * See migration 0009.
 */
export const SECTIONS: WizardSection[] = ["account", "identity", "vehicle", "pricing", "payout", "review"];

export const SECTION_DOCS: Partial<Record<WizardSection, DocKind[]>> = {
  account: ["profile_photo"],
  identity: ["id_front", "police"],
  vehicle: ["licence", "istimara", "insurance", "fahas", "tga_card", "first_aid", "car_front", "car_back", "car_side", "car_interior"],
};

/** What is still missing, section by section (mirrors public.driver_submit). */
export function missingSections(app: DriverApplication): { section: WizardSection; docs: DocKind[] }[] {
  const d = app.driver;
  const v = app.vehicle;
  const have = new Set(app.documents.map((x) => x.kind));
  const required = new Set(app.requiredDocs.length ? app.requiredDocs : []);
  const out: { section: WizardSection; docs: DocKind[] }[] = [];
  const docsFor = (s: WizardSection) => (SECTION_DOCS[s] ?? []).filter((k) => (required.size ? required.has(k) : true) && !have.has(k));
  const push = (section: WizardSection, fieldsMissing: boolean) => {
    const docs = docsFor(section);
    if (fieldsMissing || docs.length) out.push({ section, docs });
  };
  push("account", !d.phoneVerified || !(d.nameAr || d.nameEn) || !d.gender || !d.dateOfBirth || !d.city);
  push("identity", !d.idNumber || !d.idExpiry || !d.policeIssued);
  push("vehicle", !d.licenceNumber || !d.licenceType || !d.licenceExpiry || !v || !v.seats || !v.plateDigits || !v.plateLetters || !v.make);
  if (!app.pricing.some((p) => p.enabled)) out.push({ section: "pricing", docs: [] });
  if (!d.iban || !d.accountHolder) out.push({ section: "payout", docs: [] });
  return out;
}

export const NATIONALITIES = [
  "Saudi", "Egyptian", "Sudanese", "Yemeni", "Jordanian", "Syrian", "Pakistani", "Indian", "Bangladeshi", "Filipino", "Other",
];
export const NATIONALITIES_AR: Record<string, string> = {
  Saudi: "سعودي", Egyptian: "مصري", Sudanese: "سوداني", Yemeni: "يمني", Jordanian: "أردني", Syrian: "سوري",
  Pakistani: "باكستاني", Indian: "هندي", Bangladeshi: "بنغلاديشي", Filipino: "فلبيني", Other: "أخرى",
};
export const CITIES = ["Dammam", "Khobar", "Dhahran", "Qatif", "Jubail", "Al Ahsa"];
export const CITIES_AR: Record<string, string> = {
  Dammam: "الدمام", Khobar: "الخبر", Dhahran: "الظهران", Qatif: "القطيف", Jubail: "الجبيل", "Al Ahsa": "الأحساء",
};
export const COLORS = [
  "White", "Pearl", "Silver", "Grey", "Black", "Blue", "Navy", "Sky blue", "Red", "Maroon", "Orange", "Yellow",
  "Gold", "Champagne", "Beige", "Bronze", "Brown", "Green", "Olive", "Purple", "Other",
];
export const COLORS_AR: Record<string, string> = {
  White: "أبيض", Pearl: "لؤلؤي", Silver: "فضي", Grey: "رمادي", Black: "أسود", Blue: "أزرق", Navy: "كحلي",
  "Sky blue": "سماوي", Red: "أحمر", Maroon: "عنابي", Orange: "برتقالي", Yellow: "أصفر", Gold: "ذهبي",
  Champagne: "شمباني", Beige: "بيج", Bronze: "برونزي", Brown: "بني", Green: "أخضر", Olive: "زيتي",
  Purple: "بنفسجي", Other: "أخرى",
};

const VALUE_AR = { color: COLORS_AR, city: CITIES_AR, nationality: NATIONALITIES_AR } as const;
/** Stored values are English keys; show them in the page language. Free text ("Other") passes through. */
export function valueLabel(kind: keyof typeof VALUE_AR, value: string | null | undefined, locale: string): string {
  if (!value) return "";
  return locale === "ar" ? VALUE_AR[kind][value] ?? value : value;
}
