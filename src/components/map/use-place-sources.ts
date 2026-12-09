"use client";

import { useEffect, useState } from "react";
import { useAuth } from "@/components/auth-provider";
import { CITIES_AR } from "@/components/driver/labels";
import type { LocalSearchSources } from "@/lib/places";

/**
 * Masar's own destinations and districts, for the map search to match before
 * it asks OpenStreetMap. Loaded once and shared: both lists are small, public
 * and change rarely.
 *
 * A failed load is not worth reporting — the search still has its landmarks
 * and OpenStreetMap — so this returns empty lists and says nothing.
 */
export function usePlaceSources(): LocalSearchSources {
  const { backend } = useAuth();
  const [sources, setSources] = useState<LocalSearchSources>({});
  useEffect(() => {
    let alive = true;
    void (async () => {
      const [districts, destinations] = await Promise.all([
        backend.listDistricts().catch(() => []),
        backend.listDestinationsGeo().catch(() => []),
      ]);
      if (!alive) return;
      setSources({
        districts: districts.map((d) => ({
          id: d.id,
          nameEn: d.nameEn,
          nameAr: d.nameAr,
          city: d.city,
          cityAr: CITIES_AR[d.city] ?? d.city,
          lat: d.lat,
          lng: d.lng,
        })),
        destinations: destinations
          .filter((d) => d.lat !== null && d.lng !== null)
          .map((d) => ({
            id: d.id,
            nameEn: d.nameEn,
            nameAr: d.nameAr,
            city: d.city,
            cityAr: CITIES_AR[d.city] ?? d.city,
            lat: d.lat as number,
            lng: d.lng as number,
          })),
      });
    })();
    return () => {
      alive = false;
    };
  }, [backend]);
  return sources;
}
