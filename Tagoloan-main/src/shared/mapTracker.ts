import type { GeoPoint } from './types';

export interface RouteTrackerPose {
  x: number;
  y: number;
  angleDeg: number;
  controlX: number;
  controlY: number;
}

export function getRouteControlPoint(pickup: Pick<GeoPoint, 'mapX' | 'mapY'>, destination: Pick<GeoPoint, 'mapX' | 'mapY'>) {
  return {
    controlX: (pickup.mapX + destination.mapX) / 2 + 6,
    controlY: Math.min(pickup.mapY, destination.mapY) - 8,
  };
}

/**
 * Evaluates a point and heading angle (in CSS rotate degrees where 0deg points up/north)
 * along the quadratic Bezier curve from pickup to destination at normalized progress t in [0, 1].
 */
export function evaluateRouteBezierPose(
  pickup: Pick<GeoPoint, 'mapX' | 'mapY'>,
  destination: Pick<GeoPoint, 'mapX' | 'mapY'>,
  rawT: number,
): RouteTrackerPose {
  const t = Math.max(0, Math.min(1, rawT));
  const { controlX, controlY } = getRouteControlPoint(pickup, destination);

  const oneMinusT = 1 - t;
  const x =
    oneMinusT * oneMinusT * pickup.mapX +
    2 * oneMinusT * t * controlX +
    t * t * destination.mapX;
  const y =
    oneMinusT * oneMinusT * pickup.mapY +
    2 * oneMinusT * t * controlY +
    t * t * destination.mapY;

  // Derivative dB/dt
  const dx =
    2 * oneMinusT * (controlX - pickup.mapX) + 2 * t * (destination.mapX - controlX);
  const dy =
    2 * oneMinusT * (controlY - pickup.mapY) + 2 * t * (destination.mapY - controlY);

  // Convert math angle (0 = +x east) to CSS rotate where 0deg points up (-y north)
  const rad = Math.atan2(dy, dx);
  const angleDeg = (rad * 180) / Math.PI + 90;

  return { x, y, angleDeg, controlX, controlY };
}

/**
 * Samples polyline coordinates along the route curve from t=0 up to rawT
 * so the UI can render a solid active progress trail behind the moving vehicle.
 */
export function buildRouteTrailPoints(
  pickup: Pick<GeoPoint, 'mapX' | 'mapY'>,
  destination: Pick<GeoPoint, 'mapX' | 'mapY'>,
  rawT: number,
  steps = 20,
): string {
  const tMax = Math.max(0, Math.min(1, rawT));
  const count = Math.max(2, Math.round(steps * tMax) + 1);
  const pts: string[] = [];
  for (let i = 0; i < count; i++) {
    const t = (i / (count - 1)) * tMax;
    const pose = evaluateRouteBezierPose(pickup, destination, t);
    pts.push(`${pose.x.toFixed(2)},${pose.y.toFixed(2)}`);
  }
  return pts.join(' ');
}

/**
 * Computes CSS rotation angle in degrees (0deg = up/north) from one map point to another.
 */
export function computeHeadingDegrees(
  from: Pick<GeoPoint, 'mapX' | 'mapY'>,
  to: Pick<GeoPoint, 'mapX' | 'mapY'>,
  fallbackDeg = 0,
): number {
  const dx = to.mapX - from.mapX;
  const dy = to.mapY - from.mapY;
  if (Math.abs(dx) < 0.001 && Math.abs(dy) < 0.001) {
    return fallbackDeg;
  }
  const rad = Math.atan2(dy, dx);
  return (rad * 180) / Math.PI + 90;
}

export const TAGOLOAN_MAP_CENTER = {
  lat: 8.5394,
  lng: 124.758,
};

export const TAGOLOAN_MAP_BOUNDS = {
  lngMin: 124.732,
  lngMax: 124.842,
  latMin: 8.505,
  latMax: 8.568,
};

/**
 * Projects real Tagoloan, Misamis Oriental latitude/longitude onto normalized 0..100 canvas coordinates.
 */
export function projectTagoloanLatLngToPercent(lat: number, lng: number): { mapX: number; mapY: number } {
  const { lngMin, lngMax, latMin, latMax } = TAGOLOAN_MAP_BOUNDS;
  const rawX = ((lng - lngMin) / (lngMax - lngMin)) * 100;
  const rawY = ((latMax - lat) / (latMax - latMin)) * 100;
  return {
    mapX: Number(Math.max(4, Math.min(96, rawX)).toFixed(2)),
    mapY: Number(Math.max(6, Math.min(94, rawY)).toFixed(2)),
  };
}

/**
 * Computes CSS heading rotation in degrees (0deg = North) between two geographic coordinates.
 */
export function computeLatLngHeadingDegrees(
  from: { lat: number; lng: number },
  to: { lat: number; lng: number },
  fallbackDeg = 0,
): number {
  const dLng = to.lng - from.lng;
  const dLat = to.lat - from.lat;
  if (Math.abs(dLng) < 1e-6 && Math.abs(dLat) < 1e-6) {
    return fallbackDeg;
  }
  const cosLat = Math.cos((from.lat * Math.PI) / 180);
  const east = dLng * cosLat;
  const north = dLat;
  const degFromNorth = (Math.atan2(east, north) * 180) / Math.PI;
  return (degFromNorth + 360) % 360;
}

export interface LatLngTrackerPose {
  lat: number;
  lng: number;
  angleDeg: number;
}

/**
 * Samples interpolated lat/lng and directional bearing along a polyline path (or origin->destination fallback).
 */
export function evaluateLatLngPathPose(
  path: Array<{ lat: number; lng: number }>,
  rawT: number,
): LatLngTrackerPose | null {
  if (path.length === 0) return null;
  if (path.length === 1) {
    return { lat: path[0].lat, lng: path[0].lng, angleDeg: 0 };
  }

  const t = Math.max(0, Math.min(1, rawT));
  const scaled = t * (path.length - 1);
  const idx = Math.min(path.length - 2, Math.floor(scaled));
  const localT = scaled - idx;

  const a = path[idx];
  const b = path[idx + 1];
  const lat = a.lat + (b.lat - a.lat) * localT;
  const lng = a.lng + (b.lng - a.lng) * localT;
  const angleDeg = computeLatLngHeadingDegrees(a, b, 0);

  return { lat, lng, angleDeg };
}

