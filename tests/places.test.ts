import { describe, expect, it } from "vitest";
import { foldArabic, isNationalAddress, matchesAllWords, parseNationalAddress, searchLocalPlaces } from "@/lib/places";

const DESTS = [
  { id: "d1", nameEn: "Dhahran Ahliyya Schools", nameAr: "مدارس الظهران الأهلية", city: "Dhahran", cityAr: "الظهران", lat: 26.3, lng: 50.14 },
];
const DISTRICTS = [
  { id: "q1", nameEn: "Uhud", nameAr: "أحد", city: "Dammam", cityAr: "الدمام", lat: 26.42, lng: 50.09 },
  { id: "q2", nameEn: "Taybah", nameAr: "طيبة", city: "Dammam", cityAr: "الدمام", lat: 26.43, lng: 50.1 },
];

describe("foldArabic", () => {
  it("folds the alef forms together", () => {
    expect(foldArabic("الأهلية")).toBe(foldArabic("الاهلية"));
  });
  it("folds ta-marbuta to ha and ya to alef-maqsura", () => {
    expect(foldArabic("مدرسة")).toBe(foldArabic("مدرسه"));
    expect(foldArabic("ليلى")).toBe(foldArabic("ليلي"));
  });
  it("strips harakat and tatweel", () => {
    expect(foldArabic("مَدْرَســة")).toBe(foldArabic("مدرسة"));
  });
  it("turns Arabic-Indic digits into ASCII", () => {
    expect(foldArabic("١٢٣")).toBe("123");
  });
});

describe("matchesAllWords", () => {
  it("matches words in any order", () => {
    expect(matchesAllWords("مدارس الظهران الأهلية", "الاهلية الظهران")).toBe(true);
  });
  it("matches a misspelled hamza", () => {
    expect(matchesAllWords("مدارس الظهران الأهلية", "الاهليه")).toBe(true);
  });
  it("rejects a word that is not there", () => {
    expect(matchesAllWords("مدارس الظهران الأهلية", "الخبر")).toBe(false);
  });
});

describe("parseNationalAddress", () => {
  it("accepts a short code and normalises it", () => {
    expect(parseNationalAddress("rqqa6922")).toBe("RQQA6922");
    expect(parseNationalAddress("RQQA 6922")).toBe("RQQA6922");
  });
  it("rejects anything that is not four letters then four digits", () => {
    expect(parseNationalAddress("RQQ6922")).toBeNull();
    expect(parseNationalAddress("RQQA692")).toBeNull();
    expect(parseNationalAddress("12345678")).toBeNull();
    expect(isNationalAddress("Al Khobar")).toBe(false);
  });
});

describe("searchLocalPlaces", () => {
  const src = { destinations: DESTS, districts: DISTRICTS };

  it("finds a Masar school typed in Arabic without the hamza", () => {
    const r = searchLocalPlaces("الظهران الاهليه", "ar", src);
    expect(r[0].title).toBe("مدارس الظهران الأهلية");
  });

  it("finds a district by its Arabic name — the one search used to miss", () => {
    const r = searchLocalPlaces("طيبة", "ar", src);
    expect(r.some((x) => x.title === "طيبة")).toBe(true);
  });

  it("finds a landmark, which is what parents asked to search by", () => {
    expect(searchLocalPlaces("كورنيش الخبر", "ar", src).length).toBeGreaterThan(0);
    expect(searchLocalPlaces("Mall of Dhahran", "en", src).length).toBeGreaterThan(0);
    expect(searchLocalPlaces("جامعة الملك فهد", "ar", src).length).toBeGreaterThan(0);
  });

  it("finds a landmark in either language whatever the page language", () => {
    expect(searchLocalPlaces("kfupm", "ar", src).length + searchLocalPlaces("ithra", "ar", src).length).toBeGreaterThan(0);
  });

  it("puts a Masar destination above a landmark", () => {
    const r = searchLocalPlaces("الظهران", "ar", src);
    expect(r[0].subtitle).toContain("مسار");
  });

  it("works on two characters, because district names are short", () => {
    expect(searchLocalPlaces("أح", "ar", src).some((x) => x.title === "أحد")).toBe(true);
    expect(searchLocalPlaces("ا", "ar", src)).toEqual([]);
  });

  it("returns nothing for a bare postal code rather than a wrong pin", () => {
    expect(searchLocalPlaces("31952", "ar", src)).toEqual([]);
  });

  it("gives every result a usable point", () => {
    for (const r of searchLocalPlaces("مستشفى", "ar", src)) {
      expect(Number.isFinite(r.lat)).toBe(true);
      expect(Number.isFinite(r.lng)).toBe(true);
      expect(r.title.length).toBeGreaterThan(0);
    }
  });
});
