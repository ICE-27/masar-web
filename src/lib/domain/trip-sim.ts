/**
 * Builds the points a simulated trip drives through: along the service's
 * route, with a detour to each family's door, and stopping exactly on each
 * door and the destination so the arrival rules fire as on a real trip.
 */
import { distanceM, type Path } from "./geo";

export interface Waypoint {
  lat: number;
  lng: number;
  /** "stop" for a family's door, "dest" for the school, "start" for the first point */
  kind: "start" | "stop" | "dest";
  ref?: string;
}

export interface SimPoint {
  lat: number;
  lng: number;
  /** Set on the exact point of a waypoint */
  at?: Waypoint;
}

function nearestIndex(path: Path, p: { lat: number; lng: number }): number {
  let best = 0;
  let bestD = Infinity;
  for (let i = 0; i < path.length; i++) {
    const d = distanceM(p, { lat: path[i][0], lng: path[i][1] });
    if (d < bestD) {
      bestD = d;
      best = i;
    }
  }
  return best;
}

export function buildSimRoute(path: Path, waypoints: Waypoint[], targetSteps = 70): SimPoint[] {
  if (!waypoints.length) return [];
  // 1. Coarse route: waypoint, the path between it and the next, next waypoint…
  const coarse: SimPoint[] = [];
  for (let w = 0; w < waypoints.length; w++) {
    const a = waypoints[w];
    coarse.push({ lat: a.lat, lng: a.lng, at: a });
    const b = waypoints[w + 1];
    if (!b || path.length < 2) continue;
    const i = nearestIndex(path, a);
    const j = nearestIndex(path, b);
    const step = j >= i ? 1 : -1;
    for (let k = i; k !== j + step; k += step) {
      // Skip path points that sit on top of the waypoints themselves
      const p = { lat: path[k][0], lng: path[k][1] };
      if (distanceM(p, a) < 30 || distanceM(p, b) < 30) continue;
      coarse.push(p);
    }
  }
  // 2. Even steps so the vehicle moves smoothly
  let total = 0;
  for (let i = 0; i < coarse.length - 1; i++) total += distanceM(coarse[i], coarse[i + 1]);
  const stepM = Math.min(400, Math.max(60, total / Math.max(10, targetSteps)));
  const out: SimPoint[] = [];
  for (let i = 0; i < coarse.length; i++) {
    const a = coarse[i];
    out.push(a);
    const b = coarse[i + 1];
    if (!b) break;
    const d = distanceM(a, b);
    const n = Math.floor(d / stepM);
    for (let k = 1; k <= n; k++) {
      const f = k / (n + 1);
      out.push({ lat: a.lat + (b.lat - a.lat) * f, lng: a.lng + (b.lng - a.lng) * f });
    }
  }
  return out;
}

/** Straight-line minutes to a point at town speed (30 km/h), at least 1. */
export function etaMinutes(from: { lat: number; lng: number }, to: { lat: number; lng: number }): number {
  return Math.max(1, Math.round((distanceM(from, to) * 1.3) / 500));
}
