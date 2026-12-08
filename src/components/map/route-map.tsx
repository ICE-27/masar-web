"use client";

/**
 * Leaflet map for routes: paths, start/stop/destination/home markers and
 * district circles. Loaded only in the browser (see route-map-lazy.tsx).
 */
import "leaflet/dist/leaflet.css";
import L from "leaflet";
import { useEffect, useMemo, useRef, useState } from "react";
import { Circle, MapContainer, Marker, Polyline, Tooltip, useMap, useMapEvents } from "react-leaflet";
import { BaseLayerTiles, LayerToggle, type BaseLayer } from "./base-layers";
import { DEFAULT_CENTER, type LatLng } from "@/lib/geo";

export interface MapRoute {
  id: string;
  path: [number, number][];
  color?: string;
  weight?: number;
  dashed?: boolean;
  onClick?: () => void;
  label?: string;
}

export interface MapMarker {
  id: string;
  lat: number;
  lng: number;
  kind: "start" | "stop" | "dest" | "home" | "pin" | "car" | "bus";
  label?: string;
  n?: number;
  draggable?: boolean;
  onDrag?: (p: LatLng) => void;
}

export interface MapCircle {
  id: string;
  lat: number;
  lng: number;
  radius: number;
  active?: boolean;
  label?: string;
  onClick?: () => void;
}

function vehicleIcon(kind: "car" | "bus") {
  const glyph =
    kind === "bus"
      ? `<path d="M7 5h10a3 3 0 0 1 3 3v8a2 2 0 0 1-2 2v1.5a1 1 0 0 1-2 0V18H8v1.5a1 1 0 0 1-2 0V18a2 2 0 0 1-2-2V8a3 3 0 0 1 3-3Zm-1 4v4h12V9H6Zm1.5 6.2a1.2 1.2 0 1 0 0 .1Zm9 0a1.2 1.2 0 1 0 0 .1Z" fill="#fff"/>`
      : `<path d="M7.2 6h9.6a2 2 0 0 1 1.9 1.4L20 11v6a1 1 0 0 1-1 1h-1a1 1 0 0 1-1-1v-1H7v1a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-6l1.3-3.6A2 2 0 0 1 7.2 6Zm.1 2-1 3h11.4l-1-3H7.3ZM7 13.2a1.2 1.2 0 1 0 0 .1Zm10 0a1.2 1.2 0 1 0 0 .1Z" fill="#fff"/>`;
  return L.divIcon({
    className: "masar-pin masar-vehicle",
    html: `<span style="position:relative;display:block;width:44px;height:44px"><span class="masar-pulse"></span><svg viewBox="0 0 24 24" width="44" height="44" aria-hidden="true" style="position:relative"><circle cx="12" cy="12" r="11" fill="#00704d" stroke="#fff" stroke-width="1.6"/>${glyph}</svg></span>`,
    iconSize: [44, 44],
    iconAnchor: [22, 22],
  });
}

function icon(kind: MapMarker["kind"], n?: number) {
  if (kind === "car" || kind === "bus") return vehicleIcon(kind);
  const html =
    kind === "dest"
      ? `<svg viewBox="0 0 64 80" width="38" height="48" aria-hidden="true"><path d="M32 3C20.4 3 11 12.4 11 24c0 14.9 18.1 34.3 18.9 35.1a2.9 2.9 0 0 0 4.2 0C34.9 58.3 53 38.9 53 24 53 12.4 43.6 3 32 3Z" fill="#00704d" stroke="#fff" stroke-width="2.5"/><circle cx="32" cy="24" r="9" fill="#f0b94f"/></svg>`
      : kind === "home"
        ? `<svg viewBox="0 0 64 80" width="40" height="50" aria-hidden="true"><path d="M32 3C20.4 3 11 12.4 11 24c0 14.9 18.1 34.3 18.9 35.1a2.9 2.9 0 0 0 4.2 0C34.9 58.3 53 38.9 53 24 53 12.4 43.6 3 32 3Z" fill="#f0b94f" stroke="#fff" stroke-width="2.5"/><path d="M22 27l10-9 10 9v9H22z" fill="#00301f"/></svg>`
        : kind === "pin"
          ? `<svg viewBox="0 0 64 80" width="40" height="50" aria-hidden="true"><path d="M32 3C20.4 3 11 12.4 11 24c0 14.9 18.1 34.3 18.9 35.1a2.9 2.9 0 0 0 4.2 0C34.9 58.3 53 38.9 53 24 53 12.4 43.6 3 32 3Z" fill="#009767" stroke="#fff" stroke-width="2.5"/><circle cx="32" cy="24" r="8" fill="#fff"/></svg>`
          : `<span style="display:flex;align-items:center;justify-content:center;width:26px;height:26px;border-radius:999px;background:${kind === "start" ? "#009767" : "#fff"};color:${kind === "start" ? "#fff" : "#00704d"};border:3px solid #009767;font:700 12px/1 system-ui;box-shadow:0 2px 6px rgb(0 0 0/.25)">${kind === "start" ? "●" : (n ?? "")}</span>`;
  const big = kind === "dest" || kind === "home" || kind === "pin";
  return L.divIcon({
    className: "masar-pin",
    html,
    iconSize: big ? [40, 50] : [26, 26],
    iconAnchor: big ? [20, 48] : [13, 13],
  });
}

