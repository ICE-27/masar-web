import { describe, expect, it } from "vitest";
import { resolveDistrictMatch, type District } from "@/lib/domain/geo";

/** A slice of the real table: Taybah and Uhud are about 1.5 km apart. */
const DISTRICTS: District[] = [
  { id: "dm-taybah", city: "Dammam", nameEn: "Taybah", nameAr: "طيبة", lat: 26.3785, lng: 50.0569 },
  { id: "dm-uhud", city: "Dammam", nameEn: "Uhud", nameAr: "أحد", lat: 26.3925, lng: 50.0441 },
  { id: "kh-thuqbah", city: "Khobar", nameEn: "Ath Thuqbah", nameAr: "الثقبة", lat: 26.2419, lng: 50.1958 },
];

/** A house in Taybah. */
const inTaybah = { lat: 26.3788, lng: 50.0575 };

describe("the reported mismatch: search said طيبة, the price said حي أحد", () => {
  it("prices Taybah when the address says Taybah", () => {
    const r = resolveDistrictMatch(DISTRICTS, inTaybah, "طيبة");
    expect(r.district?.nameAr).toBe("طيبة");
    expect(r.how).toBe("name");
  });

  it("matches the name even without the hamza or with the ha spelling", () => {
    expect(resolveDistrictMatch(DISTRICTS, inTaybah, "طيبه").district?.id).toBe("dm-taybah");
    expect(resolveDistrictMatch(DISTRICTS, { lat: 26.2419, lng: 50.1958 }, "الثقبه").district?.id).toBe("kh-thuqbah");
  });

  it("matches the English name with or without the article", () => {
    expect(resolveDistrictMatch(DISTRICTS, inTaybah, "Taybah").district?.id).toBe("dm-taybah");
    expect(resolveDistrictMatch(DISTRICTS, { lat: 26.2419, lng: 50.1958 }, "Thuqbah").district?.id).toBe("kh-thuqbah");
  });

  it("reports the fallback rather than hiding it", () => {
    // A district name Masar does not hold. A neighbour is used, and the caller
    // is told so, which is what the booking screen now shows the parent.
    const r = resolveDistrictMatch(DISTRICTS, inTaybah, "حي لا نعرفه");
    expect(r.district).not.toBeNull();
    expect(r.how).toBe("nearest");
  });

  it("says none when nothing is within reach", () => {
    const r = resolveDistrictMatch(DISTRICTS, { lat: 24.71, lng: 46.67 }, "العليا");
    expect(r.district).toBeNull();
    expect(r.how).toBe("none");
  });

  it("never matches a same-named district in another city far away", () => {
    const two: District[] = [
      { id: "kh-hamra", city: "Khobar", nameEn: "Al Hamra", nameAr: "الحمراء", lat: 26.2794, lng: 50.2 },
      { id: "dm-hamra", city: "Dammam", nameEn: "Al Hamra", nameAr: "الحمراء", lat: 26.43, lng: 50.09 },
    ];
    // Standing in Khobar, "الحمراء" must be the Khobar one.
    const r = resolveDistrictMatch(two, { lat: 26.28, lng: 50.2 }, "الحمراء");
    expect(r.district?.id).toBe("kh-hamra");
  });
});
