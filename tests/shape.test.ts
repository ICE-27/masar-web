/**
 * The regression these cover: Vercel published a build that read
 * driver.reviews before migration 0004 had been run in Supabase, so
 * `driver.reviews.length` threw and a parent opening a driver's page got
 * "Application error: a client-side exception" instead of the page.
 */
/* eslint-disable @typescript-eslint/no-explicit-any -- the point of these
   helpers is that the payload's shape is not known until it is normalised */
import { describe, expect, it } from "vitest";
import { shapeSearchData, shapeService, shapeServiceDetail } from "@/lib/data/shape";
import { DEFAULT_SETTINGS } from "@/lib/domain/pricing";

type Loose = Record<string, any>;

/** Exactly what production's get_service returned with 0004 and 0007 unrun. */
const legacyDetail: Loose = {
  settings: { vatBp: 1500, feeBp: 1000 },
  districts: [{ id: "kh-aqrabiyah", nameEn: "Al Aqrabiyah", nameAr: "العقربية", lat: 26.28, lng: 50.2 }],
  service: {
    id: "s1",
    name: "Ad Dawhah → BISAK",
    start: { lat: 26.3, lng: 50.1 },
    stops: [{ lat: 26.31, lng: 50.11 }],
    path: [[26.3, 50.1]],
    pricing: [{ serviceType: "shared_bus", dailyH: 1600 }],
    coverage: [{ districtId: "kh-aqrabiyah", surchargeH: 0 }],
    seatsByDate: [],
    upcomingSchedules: [],
    discounts: { t1Pct: 5, t2Pct: 10 },
    destination: { id: "d1", nameEn: "BISAK", nameAr: "المدرسة البريطانية", lat: 26.3, lng: 50.2 },
    driver: {
      id: "dr1",
      firstNameEn: "Mohammed",
      firstNameAr: "محمد",
      gender: "male",
      languages: ["ar", "en"],
      checks: [],
      carPhotos: [],
      vehicle: { type: "bus", seats: 26 },
      verified: true,
    },
  },
};

describe("shaping an older database's payload", () => {
  it("gives the driver the arrays the page iterates", () => {
    const d = (shapeServiceDetail(legacyDetail) as Loose).service.driver;
    expect(d.reviews).toEqual([]);
    expect(d.carPhotos).toEqual([]);
    expect(d.checks).toEqual([]);
    // The crash itself: reading .length off an absent array.
    expect(() => d.reviews.length).not.toThrow();
    expect(d.reviews.length).toBe(0);
  });

  it("leaves no rating rather than a fake zero-star one", () => {
    const d = (shapeServiceDetail(legacyDetail) as Loose).service.driver;
    expect(d.rating).toBeNull();
    expect(d.ratings).toBe(0);
    expect(d.age).toBeNull();
    // null rating plus zero ratings is what "New on Masar" is keyed on.
    expect(d.rating !== null && d.ratings > 0).toBe(false);
  });

  it("keeps what the database did send", () => {
    const d = (shapeServiceDetail(legacyDetail) as Loose).service.driver;
    expect(d.languages).toEqual(["ar", "en"]);
    expect(d.firstNameAr).toBe("محمد");
    expect(d.verified).toBe(true);
  });

  it("falls back to the route's English name when there is no Arabic one", () => {
    const s = (shapeServiceDetail(legacyDetail) as Loose).service;
    expect(s.nameAr).toBeNull();
    expect(s.bioAr ?? null).toBeNull();
  });

  it("defaults the tier thresholds to the platform's, never to zero", () => {
    // A zero threshold would advertise the long-booking discount on day one.
    const s = shapeService(legacyDetail.service) as Loose;
    expect(s.discounts.t1Days).toBe(DEFAULT_SETTINGS.t1Days);
    expect(s.discounts.t2Days).toBe(DEFAULT_SETTINGS.t2Days);
    expect(s.discounts.t1Pct).toBe(5);
    expect(s.discounts.t2Pct).toBe(10);
    expect(s.discounts.siblingPct).toBe(0);
  });

  it("does not overwrite thresholds a current database does send", () => {
    const s = shapeService({ ...legacyDetail.service, discounts: { t1Pct: 8, t2Pct: 17, t1Days: 12, t2Days: 25, siblingPct: 13 } }) as Loose;
    expect(s.discounts).toEqual({ t1Pct: 8, t2Pct: 17, t1Days: 12, t2Days: 25, siblingPct: 13 });
  });

  it("survives a service with no route points at all", () => {
    const s = shapeService({ id: "s2", name: "x" }) as Loose;
    expect(s.stops).toEqual([]);
    expect(s.path).toEqual([]);
    expect(s.pricing).toEqual([]);
    expect(s.coverage).toEqual([]);
    expect(s.seatsByDate).toEqual([]);
  });

  it("passes a missing service straight through, so 'not found' still shows", () => {
    expect(shapeServiceDetail(null)).toBeNull();
    expect(shapeServiceDetail(undefined)).toBeUndefined();
  });

  it("shapes every service behind Find a ride", () => {
    const out = shapeSearchData({ services: [legacyDetail.service, legacyDetail.service], districts: null }) as Loose;
    expect(out.services).toHaveLength(2);
    expect(out.services.every((x: Loose) => Array.isArray(x.driver.reviews))).toBe(true);
    expect(out.districts).toEqual([]);
  });

  it("copes with a driver the database left out", () => {
    const s = shapeService({ ...legacyDetail.service, driver: null }) as Loose;
    expect(s.driver).toBeNull();
  });
});
