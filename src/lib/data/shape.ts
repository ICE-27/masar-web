/**
 * Masar | مسار — filling in what an older database leaves out.
 *
 * Vercel publishes the client the moment a commit lands. The SQL migrations
 * are run by hand in the Supabase editor afterwards, so for as long as that
 * takes the client asks for fields the database does not return yet. That
 * gap is not hypothetical: a parent opening a driver's page got "Application
 * error: a client-side exception" because `get_service` had no `reviews` on
 * the driver and `driver.reviews.length` threw before anything rendered.
 *
 * One missing column should cost a section, not the page. Every field a
 * later migration adds is given its empty value here, at the single point
 * where service data enters the app, instead of being guarded at each of the
 * forty-odd places that read it.
 *
 * Fields defaulted here, and the migration that supplies them for real:
 *   0004  driver.rating, driver.ratings, driver.reviews, driver.age
 *   0006  discounts.t1Days, discounts.t2Days, discounts.siblingPct
 *   0007  service.nameAr, driver.bioAr
 */
import { DEFAULT_SETTINGS } from "../domain/pricing";

/* eslint-disable @typescript-eslint/no-explicit-any -- payloads are shaped, not parsed */

/** An array, whatever the database sent. */
function arr(v: unknown): any[] {
  return Array.isArray(v) ? v : [];
}

function shapeDriver(d: any): any {
  if (!d || typeof d !== "object") return d;
  return {
    ...d,
    languages: arr(d.languages),
    checks: arr(d.checks),
    carPhotos: arr(d.carPhotos),
    reviews: arr(d.reviews),
    rating: d.rating ?? null,
    ratings: d.ratings ?? 0,
    age: d.age ?? null,
    bio: d.bio ?? null,
    bioAr: d.bioAr ?? null,
    completedTrips: d.completedTrips ?? 0,
    yearsExperience: d.yearsExperience ?? null,
  };
}

/**
 * The tier thresholds fall back to the platform defaults rather than to zero:
 * a zero threshold would advertise a discount on the first day booked.
 */
function shapeDiscounts(x: any): any {
  const d = x && typeof x === "object" ? x : {};
  return {
    t1Pct: d.t1Pct ?? 0,
    t2Pct: d.t2Pct ?? 0,
    t1Days: d.t1Days ?? DEFAULT_SETTINGS.t1Days,
    t2Days: d.t2Days ?? DEFAULT_SETTINGS.t2Days,
    siblingPct: d.siblingPct ?? 0,
  };
}

export function shapeService(s: any): any {
  if (!s || typeof s !== "object") return s;
  return {
    ...s,
    nameAr: s.nameAr ?? null,
    stops: arr(s.stops),
    path: arr(s.path),
    pricing: arr(s.pricing),
    coverage: arr(s.coverage),
    seatsByDate: arr(s.seatsByDate),
    upcomingSchedules: arr(s.upcomingSchedules),
    discounts: shapeDiscounts(s.discounts),
    driver: s.driver ? shapeDriver(s.driver) : s.driver,
  };
}

/** The payload behind "Find a ride". */
export function shapeSearchData<T>(data: T): T {
  const d = data as any;
  if (!d || typeof d !== "object") return data;
  return { ...d, services: arr(d.services).map(shapeService), districts: arr(d.districts) };
}

/** The payload behind one driver's service page. Null means no such service. */
export function shapeServiceDetail<T>(data: T): T {
  const d = data as any;
  if (!d || typeof d !== "object") return data;
  return { ...d, service: shapeService(d.service), districts: arr(d.districts) };
}
