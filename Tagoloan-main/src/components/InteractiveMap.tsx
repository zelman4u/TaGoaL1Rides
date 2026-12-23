import { useEffect, useMemo, useRef, useState } from 'react';
import {
  AdvancedMarker,
  APILoadingStatus,
  Map as GoogleMap,
  useApiLoadingStatus,
  useMap,
  useMapsLibrary,
} from '@vis.gl/react-google-maps';
import { motion } from 'motion/react';
import { Compass, Layers, LocateFixed, MapPin, Minus, Plus } from 'lucide-react';
import {
  buildRouteTrailPoints,
  computeHeadingDegrees,
  computeLatLngHeadingDegrees,
  evaluateLatLngPathPose,
  evaluateRouteBezierPose,
  getRouteControlPoint,
  TAGOLOAN_MAP_CENTER,
} from '../shared/mapTracker';
import type { BookingStatus, GeoPoint } from '../shared/types';

export interface MapMarkerRider {
  id: string;
  label: string;
  mapX: number;
  mapY: number;
  lat?: number;
  lng?: number;
  isOnline?: boolean;
  isAssigned?: boolean;
  vehicleSlug?: string;
  liveUpdatedAt?: number;
}

interface InteractiveMapProps {
  pickup?: GeoPoint | null;
  destination?: GeoPoint | null;
  riders?: MapMarkerRider[];
  presets?: GeoPoint[];
  onSelectLocation?: (loc: GeoPoint) => void;
  onLocateMe?: () => void;
  routeDistanceKm?: number;
  routeEtaMin?: number;
  trackingStatus?: BookingStatus | 'preview' | null;
  assignedRiderLabel?: string;
  liveTrailPoints?: Array<Pick<GeoPoint, 'mapX' | 'mapY'> & Partial<Pick<GeoPoint, 'lat' | 'lng'>>>;
  heightClass?: string;
  title?: string;
}

const HAS_GOOGLE_MAPS_KEY = Boolean(
  (import.meta.env.VITE_GOOGLE_MAPS_API_KEY as string | undefined)?.trim(),
);

const MAP_PIN_SPRING = {
  type: 'spring' as const,
  stiffness: 120,
  damping: 20,
  mass: 0.75,
};

function VehicleMapSprite({
  slug,
  size = 20,
}: {
  slug?: string;
  size?: number;
}) {
  if (slug === 'motorcycle') {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        className="block"
      >
        <rect x="10.2" y="2.2" width="3.6" height="5" rx="1.6" fill="currentColor" opacity="0.95" />
        <path d="M7.2 7.5H16.8" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" />
        <rect x="9.5" y="7" width="5" height="9.2" rx="2.4" fill="currentColor" />
        <circle cx="12" cy="11.2" r="2.2" fill="#38BDF8" />
        <rect x="10.3" y="16.4" width="3.4" height="5.2" rx="1.6" fill="currentColor" opacity="0.95" />
      </svg>
    );
  }

  if (slug === 'tricycle') {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        className="block"
      >
        <rect x="7" y="3.5" width="4.5" height="15.5" rx="2" fill="currentColor" />
        <rect x="12.5" y="7" width="5.5" height="10.5" rx="2.2" fill="currentColor" opacity="0.92" />
        <path d="M10.5 11.5H13.5" stroke="#38BDF8" strokeWidth="2" />
      </svg>
    );
  }

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      aria-hidden="true"
      className="block"
    >
      <rect x="6.5" y="2.5" width="11" height="19" rx="4.2" fill="currentColor" />
      <path d="M8.3 7.4C8.3 6.3 9.2 5.5 10.3 5.5H13.7C14.8 5.5 15.7 6.3 15.7 7.4L15.1 10H8.9L8.3 7.4Z" fill="#BAE6FD" />
      <rect x="9" y="14.5" width="6" height="2.6" rx="1" fill="#BAE6FD" opacity="0.8" />
      <circle cx="8.4" cy="3.8" r="0.9" fill="#FDE047" />
      <circle cx="15.6" cy="3.8" r="0.9" fill="#FDE047" />
    </svg>
  );
}

type ComputeRoutesPromise = ReturnType<typeof google.maps.routes.Route.computeRoutes>;

interface RouteLayerProps {
  origin: google.maps.LatLngLiteral | null;
  destination: google.maps.LatLngLiteral | null;
  liveBreadcrumbLatLngs: google.maps.LatLngLiteral[];
  onPathResolved: (path: google.maps.LatLngLiteral[]) => void;
}

