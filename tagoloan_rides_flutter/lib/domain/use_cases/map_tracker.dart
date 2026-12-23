import 'dart:math' as math;

const double tagoloanCenterLat = 8.5394;
const double tagoloanCenterLng = 124.7580;

const double tagoloanLngMin = 124.732;
const double tagoloanLngMax = 124.842;
const double tagoloanLatMin = 8.505;
const double tagoloanLatMax = 8.568;

class MapPoint2D {
  const MapPoint2D(this.x, this.y);
  final double x;
  final double y;
}

class RouteTrackerPose {
  const RouteTrackerPose({
    required this.x,
    required this.y,
    required this.angleDeg,
    required this.controlX,
    required this.controlY,
  });

  final double x;
  final double y;
  final double angleDeg;
  final double controlX;
  final double controlY;
}

class LatLngTrackerPose {
  const LatLngTrackerPose({
    required this.lat,
    required this.lng,
    required this.angleDeg,
  });

  final double lat;
  final double lng;
  final double angleDeg;
}

MapPoint2D getRouteControlPoint(MapPoint2D pickup, MapPoint2D destination) {
  return MapPoint2D(
    (pickup.x + destination.x) / 2.0 + 6.0,
    math.min(pickup.y, destination.y) - 8.0,
  );
}

RouteTrackerPose evaluateRouteBezierPose(
  MapPoint2D pickup,
  MapPoint2D destination,
  double rawT,
) {
  final t = rawT.clamp(0.0, 1.0);
  final ctrl = getRouteControlPoint(pickup, destination);
  final oneMinusT = 1.0 - t;

  final x =
      oneMinusT * oneMinusT * pickup.x +
      2 * oneMinusT * t * ctrl.x +
      t * t * destination.x;
  final y =
      oneMinusT * oneMinusT * pickup.y +
      2 * oneMinusT * t * ctrl.y +
      t * t * destination.y;

  final dx =
      2 * oneMinusT * (ctrl.x - pickup.x) + 2 * t * (destination.x - ctrl.x);
  final dy =
      2 * oneMinusT * (ctrl.y - pickup.y) + 2 * t * (destination.y - ctrl.y);

  final rad = math.atan2(dy, dx);
  final angleDeg = (rad * 180.0) / math.pi + 90.0;

  return RouteTrackerPose(
    x: x,
    y: y,
    angleDeg: angleDeg,
    controlX: ctrl.x,
    controlY: ctrl.y,
  );
}

List<MapPoint2D> buildRouteTrailPoints(
  MapPoint2D pickup,
  MapPoint2D destination,
  double rawT, {
  int steps = 20,
}) {
  final tMax = rawT.clamp(0.0, 1.0);
  final count = math.max(2, (steps * tMax).round() + 1);
  return List<MapPoint2D>.generate(count, (i) {
    final t = (i / (count - 1)) * tMax;
    final pose = evaluateRouteBezierPose(pickup, destination, t);
    return MapPoint2D(pose.x, pose.y);
  });
}

double computeHeadingDegrees(
  MapPoint2D from,
  MapPoint2D to, {
  double fallbackDeg = 0,
}) {
  final dx = to.x - from.x;
  final dy = to.y - from.y;
  if (dx.abs() < 0.001 && dy.abs() < 0.001) return fallbackDeg;
  final rad = math.atan2(dy, dx);
  return (rad * 180.0) / math.pi + 90.0;
}

MapPoint2D projectTagoloanLatLngToPercent(double lat, double lng) {
  final rawX = ((lng - tagoloanLngMin) / (tagoloanLngMax - tagoloanLngMin)) * 100.0;
  final rawY = ((tagoloanLatMax - lat) / (tagoloanLatMax - tagoloanLatMin)) * 100.0;
  return MapPoint2D(
    double.parse(rawX.clamp(4.0, 96.0).toStringAsFixed(2)),
    double.parse(rawY.clamp(6.0, 94.0).toStringAsFixed(2)),
  );
}

double computeLatLngHeadingDegrees({
  required double fromLat,
  required double fromLng,
  required double toLat,
  required double toLng,
  double fallbackDeg = 0,
}) {
  final dLng = toLng - fromLng;
  final dLat = toLat - fromLat;
  if (dLng.abs() < 1e-6 && dLat.abs() < 1e-6) return fallbackDeg;
  final cosLat = math.cos((fromLat * math.pi) / 180.0);
  final east = dLng * cosLat;
  final north = dLat;
  final degFromNorth = (math.atan2(east, north) * 180.0) / math.pi;
  return (degFromNorth + 360.0) % 360.0;
}

LatLngTrackerPose? evaluateLatLngPathPose(
  List<({double lat, double lng})> path,
  double rawT,
) {
  if (path.isEmpty) return null;
  if (path.length == 1) {
    return LatLngTrackerPose(lat: path[0].lat, lng: path[0].lng, angleDeg: 0);
  }
  final t = rawT.clamp(0.0, 1.0);
  final scaled = t * (path.length - 1);
  final idx = math.min(path.length - 2, scaled.floor());
  final localT = scaled - idx;

  final a = path[idx];
  final b = path[idx + 1];
  final lat = a.lat + (b.lat - a.lat) * localT;
  final lng = a.lng + (b.lng - a.lng) * localT;
  final angleDeg = computeLatLngHeadingDegrees(
    fromLat: a.lat,
    fromLng: a.lng,
    toLat: b.lat,
    toLng: b.lng,
  );
  return LatLngTrackerPose(lat: lat, lng: lng, angleDeg: angleDeg);
}