function Fit({ points, padding = 32, fitKey }: { points: [number, number][]; padding?: number; fitKey: string }) {
  const map = useMap();
  useEffect(() => {
    if (!points.length) return;
    if (points.length === 1) {
      map.setView(points[0], 14, { animate: false });
      return;
    }
    map.fitBounds(L.latLngBounds(points), { padding: [padding, padding], maxZoom: 15, animate: false });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fitKey, map]);
  return null;
}

/** Fly to a point (a search result) whenever its key changes. */
function FlyTo({ focus }: { focus?: { lat: number; lng: number; key: number } | null }) {
  const map = useMap();
  const last = useRef(focus?.key ?? 0);
  useEffect(() => {
    if (!focus || focus.key === last.current) return;
    last.current = focus.key;
    map.flyTo([focus.lat, focus.lng], Math.max(map.getZoom(), 16), { duration: 0.8 });
  }, [focus, map]);
  // Cancel a running fly animation when the map goes away. Only the animation
  // frame is cancelled: map.stop() would reset the view and touch removed panes.
  useEffect(
    () => () => {
      try {
        (map as unknown as { _stop?: () => void })._stop?.();
      } catch {
        /* map already removed */
      }
    },
    [map],
  );
  return null;
}

function Clicks({ onClick }: { onClick?: (p: LatLng) => void }) {
  useMapEvents({
    click(e) {
      onClick?.({ lat: e.latlng.lat, lng: e.latlng.lng });
    },
  });
  return null;
}

function KeepSized() {
  const map = useMap();
  useEffect(() => {
    const ro = new ResizeObserver(() => map.invalidateSize());
    ro.observe(map.getContainer());
    return () => ro.disconnect();
  }, [map]);
  return null;
}

export default function RouteMap({
  routes = [],
  markers = [],
  circles = [],
  onMapClick,
  fitKey = "",
  label,
  dark = false,
  attribution,
  className = "h-72",
  center,
  focus,
}: {
  routes?: MapRoute[];
  markers?: MapMarker[];
  circles?: MapCircle[];
  onMapClick?: (p: LatLng) => void;
  fitKey?: string;
  label: string;
  dark?: boolean;
  attribution: string;
  className?: string;
  center?: LatLng | null;
  focus?: { lat: number; lng: number; key: number } | null;
}) {
  const [layer, setLayer] = useState<BaseLayer>("map");
  const points = useMemo<[number, number][]>(
    () => [...routes.flatMap((r) => r.path), ...markers.map((m) => [m.lat, m.lng] as [number, number])],
    [routes, markers],
  );
  const c = center ?? DEFAULT_CENTER;
  return (
    <div dir="ltr" className={`relative ${className}`} role="application" aria-label={label}>
      <LayerToggle value={layer} onChange={setLayer} />
      <MapContainer center={[c.lat, c.lng]} zoom={12} className="masar-map h-full w-full" attributionControl zoomControl>
        <BaseLayerTiles layer={layer} dark={dark} attribution={attribution} />
        <FlyTo focus={focus} />
        <KeepSized />
        <Fit points={points} fitKey={fitKey} />
        <Clicks onClick={onMapClick} />
        {circles.map((ci) => (
          <Circle
            key={ci.id}
            center={[ci.lat, ci.lng]}
            radius={ci.radius}
            pathOptions={{
              color: ci.active ? "#009767" : "#94a3b8",
              weight: ci.active ? 2 : 1,
              fillColor: ci.active ? "#009767" : "#94a3b8",
              fillOpacity: ci.active ? 0.15 : 0.05,
              dashArray: ci.active ? undefined : "4 4",
            }}
            eventHandlers={ci.onClick ? { click: (e) => { L.DomEvent.stopPropagation(e); ci.onClick!(); } } : undefined}
          >
            {ci.label ? <Tooltip direction="center" permanent={false}>{ci.label}</Tooltip> : null}
          </Circle>
        ))}
        {routes.map((r) => (
          <Polyline
            key={r.id}
            positions={r.path}
            pathOptions={{ color: r.color ?? "#009767", weight: r.weight ?? 5, opacity: 0.9, dashArray: r.dashed ? "8 8" : undefined, lineCap: "round" }}
            eventHandlers={r.onClick ? { click: (e) => { L.DomEvent.stopPropagation(e); r.onClick!(); } } : undefined}
          >
            {r.label ? <Tooltip sticky>{r.label}</Tooltip> : null}
          </Polyline>
        ))}
        {markers.map((mk) => (
          <Marker
            key={mk.id}
            position={[mk.lat, mk.lng]}
            icon={icon(mk.kind, mk.n)}
            draggable={!!mk.draggable}
            eventHandlers={
              mk.onDrag
                ? {
                    dragend(e) {
                      const ll = (e.target as L.Marker).getLatLng();
                      mk.onDrag!({ lat: ll.lat, lng: ll.lng });
                    },
                  }
                : undefined
            }
          >
            {mk.label ? <Tooltip direction="top" offset={[0, -24]}>{mk.label}</Tooltip> : null}
          </Marker>
        ))}
      </MapContainer>
    </div>
  );
}
