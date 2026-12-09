import { describe, expect, it } from "vitest";
import { calcPrice, DEFAULT_SETTINGS, discountPctFor, quoteFor } from "@/lib/domain/pricing";

const S = DEFAULT_SETTINGS;

describe("driver-set discount days", () => {
  it("uses the service's own threshold, not the platform's 10", () => {
    // 7 booked days with the platform's 10-day threshold earns nothing...
    expect(discountPctFor(7, 8, 12, S)).toBe(0);
    // ...but the driver set theirs at 5 days.
    expect(discountPctFor(7, 8, 12, S, { t1Days: 5, t2Days: 15 })).toBe(8);
  });

  it("reaches the second tier at the driver's own threshold", () => {
    expect(discountPctFor(16, 8, 12, S, { t1Days: 5, t2Days: 15 })).toBe(12);
  });

  it("falls back to the platform figures when a service has none", () => {
    expect(discountPctFor(12, 5, 10, S, { t1Days: null, t2Days: null })).toBe(5);
    expect(discountPctFor(21, 5, 10, S, { t1Days: null, t2Days: null })).toBe(10);
  });

  it("gives nothing at exactly the threshold — it is 'more than'", () => {
    expect(discountPctFor(5, 8, 0, S, { t1Days: 5, t2Days: 15 })).toBe(0);
    expect(discountPctFor(6, 8, 0, S, { t1Days: 5, t2Days: 15 })).toBe(8);
  });
});

describe("sibling discount", () => {
  // 50.00 SAR/day = 5000 halalas
  const base = { rateH: 5000, days: 1, t1Pct: 0, t2Pct: 0 };

  it("takes the percent off every child after the first", () => {
    const p = calcPrice({ ...base, units: 3, siblingPct: 10 }, S);
    expect(p.lineH).toBe(15000);
    // 2 extra children x 5000 x 10%
    expect(p.siblingH).toBe(1000);
    expect(p.driverH).toBe(14000);
  });

  it("gives nothing to an only child", () => {
    expect(calcPrice({ ...base, units: 1, siblingPct: 10 }, S).siblingH).toBe(0);
  });

  it("gives nothing when the driver does not offer it", () => {
    expect(calcPrice({ ...base, units: 3, siblingPct: 0 }, S).siblingH).toBe(0);
    expect(calcPrice({ ...base, units: 3 }, S).siblingH).toBe(0);
  });

  it("never applies to a whole vehicle, which is already one price", () => {
    const row = { serviceType: "exclusive_car" as const, dailyH: 20000, oneWayH: null };
    const q = quoteFor(row, { legs: "both", surchargeH: 0, children: 3, days: 1, attendant: false, t1Pct: 0, t2Pct: 0, siblingPct: 20 }, S);
    expect(q.units).toBe(1);
    expect(q.siblingH).toBe(0);
  });

  it("stacks with the long-booking discount, both off the same line", () => {
    const p = calcPrice({ rateH: 5000, units: 2, days: 12, t1Pct: 5, t2Pct: 10, t1Days: 10, t2Days: 20, siblingPct: 10 }, S);
    const line = 12 * 5000 * 2; // 120000
    expect(p.lineH).toBe(line);
    expect(p.siblingH).toBe(Math.round(12 * 5000 * 1 * 0.1)); // 6000
    expect(p.discountPct).toBe(5);
    expect(p.discountH).toBe(Math.round(line * 0.05)); // 6000
    expect(p.driverH).toBe(line - 6000 - 6000);
  });
});

describe("VAT and fee still sit on the discounted driver price", () => {
  it("charges VAT and the fee after both discounts", () => {
    const p = calcPrice({ rateH: 5000, units: 2, days: 1, t1Pct: 0, t2Pct: 0, siblingPct: 50 }, S);
    expect(p.driverH).toBe(10000 - 2500);
    expect(p.vatH).toBe(Math.round(p.driverH * 0.15));
    expect(p.feeH).toBe(Math.round(p.driverH * 0.1));
    expect(p.totalH).toBe(p.driverH + p.vatH + p.feeH);
  });

  it("never lets a discount push the total below zero", () => {
    const p = calcPrice({ rateH: 5000, units: 2, days: 30, t1Pct: 20, t2Pct: 20, t1Days: 1, t2Days: 2, siblingPct: 50 }, S);
    expect(p.driverH).toBeGreaterThan(0);
    expect(p.totalH).toBeGreaterThan(0);
  });
});