function GoogleTagoloanRouteLayer({
  origin,
  destination,
  liveBreadcrumbLatLngs,
  onPathResolved,
}: RouteLayerProps) {
  const map = useMap();
  const routesLib = useMapsLibrary('routes');
  const mapsLib = useMapsLibrary('maps');

  const polylinesRef = useRef<google.maps.Polyline[]>([]);
  const fallbackPolylineRef = useRef<google.maps.Polyline | null>(null);
  const trailPolylineRef = useRef<google.maps.Polyline | null>(null);
  const lastFetchedKeyRef = useRef<string | null>(null);
  const inFlightRef = useRef<{ key: string; promise: ComputeRoutesPromise } | null>(null);
  const originRef = useRef(origin);
  const destRef = useRef(destination);
  const onPathResolvedRef = useRef(onPathResolved);

  useEffect(() => {
    originRef.current = origin;
    destRef.current = destination;
    onPathResolvedRef.current = onPathResolved;
  });

  const originKey = origin ? `${origin.lat.toFixed(5)},${origin.lng.toFixed(5)}` : '';
  const destKey = destination ? `${destination.lat.toFixed(5)},${destination.lng.toFixed(5)}` : '';

  useEffect(() => {
    if (!originKey || !destKey) {
      polylinesRef.current.forEach((p) => p.setMap(null));
      polylinesRef.current = [];
      fallbackPolylineRef.current?.setMap(null);
      fallbackPolylineRef.current = null;
      lastFetchedKeyRef.current = null;
      inFlightRef.current = null;
      onPathResolvedRef.current([]);
      return;
    }

    if (!map || !routesLib) {
      return;
    }

    const requestKey = `${originKey}->${destKey}`;
    if (lastFetchedKeyRef.current === requestKey) {
      polylinesRef.current.forEach((p) => {
        if (p.getMap() !== map) p.setMap(map);
      });
      return;
    }

    let cancelled = false;
    let activePromise: ComputeRoutesPromise;

    if (inFlightRef.current?.key === requestKey) {
      activePromise = inFlightRef.current.promise;
    } else {
      polylinesRef.current.forEach((p) => p.setMap(null));
      polylinesRef.current = [];
      fallbackPolylineRef.current?.setMap(null);
      fallbackPolylineRef.current = null;
      lastFetchedKeyRef.current = null;

      const request: google.maps.routes.ComputeRoutesRequest = {
        origin: originRef.current!,
        destination: destRef.current!,
        travelMode: 'DRIVING' as google.maps.TravelModeString,
        fields: ['path', 'viewport'],
      };

      activePromise = routesLib.Route.computeRoutes(request);
      inFlightRef.current = { key: requestKey, promise: activePromise };
    }

    activePromise
      .then(({ routes }) => {
        if (cancelled) return;
        if (inFlightRef.current?.key === requestKey) {
          inFlightRef.current = null;
        }
        lastFetchedKeyRef.current = requestKey;

        const primaryRoute = routes?.[0];
        if (!primaryRoute) {
          if (mapsLib && originRef.current && destRef.current) {
            const direct = new mapsLib.Polyline({
              path: [originRef.current, destRef.current],
              strokeColor: '#0F2CD8',
              strokeOpacity: 0.7,
              strokeWeight: 4,
              map,
            });
            fallbackPolylineRef.current = direct;
            onPathResolvedRef.current([originRef.current, destRef.current]);
          }
          return;
        }

        const created = primaryRoute.createPolylines();
        created.forEach((poly) => {
          poly.setOptions({
            strokeColor: '#0F2CD8',
            strokeOpacity: 0.9,
            strokeWeight: 5,
          });
          poly.setMap(map);
        });
        polylinesRef.current = created;

        if (primaryRoute.viewport) {
          map.fitBounds(primaryRoute.viewport, {
            top: 80,
            right: 96,
            bottom: 70,
            left: 96,
          });
          google.maps.event.addListenerOnce(map, 'idle', () => {
            const currentZoom = map.getZoom();
            if (currentZoom !== undefined && currentZoom > 15) {
              map.setZoom(15);
            }
          });
        }

        const rawPath = primaryRoute.path ?? [];
        const normalizedPath: google.maps.LatLngLiteral[] = rawPath.map((pt) => {
          const maybeFn = pt as unknown as { lat: number | (() => number); lng: number | (() => number) };
          return {
            lat: typeof maybeFn.lat === 'function' ? maybeFn.lat() : maybeFn.lat,
            lng: typeof maybeFn.lng === 'function' ? maybeFn.lng() : maybeFn.lng,
          };
        });
        if (normalizedPath.length >= 2) {
          onPathResolvedRef.current(normalizedPath);
        } else if (originRef.current && destRef.current) {
          onPathResolvedRef.current([originRef.current, destRef.current]);
        }
      })
      .catch(() => {
        if (cancelled) return;
        if (inFlightRef.current?.key === requestKey) {
          inFlightRef.current = null;
        }
        lastFetchedKeyRef.current = requestKey;
        if (mapsLib && originRef.current && destRef.current) {
          const direct = new mapsLib.Polyline({
            path: [originRef.current, destRef.current],
            strokeColor: '#0F2CD8',
            strokeOpacity: 0.72,
            strokeWeight: 4,
            map,
          });
          fallbackPolylineRef.current = direct;
          onPathResolvedRef.current([originRef.current, destRef.current]);
        }
      });

    return () => {
      cancelled = true;
    };
  }, [map, routesLib, mapsLib, originKey, destKey]);

  // Render live WebSocket breadcrumb trail polyline behind the moving vehicle
  useEffect(() => {
    if (!map || !mapsLib) return;
    if (liveBreadcrumbLatLngs.length < 2) {
      trailPolylineRef.current?.setMap(null);
      trailPolylineRef.current = null;
      return;
    }

    if (!trailPolylineRef.current) {
      trailPolylineRef.current = new mapsLib.Polyline({
        path: liveBreadcrumbLatLngs,
        strokeColor: '#10B981',
        strokeOpacity: 0.95,
        strokeWeight: 4,
        zIndex: 35,
        map,
      });
    } else {
      trailPolylineRef.current.setPath(liveBreadcrumbLatLngs);
      if (trailPolylineRef.current.getMap() !== map) {
        trailPolylineRef.current.setMap(map);
      }
    }
  }, [map, mapsLib, liveBreadcrumbLatLngs]);

  useEffect(() => {
    return () => {
      polylinesRef.current.forEach((p) => p.setMap(null));
      polylinesRef.current = [];
      fallbackPolylineRef.current?.setMap(null);
      fallbackPolylineRef.current = null;
      trailPolylineRef.current?.setMap(null);
      trailPolylineRef.current = null;
    };
  }, []);

  return null;
}

function GoogleCameraControls({
  centerTarget,
  zoomCommand,
}: {
  centerTarget: { lat: number; lng: number; seq: number } | null;
  zoomCommand: { delta: number; seq: number } | null;
}) {
  const map = useMap();

  useEffect(() => {
    if (!map || !centerTarget) return;
    map.panTo({ lat: centerTarget.lat, lng: centerTarget.lng });
    if ((map.getZoom() ?? 14) < 15) {
      map.setZoom(15);
    }
  }, [map, centerTarget]);

  useEffect(() => {
    if (!map || !zoomCommand) return;
    const current = map.getZoom() ?? 14;
    map.setZoom(Math.max(11, Math.min(18, current + zoomCommand.delta)));
  }, [map, zoomCommand]);

  return null;
}

export function InteractiveMap({
  pickup,
  destination,
  riders = [],
  presets = [],
  onSelectLocation,
  onLocateMe,
  routeDistanceKm,
  routeEtaMin,
  trackingStatus = null,
  assignedRiderLabel,
  liveTrailPoints = [],
  heightClass = 'h-[420px] lg:h-[620px]',
  title = 'Tagoloan, Misamis Oriental',
}: InteractiveMapProps) {
  const apiStatus = useApiLoadingStatus();
  const [mapType, setMapType] = useState<'roadmap' | 'hybrid'>('roadmap');
  const [centerCmd, setCenterCmd] = useState<{ lat: number; lng: number; seq: number } | null>(null);
  const [zoomCmd, setZoomCmd] = useState<{ delta: number; seq: number } | null>(null);
  const [fallbackZoom, setFallbackZoom] = useState(1);

  const [routeProgress, setRouteProgress] = useState(0);
  const [ambientPhase, setAmbientPhase] = useState(0);
  const [resolvedRoadPath, setResolvedRoadPath] = useState<google.maps.LatLngLiteral[]>([]);

  // Smooth interpolation state for live WebSocket GPS vehicle marker
  const [smoothedWsPos, setSmoothedWsPos] = useState<{
    lat: number;
    lng: number;
    angleDeg: number;
  } | null>(null);
  const lastWsTargetRef = useRef<{ lat: number; lng: number; angleDeg: number } | null>(null);

  const prevRiderCoordsRef = useRef<
    Record<string, { mapX: number; mapY: number; lat: number; lng: number; angleDeg: number }>
  >({});

  const riderAngles: Record<string, number> = {};
  for (const r of riders) {
    const prev = prevRiderCoordsRef.current[r.id];
    const nextLat = r.lat ?? TAGOLOAN_MAP_CENTER.lat;
    const nextLng = r.lng ?? TAGOLOAN_MAP_CENTER.lng;
    const nextAngle = prev
      ? r.lat !== undefined && r.lng !== undefined
        ? computeLatLngHeadingDegrees(prev, { lat: nextLat, lng: nextLng }, prev.angleDeg)
        : computeHeadingDegrees(prev, { mapX: r.mapX, mapY: r.mapY }, prev.angleDeg)
      : 0;
    riderAngles[r.id] = nextAngle;
  }

  useEffect(() => {
    for (const r of riders) {
      const prev = prevRiderCoordsRef.current[r.id];
      const nextLat = r.lat ?? TAGOLOAN_MAP_CENTER.lat;
      const nextLng = r.lng ?? TAGOLOAN_MAP_CENTER.lng;
      const nextAngle = prev
        ? r.lat !== undefined && r.lng !== undefined
          ? computeLatLngHeadingDegrees(prev, { lat: nextLat, lng: nextLng }, prev.angleDeg)
          : computeHeadingDegrees(prev, { mapX: r.mapX, mapY: r.mapY }, prev.angleDeg)
        : 0;
      prevRiderCoordsRef.current[r.id] = {
        mapX: r.mapX,
        mapY: r.mapY,
        lat: nextLat,
        lng: nextLng,
        angleDeg: nextAngle,
      };
    }
  }, [riders]);

  const hasRoute = Boolean(pickup && destination);
  const effectiveTracking: BookingStatus | 'preview' | null =
    trackingStatus ?? (hasRoute ? 'preview' : null);

  useEffect(() => {
    const prefersReduced =
      typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
    if (prefersReduced) {
      setRouteProgress(effectiveTracking === 'completed' ? 1 : 0.45);
      return;
    }

    let rafId = 0;
    const start = performance.now();

    const tick = (now: number) => {
      const elapsedSec = (now - start) / 1000;
      setAmbientPhase(elapsedSec);

      if (effectiveTracking === 'started') {
        setRouteProgress((elapsedSec % 14) / 14);
      } else if (effectiveTracking === 'assigned' || effectiveTracking === 'arriving') {
        setRouteProgress((elapsedSec % 8) / 8);
      } else if (effectiveTracking === 'arrived' || effectiveTracking === 'completed') {
        setRouteProgress(1);
      } else if (hasRoute) {
        setRouteProgress((elapsedSec % 11) / 11);
      } else {
        setRouteProgress(0);
      }

      rafId = requestAnimationFrame(tick);
    };

    rafId = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(rafId);
  }, [effectiveTracking, hasRoute]);

  const assignedRider = riders.find((r) => r.isAssigned) ?? riders[0];
  const hasLiveWsAssignedFeed = Boolean(
    assignedRider?.isAssigned && assignedRider.liveUpdatedAt && assignedRider.liveUpdatedAt > 0,
  );
  const isApproaching = effectiveTracking === 'assigned' || effectiveTracking === 'arriving';
  const showRouteTracker =
    hasRoute &&
    (effectiveTracking === 'started' ||
      effectiveTracking === 'preview' ||
      effectiveTracking === 'completed');

  // Interpolate Google Maps lat/lng smoothly when WebSocket rider:location events arrive
  const liveAssignedLat = assignedRider?.lat;
  const liveAssignedLng = assignedRider?.lng;
  useEffect(() => {
    if (!hasLiveWsAssignedFeed || liveAssignedLat === undefined || liveAssignedLng === undefined) {
      lastWsTargetRef.current = null;
      setSmoothedWsPos(null);
      return;
    }

    const target = { lat: liveAssignedLat, lng: liveAssignedLng };
    const prev = lastWsTargetRef.current;
    if (!prev) {
      const initial = { lat: target.lat, lng: target.lng, angleDeg: 0 };
      lastWsTargetRef.current = initial;
      setSmoothedWsPos(initial);
      return;
    }

    const angleDeg = computeLatLngHeadingDegrees(prev, target, prev.angleDeg);
    const startLat = prev.lat;
    const startLng = prev.lng;
    const durationMs = 450;
    const startTime = performance.now();
    let rafId = 0;

    const animateStep = (now: number) => {
      const raw = Math.min(1, (now - startTime) / durationMs);
      const eased = 1 - Math.pow(1 - raw, 3);
      const cur = {
        lat: startLat + (target.lat - startLat) * eased,
        lng: startLng + (target.lng - startLng) * eased,
        angleDeg,
      };
      lastWsTargetRef.current = cur;
      setSmoothedWsPos(cur);
      if (raw < 1) {
        rafId = requestAnimationFrame(animateStep);
      }
    };

    rafId = requestAnimationFrame(animateStep);
    return () => cancelAnimationFrame(rafId);
  }, [hasLiveWsAssignedFeed, liveAssignedLat, liveAssignedLng]);

  // Real Google Maps Lat/Lng Pose for running vehicle
  const activeGooglePath: google.maps.LatLngLiteral[] = useMemo(() => {
    if (showRouteTracker && pickup && destination) {
      return resolvedRoadPath.length >= 2
        ? resolvedRoadPath
        : [
            { lat: pickup.lat, lng: pickup.lng },
            { lat: destination.lat, lng: destination.lng },
          ];
    }
    if (isApproaching && pickup) {
      const startLat = assignedRider?.lat ?? pickup.lat - 0.008;
      const startLng = assignedRider?.lng ?? pickup.lng - 0.006;
      return [
        { lat: startLat, lng: startLng },
        { lat: pickup.lat, lng: pickup.lng },
      ];
    }
    return [];
  }, [showRouteTracker, isApproaching, pickup, destination, resolvedRoadPath, assignedRider?.lat, assignedRider?.lng]);

  const googleTrackerPose = useMemo(() => {
    if (hasLiveWsAssignedFeed && smoothedWsPos) {
      return smoothedWsPos;
    }
    if (activeGooglePath.length >= 2) {
      return evaluateLatLngPathPose(activeGooglePath, routeProgress);
    }
    return null;
  }, [hasLiveWsAssignedFeed, smoothedWsPos, activeGooglePath, routeProgress]);

  // Normalized 0..100 fallback poses for SVG Tagoloan map
  const approachStart: Pick<GeoPoint, 'mapX' | 'mapY'> | null =
    pickup && isApproaching
      ? {
          mapX: assignedRider?.mapX ?? Math.max(8, pickup.mapX - 16),
          mapY: assignedRider?.mapY ?? Math.min(90, pickup.mapY + 12),
        }
      : null;

  const fallbackSimulatedPose =
    showRouteTracker && pickup && destination
      ? evaluateRouteBezierPose(pickup, destination, routeProgress)
      : isApproaching && approachStart && pickup
        ? evaluateRouteBezierPose(approachStart, pickup, routeProgress)
        : null;

  const fallbackTrackerPose =
    hasLiveWsAssignedFeed && assignedRider
      ? {
          x: assignedRider.mapX,
          y: assignedRider.mapY,
          angleDeg: riderAngles[assignedRider.id] ?? 0,
        }
      : fallbackSimulatedPose;

  const fallbackTrailPoints =
    hasLiveWsAssignedFeed && liveTrailPoints.length >= 2
      ? liveTrailPoints.map((p) => `${p.mapX.toFixed(2)},${p.mapY.toFixed(2)}`).join(' ')
      : showRouteTracker && pickup && destination
        ? buildRouteTrailPoints(pickup, destination, routeProgress, 24)
        : isApproaching && approachStart && pickup
          ? buildRouteTrailPoints(approachStart, pickup, routeProgress, 16)
          : '';

  const fallbackPathD = hasRoute
    ? (() => {
        const ctrl = getRouteControlPoint(pickup!, destination!);
        return `M ${pickup!.mapX} ${pickup!.mapY} Q ${ctrl.controlX} ${ctrl.controlY} ${destination!.mapX} ${destination!.mapY}`;
      })()
    : '';

  const fallbackApproachD =
    isApproaching && approachStart && pickup
      ? (() => {
          const ctrl = getRouteControlPoint(approachStart, pickup);
          return `M ${approachStart.mapX} ${approachStart.mapY} Q ${ctrl.controlX} ${ctrl.controlY} ${pickup.mapX} ${pickup.mapY}`;
        })()
      : '';

  const liveBreadcrumbLatLngs: google.maps.LatLngLiteral[] = useMemo(
    () =>
      liveTrailPoints
        .filter((p): p is typeof p & { lat: number; lng: number } =>
          typeof p.lat === 'number' && typeof p.lng === 'number',
        )
        .map((p) => ({ lat: p.lat, lng: p.lng })),
    [liveTrailPoints],
  );

  const trackerStatusLabel = hasLiveWsAssignedFeed
    ? `Live GPS · ${assignedRiderLabel?.split(' ')[0] ?? assignedRider?.label.split(' ')[0] ?? 'Rider'}`
    : effectiveTracking === 'searching'
      ? 'Scanning nearby riders'
      : isApproaching
        ? `${assignedRiderLabel?.split(' ')[0] ?? assignedRider?.label.split(' ')[0] ?? 'Rider'} arriving · ${Math.round(routeProgress * 100)}%`
        : effectiveTracking === 'arrived'
          ? `${assignedRiderLabel?.split(' ')[0] ?? 'Rider'} at pickup`
          : effectiveTracking === 'started'
            ? `En route · ${Math.round(routeProgress * 100)}%`
            : effectiveTracking === 'completed'
              ? 'Arrived at destination'
              : 'Live Tagoloan Tracker';

  const useGoogleMaps =
    HAS_GOOGLE_MAPS_KEY &&
    apiStatus !== APILoadingStatus.AUTH_FAILURE &&
    apiStatus !== APILoadingStatus.FAILED;

  const handleLocateClick = () => {
    if (onLocateMe) {
      onLocateMe();
    }
    const target = pickup ?? presets[0];
    if (target) {
      setCenterCmd((prev) => ({
        lat: target.lat,
        lng: target.lng,
        seq: (prev?.seq ?? 0) + 1,
      }));
    }
  };

  return (
    <div
      data-testid="interactive-map"
      data-tracker-mode={hasLiveWsAssignedFeed ? 'websocket-live' : (effectiveTracking ?? 'idle')}
      data-map-engine={useGoogleMaps ? 'google-maps' : 'tagoloan-vector'}
      className={`relative w-full ${heightClass} rounded-3xl overflow-hidden border border-slate-200 dark:border-slate-800 bg-[#E6EFF8] dark:bg-slate-900 select-none`}
    >
      {useGoogleMaps ? (
        <div className="w-full h-full">
          <GoogleMap
            mapId="DEMO_MAP_ID"
            defaultCenter={TAGOLOAN_MAP_CENTER}
            defaultZoom={14}
            mapTypeId={mapType}
            gestureHandling="greedy"
            disableDefaultUI
            internalUsageAttributionIds={['gmp_mcp_codeassist_v1_aistudio']}
            style={{ width: '100%', height: '100%' }}
          >
            <GoogleCameraControls centerTarget={centerCmd} zoomCommand={zoomCmd} />
            <GoogleTagoloanRouteLayer
              origin={pickup ? { lat: pickup.lat, lng: pickup.lng } : null}
              destination={destination ? { lat: destination.lat, lng: destination.lng } : null}
              liveBreadcrumbLatLngs={liveBreadcrumbLatLngs}
              onPathResolved={setResolvedRoadPath}
            />

            {/* Clickable Tagoloan Barangay & Landmark Hubs */}
            {presets.map((loc) => {
              const isPickup = pickup?.name === loc.name;
              const isDest = destination?.name === loc.name;
              if (isPickup || isDest) return null;
              return (
                <AdvancedMarker
                  key={loc.name}
                  position={{ lat: loc.lat, lng: loc.lng }}
                  onClick={() => onSelectLocation?.(loc)}
                  title={`Select ${loc.name}`}
                  zIndex={10}
                >
                  <button
                    type="button"
                    aria-label={`Select ${loc.name}`}
                    className="group relative flex items-center justify-center min-w-[28px] min-h-[28px]"
                  >
                    <span className="w-3 h-3 rounded-full bg-white border-2 border-[#0B1A5B] shadow group-hover:scale-125 group-hover:border-[#0F2CD8] transition-transform" />
                    <span className="pointer-events-none opacity-0 group-hover:opacity-100 transition-opacity absolute bottom-full mb-1 px-2 py-0.5 rounded-md bg-slate-900 text-white text-[10px] font-medium whitespace-nowrap shadow">
                      {loc.name}
                    </span>
                  </button>
                </AdvancedMarker>
              );
            })}

            {/* Nearby Available Riders on Google Maps with Framer Motion '.map-pin' */}
            {riders.map((r, idx) => {
              if (r.isAssigned && (googleTrackerPose || effectiveTracking === 'arrived')) {
                return null;
              }
              const baseLat = r.lat ?? TAGOLOAN_MAP_CENTER.lat;
              const baseLng = r.lng ?? TAGOLOAN_MAP_CENTER.lng;
              const hasLiveWs = Boolean(r.liveUpdatedAt && r.liveUpdatedAt > 0);
              const driftLat = r.isOnline && !hasLiveWs ? Math.sin(ambientPhase * 0.7 + idx * 1.7) * 0.00045 : 0;
              const driftLng = r.isOnline && !hasLiveWs ? Math.cos(ambientPhase * 0.6 + idx * 2.1) * 0.00045 : 0;
              const pinAngle = hasLiveWs
                ? riderAngles[r.id] ?? 0
                : Math.cos(ambientPhase * 0.7 + idx * 1.7) * 24;

              return (
                <AdvancedMarker
                  key={r.id}
                  position={{ lat: baseLat + driftLat, lng: baseLng + driftLng }}
                  zIndex={25}
                >
                  <motion.div
                    data-testid="map-pin-rider"
                    data-rider-id={r.id}
                    initial={{ scale: 0.9, opacity: 0.85 }}
                    animate={{ scale: 1, opacity: 1 }}
                    transition={MAP_PIN_SPRING}
                    className="map-pin relative -translate-y-1/2"
                  >
                    {r.isOnline && (
                      <span className="rider-beacon absolute -inset-1.5 rounded-full bg-emerald-500/25" />
                    )}
                    <div
                      className={`relative flex items-center gap-1.5 px-2 py-1 rounded-full shadow-md border text-[11px] font-semibold whitespace-nowrap ${
                        r.isAssigned
                          ? 'bg-[#0F2CD8] text-white border-white'
                          : 'bg-white/95 text-slate-900 border-slate-200'
                      }`}
                    >
                      <motion.span
                        animate={{ rotate: pinAngle }}
                        transition={MAP_PIN_SPRING}
                        className="inline-flex items-center justify-center text-[#0F2CD8]"
                      >
                        <VehicleMapSprite slug={r.vehicleSlug} size={15} />
                      </motion.span>
                      <span>{r.label.split(' ')[0]}</span>
                    </div>
                  </motion.div>
                </AdvancedMarker>
              );
            })}

            {/* Running Vehicle Tracker on Google Maps ('map-pin' + directional sprite) */}
            {googleTrackerPose && (
              <AdvancedMarker
                position={{ lat: googleTrackerPose.lat, lng: googleTrackerPose.lng }}
                zIndex={50}
              >
                <motion.div
                  data-testid="animated-map-tracker"
                  initial={{ scale: 0.9 }}
                  animate={{ scale: 1 }}
                  transition={MAP_PIN_SPRING}
                  className="map-pin relative flex flex-col items-center pointer-events-none -translate-y-2"
                >
                  <span
                    className={`rider-beacon absolute bottom-0 w-10 h-10 rounded-full ${
                      hasLiveWsAssignedFeed ? 'bg-emerald-500/35' : 'bg-[#0F2CD8]/35'
                    }`}
                  />
                  <div className="mb-1 px-2.5 py-0.5 rounded-full bg-[#0B1A5B] text-white text-[10px] font-mono font-semibold tabular-nums shadow-md whitespace-nowrap flex items-center gap-1.5">
                    <span
                      className={`w-1.5 h-1.5 rounded-full ${
                        hasLiveWsAssignedFeed ? 'bg-emerald-400' : 'bg-sky-400'
                      }`}
                    />
                    <span>{trackerStatusLabel}</span>
                  </div>
                  <motion.div
                    animate={{ rotate: googleTrackerPose.angleDeg }}
                    transition={hasLiveWsAssignedFeed ? MAP_PIN_SPRING : { duration: 0.1, ease: 'linear' }}
                    className="relative w-10 h-10 rounded-full bg-[#0F2CD8] border-2 border-white shadow-lg flex items-center justify-center text-white"
                  >
                    <VehicleMapSprite slug={assignedRider?.vehicleSlug} size={20} />
                  </motion.div>
                </motion.div>
              </AdvancedMarker>
            )}

            {/* Pickup Pin */}
            {pickup && (
              <AdvancedMarker position={{ lat: pickup.lat, lng: pickup.lng }} zIndex={35}>
                <div className="relative flex flex-col items-center">
                  {(effectiveTracking === 'searching' || effectiveTracking === 'arrived') && (
                    <span className="rider-beacon absolute bottom-0 w-8 h-8 rounded-full bg-[#0F2CD8]/35" />
                  )}
                  <div className="px-2.5 py-1 rounded-lg bg-[#0B1A5B] text-white text-[11px] font-semibold shadow-lg whitespace-nowrap max-w-[170px] truncate mb-1">
                    Pickup · {pickup.name}
                  </div>
                  <div className="w-4 h-4 rounded-full bg-[#0F2CD8] border-2 border-white shadow-md" />
                </div>
              </AdvancedMarker>
            )}

            {/* Destination Pin */}
            {destination && (
              <AdvancedMarker position={{ lat: destination.lat, lng: destination.lng }} zIndex={35}>
                <div className="relative flex flex-col items-center">
                  <div className="px-2.5 py-1 rounded-lg bg-slate-900 text-white text-[11px] font-semibold shadow-lg whitespace-nowrap max-w-[170px] truncate mb-1">
                    Drop-off · {destination.name}
                  </div>
                  <div className="w-6 h-6 rounded-full bg-emerald-600 border-2 border-white shadow-md flex items-center justify-center text-white">
                    <MapPin className="w-3.5 h-3.5" />
                  </div>
                </div>
              </AdvancedMarker>
            )}
          </GoogleMap>
        </div>
      ) : (
        /* Tagoloan Geographic Vector Fallback (Macajalar Bay + Tagoloan River + National Highway) */
        <div
          className="absolute inset-0 transition-transform duration-300 ease-out origin-center"
          style={{ transform: `scale(${fallbackZoom})` }}
        >
          <svg
            viewBox="0 0 100 100"
            preserveAspectRatio="none"
            className="absolute inset-0 w-full h-full pointer-events-none"
          >
            {/* Landmass */}
            <rect x="0" y="0" width="100" height="100" className="fill-[#EEF3F9] dark:fill-slate-900" />
            {/* Macajalar Bay (Northwest Coastline) */}
            <path
              d="M 0 0 L 34 0 Q 25 18 16 32 Q 11 48 6 70 L 0 70 Z"
              className="fill-[#CFE7FA] dark:fill-sky-950/70"
            />
            <text x="6" y="18" fontSize="3.2" fontWeight="700" className="fill-sky-800/70 dark:fill-sky-300/70">
              Macajalar Bay
            </text>
            {/* Tagoloan River flowing southeast to northwest */}
            <path
              d="M 100 72 Q 70 64 46 56 Q 28 50 14 40"
              fill="none"
              stroke="#93C5FD"
              strokeWidth="2.8"
              strokeLinecap="round"
            />
            {/* Butuan-CDO-Iligan National Highway */}
            <path
              d="M 24 100 L 26 78 Q 28 56 34 38 L 46 0"
              fill="none"
              stroke="#FFFFFF"
              strokeWidth="2.4"
              strokeLinecap="round"
            />
            <path
              d="M 24 100 L 26 78 Q 28 56 34 38 L 46 0"
              fill="none"
              stroke="#CBD5E1"
              strokeWidth="0.6"
              strokeDasharray="1.8 1.5"
            />
            {/* East-West Highway Corridor to Mohon / Santa Ana */}
            <path
              d="M 25 46 Q 55 46 88 52"
              fill="none"
              stroke="#FFFFFF"
              strokeWidth="1.8"
              strokeLinecap="round"
            />
            <path
              d="M 35 26 Q 58 24 75 25"
              fill="none"
              stroke="#FFFFFF"
              strokeWidth="1.5"
              strokeLinecap="round"
            />

            {hasRoute && (
              <>
                <path
                  d={fallbackPathD}
                  fill="none"
                  stroke="#0F2CD8"
                  strokeWidth="1.5"
                  strokeOpacity="0.18"
                  strokeLinecap="round"
                />
                <path
                  d={fallbackPathD}
                  fill="none"
                  stroke="#0F2CD8"
                  strokeWidth="0.75"
                  strokeDasharray="2.4 1.6"
                  strokeLinecap="round"
                  className="route-dash-flow"
                />
              </>
            )}

            {fallbackApproachD && (
              <path
                d={fallbackApproachD}
                fill="none"
                stroke="#0EA5E9"
                strokeWidth="0.8"
                strokeDasharray="2 1.4"
                strokeLinecap="round"
                className="route-dash-flow"
              />
            )}

            {fallbackTrailPoints && (
              <polyline
                points={fallbackTrailPoints}
                fill="none"
                stroke={hasLiveWsAssignedFeed ? '#10B981' : isApproaching ? '#0284C7' : '#0F2CD8'}
                strokeWidth="1.25"
                strokeLinecap="round"
                strokeLinejoin="round"
              />
            )}
          </svg>

          {presets.map((loc) => {
            const isPickup = pickup?.name === loc.name;
            const isDest = destination?.name === loc.name;
            if (isPickup || isDest) return null;
            return (
              <button
                key={loc.name}
                type="button"
                onClick={() => onSelectLocation?.(loc)}
                style={{ left: `${loc.mapX}%`, top: `${loc.mapY}%` }}
                title={`Select ${loc.name}`}
                aria-label={`Select ${loc.name}`}
                className="absolute -translate-x-1/2 -translate-y-1/2 group z-10 min-w-[32px] min-h-[32px] flex items-center justify-center"
              >
                <span className="w-2.5 h-2.5 rounded-full bg-white dark:bg-slate-800 border-2 border-slate-500 dark:border-slate-400 shadow-sm group-hover:scale-125 group-hover:border-[#0F2CD8] transition-transform" />
                <span className="pointer-events-none opacity-0 group-hover:opacity-100 transition-opacity absolute bottom-full mb-1 px-2 py-0.5 rounded-md bg-slate-900 text-white text-[10px] font-medium whitespace-nowrap shadow">
                  {loc.name}
                </span>
              </button>
            );
          })}

          {riders.map((r, idx) => {
            if (r.isAssigned && (fallbackTrackerPose || effectiveTracking === 'arrived')) {
              return null;
            }
            const hasLiveWs = Boolean(r.liveUpdatedAt && r.liveUpdatedAt > 0);
            const driftX = r.isOnline && !hasLiveWs ? Math.sin(ambientPhase * 0.75 + idx * 1.9) * 1.4 : 0;
            const driftY = r.isOnline && !hasLiveWs ? Math.cos(ambientPhase * 0.65 + idx * 2.3) * 1.1 : 0;
            const pinX = Math.max(4, Math.min(96, r.mapX + driftX));
            const pinY = Math.max(6, Math.min(94, r.mapY + driftY));
            const pinAngle = hasLiveWs
              ? riderAngles[r.id] ?? 0
              : Math.cos(ambientPhase * 0.75 + idx * 1.9) * 28;

            return (
              <motion.div
                key={r.id}
                data-testid="map-pin-rider"
                data-rider-id={r.id}
                initial={false}
                animate={{ left: `${pinX}%`, top: `${pinY}%` }}
                transition={hasLiveWs ? MAP_PIN_SPRING : { duration: 0.12, ease: 'linear' }}
                className="map-pin absolute -translate-x-1/2 -translate-y-1/2 z-20 will-change-transform"
              >
                {r.isOnline && (
                  <span className="rider-beacon absolute -inset-1.5 rounded-full bg-emerald-500/25" />
                )}
                <div
                  className={`relative flex items-center gap-1.5 px-2 py-1 rounded-full shadow-md border text-[11px] font-semibold whitespace-nowrap ${
                    r.isAssigned
                      ? 'bg-[#0F2CD8] text-white border-white dark:border-slate-900'
                      : 'bg-white/95 dark:bg-slate-900/95 text-slate-900 dark:text-slate-100 border-slate-200 dark:border-slate-700'
                  }`}
                >
                  <motion.span
                    animate={{ rotate: pinAngle }}
                    transition={MAP_PIN_SPRING}
                    className="inline-flex items-center justify-center text-[#0F2CD8] dark:text-sky-400"
                  >
                    <VehicleMapSprite slug={r.vehicleSlug} size={15} />
                  </motion.span>
                  <span>{r.label.split(' ')[0]}</span>
                </div>
              </motion.div>
            );
          })}

          {fallbackTrackerPose && (
            <motion.div
              data-testid="animated-map-tracker"
              initial={false}
              animate={{ left: `${fallbackTrackerPose.x}%`, top: `${fallbackTrackerPose.y}%` }}
              transition={hasLiveWsAssignedFeed ? MAP_PIN_SPRING : { duration: 0.08, ease: 'linear' }}
              className="map-pin absolute -translate-x-1/2 -translate-y-1/2 z-40 pointer-events-none"
            >
              <span
                className={`rider-beacon absolute -inset-3 rounded-full ${
                  hasLiveWsAssignedFeed ? 'bg-emerald-500/35' : 'bg-[#0F2CD8]/35'
                }`}
              />
              <div className="relative flex flex-col items-center">
                <div className="mb-1.5 px-2.5 py-0.5 rounded-full bg-[#0B1A5B] text-white text-[10px] font-mono font-semibold tabular-nums shadow-md whitespace-nowrap flex items-center gap-1.5">
                  <span
                    className={`w-1.5 h-1.5 rounded-full ${
                      hasLiveWsAssignedFeed ? 'bg-emerald-400' : 'bg-sky-400'
                    }`}
                  />
                  <span>{trackerStatusLabel}</span>
                </div>
                <motion.div
                  animate={{ rotate: fallbackTrackerPose.angleDeg }}
                  transition={hasLiveWsAssignedFeed ? MAP_PIN_SPRING : { duration: 0.1, ease: 'linear' }}
                  className="w-10 h-10 rounded-full bg-[#0F2CD8] border-2 border-white shadow-lg flex items-center justify-center text-white"
                >
                  <VehicleMapSprite slug={assignedRider?.vehicleSlug} size={20} />
                </motion.div>
              </div>
            </motion.div>
          )}

          {pickup && (
            <div
              style={{ left: `${pickup.mapX}%`, top: `${pickup.mapY}%` }}
              className="absolute -translate-x-1/2 -translate-y-1/2 z-30"
            >
              {(effectiveTracking === 'searching' || effectiveTracking === 'arrived') && (
                <>
                  <span className="rider-beacon absolute -inset-5 rounded-full bg-[#0F2CD8]/25" />
                  <span className="rider-beacon absolute -inset-2.5 rounded-full bg-[#0F2CD8]/35" />
                </>
              )}
              <div className="relative flex flex-col items-center">
                <div
                  className={`px-2.5 py-1 rounded-lg bg-[#0B1A5B] text-white text-[11px] font-semibold shadow-lg whitespace-nowrap mb-1 ${
                    pickup.mapX > 65 ? '-translate-x-10' : pickup.mapX < 30 ? 'translate-x-8' : ''
                  }`}
                >
                  Pickup · {pickup.name}
                </div>
                <div className="w-4 h-4 rounded-full bg-[#0F2CD8] border-2 border-white shadow-md" />
              </div>
            </div>
          )}

          {destination && (
            <div
              style={{ left: `${destination.mapX}%`, top: `${destination.mapY}%` }}
              className="absolute -translate-x-1/2 -translate-y-1/2 z-30"
            >
              <div className="relative flex flex-col items-center">
                <div
                  className={`px-2.5 py-1 rounded-lg bg-slate-900 dark:bg-white text-white dark:text-slate-900 text-[11px] font-semibold shadow-lg whitespace-nowrap mb-1 ${
                    destination.mapX > 65
                      ? '-translate-x-10'
                      : destination.mapX < 30
                        ? 'translate-x-8'
                        : ''
                  }`}
                >
                  Drop-off · {destination.name}
                </div>
                <div className="w-6 h-6 rounded-full bg-emerald-600 border-2 border-white shadow-md flex items-center justify-center text-white">
                  <MapPin className="w-3.5 h-3.5" />
                </div>
              </div>
            </div>
          )}
        </div>
      )}

      {/* Top Left Route / Tagoloan Location Pill */}
      <div className="absolute top-4 left-4 right-4 z-30 pointer-events-none flex flex-wrap items-center gap-2">
        <div className="pointer-events-auto inline-flex items-center gap-2 px-3.5 py-2 rounded-2xl bg-white/95 dark:bg-slate-900/95 backdrop-blur-md border border-slate-200/80 dark:border-slate-700 shadow-sm text-xs font-medium text-slate-800 dark:text-slate-100 max-w-full">
          <Compass className="w-3.5 h-3.5 text-[#0F2CD8] dark:text-sky-400 shrink-0" />
          <span className={`whitespace-nowrap ${hasRoute ? 'hidden sm:inline' : ''}`}>{title}</span>
          {routeDistanceKm !== undefined && routeEtaMin !== undefined && (
            <>
              <span className="hidden sm:inline text-slate-300 dark:text-slate-600">|</span>
              <span className="font-mono tabular-nums font-semibold text-[#0F2CD8] dark:text-sky-400 whitespace-nowrap">
                {routeDistanceKm.toFixed(1)} km · {routeEtaMin} mins
              </span>
            </>
          )}
          {effectiveTracking && (
            <>
              <span className="text-slate-300 dark:text-slate-600">·</span>
              <span className="text-[11px] font-semibold text-emerald-700 dark:text-emerald-400 whitespace-nowrap">
                {trackerStatusLabel}
              </span>
            </>
          )}
        </div>
      </div>

      {/* Right Map Controls (Layer toggle + Locate + Zoom) */}
      <div className="absolute bottom-4 right-4 z-30 flex flex-col gap-2">
        {useGoogleMaps && (
          <button
            type="button"
            onClick={() => setMapType((m) => (m === 'roadmap' ? 'hybrid' : 'roadmap'))}
            aria-label={mapType === 'roadmap' ? 'Switch to satellite map' : 'Switch to street map'}
            title={mapType === 'roadmap' ? 'Satellite View' : 'Street View'}
            className="w-11 h-11 rounded-2xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-700 shadow-md flex items-center justify-center text-slate-700 dark:text-slate-200 hover:text-[#0F2CD8] transition-colors"
          >
            <Layers className="w-5 h-5" />
          </button>
        )}
        {onLocateMe && (
          <button
            type="button"
            onClick={handleLocateClick}
            aria-label="Detect current location"
            title="Detect current location"
            className="w-11 h-11 rounded-2xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-700 shadow-md flex items-center justify-center text-slate-700 dark:text-slate-200 hover:text-[#0F2CD8] transition-colors"
          >
            <LocateFixed className="w-5 h-5" />
          </button>
        )}
        <div className="flex flex-col rounded-2xl bg-white dark:bg-slate-900 border border-slate-200 dark:border-slate-700 shadow-md overflow-hidden">
          <button
            type="button"
            onClick={() => {
              if (useGoogleMaps) {
                setZoomCmd((prev) => ({ delta: 1, seq: (prev?.seq ?? 0) + 1 }));
              } else {
                setFallbackZoom((z) => Math.min(1.5, Number((z + 0.15).toFixed(2))));
              }
            }}
            aria-label="Zoom in map"
            className="w-11 h-11 flex items-center justify-center text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800 border-b border-slate-100 dark:border-slate-800"
          >
            <Plus className="w-4 h-4" />
          </button>
          <button
            type="button"
            onClick={() => {
              if (useGoogleMaps) {
                setZoomCmd((prev) => ({ delta: -1, seq: (prev?.seq ?? 0) + 1 }));
              } else {
                setFallbackZoom((z) => Math.max(0.9, Number((z - 0.15).toFixed(2))));
              }
            }}
            aria-label="Zoom out map"
            className="w-11 h-11 flex items-center justify-center text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-slate-800"
          >
            <Minus className="w-4 h-4" />
          </button>
        </div>
      </div>
    </div>
  );
}
