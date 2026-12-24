import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../../data/models/models.dart';
import '../../../data/models/rush_models.dart';
import '../../../domain/use_cases/map_tracker.dart';
import '../theme/app_theme.dart';
import 'vehicle_3d_marker.dart';

class MapMarkerRider {
  const MapMarkerRider({
    required this.id,
    required this.label,
    required this.mapX,
    required this.mapY,
    this.lat,
    this.lng,
    this.headingDeg = 0,
    this.speedKmh = 0,
    this.isOnline = false,
    this.isAssigned = false,
    this.inTransaction = false,
    this.vehicleSlug,
    this.liveUpdatedAt,
    this.locationSource,
    this.locationStale = false,
    this.reportedBarangay,
    this.lastDispatchPin,
    this.lastDropoffPin,
  });

  final String id;
  final String label;
  final double mapX;
  final double mapY;
  final double? lat;
  final double? lng;
  final double headingDeg;
  final double speedKmh;
  final bool isOnline;
  final bool isAssigned;
  final bool inTransaction;
  final String? vehicleSlug;
  final int? liveUpdatedAt;
  final String? locationSource; // 'gps' | 'manual' | 'stale' | 'demo'
  final bool locationStale;
  final String? reportedBarangay;
  final SecurityLocationPin? lastDispatchPin;
  final SecurityLocationPin? lastDropoffPin;
}

enum _MapLayerMode { googleRoad, googleSatellite, vector }

/// Multi-engine Google Map & Live 3D Vehicle Tracker:
/// - **Google Map** (Roadmap tiles — works across Web, Windows, Android & iOS)
/// - **Google Satellite** (Hybrid Satellite tiles)
/// - **Tagoloan Vector Fallback** (Offline `CustomPainter`)
/// Supports both single-trip tracking (Passenger/Rider) and full multi-transaction
/// live fleet monitoring (Admin: all riders + all active passengers + 3D running cars).
class InteractiveTagoloanMap extends StatefulWidget {
  const InteractiveTagoloanMap({
    super.key,
    this.pickup,
    this.destination,
    this.riders = const [],
    this.activeTransactions = const [],
    this.presets = const [],
    this.terminals = const [],
    this.barangays = const [],
    this.serviceAreas = const [],
    this.showLayerToggles = false,
    this.onSelectLocation,
    this.onLocateMe,
    this.routeDistanceKm,
    this.routeEtaMin,
    this.trackingStatus,
    this.assignedRiderLabel,
    this.liveTrailPoints = const [],
    this.liveTransaction,
    this.focusTarget,
    this.height = 300,
    this.title,
    this.initialVectorMode = false,
  });

  final GeoPoint? pickup;
  final GeoPoint? destination;
  final List<MapMarkerRider> riders;
  final List<LiveTransactionSnapshot> activeTransactions;
  final List<GeoPoint> presets;
  final List<TerminalRecord> terminals;
  final List<BarangayRecord> barangays;
  final List<ServiceAreaRecord> serviceAreas;
  final bool showLayerToggles;
  final ValueChanged<GeoPoint>? onSelectLocation;
  final VoidCallback? onLocateMe;
  final double? routeDistanceKm;
  final int? routeEtaMin;
  final String? trackingStatus;
  final String? assignedRiderLabel;
  final List<({double lat, double lng, double mapX, double mapY})>
  liveTrailPoints;
  final LiveTransactionSnapshot? liveTransaction;
  final ({double lat, double lng, int seq})? focusTarget;
  final double height;
  final String? title;
  final bool initialVectorMode;

  @override
  State<InteractiveTagoloanMap> createState() => _InteractiveTagoloanMapState();
}

class _InteractiveTagoloanMapState extends State<InteractiveTagoloanMap>
    with SingleTickerProviderStateMixin {
  final MapController _mapController = MapController();
  late final AnimationController _animController;
  late _MapLayerMode _layerMode;
  double _currentZoom = 14.2;
  bool _showRushTerminals = true;
  bool _showPublicTerminals = true;
  bool _showServiceAreas = true;
  bool _showRidersLayer = true;
  bool _showSecurityPins = true;

  @override
  void initState() {
    super.initState();
    _layerMode = widget.initialVectorMode
        ? _MapLayerMode.vector
        : _MapLayerMode.googleRoad;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant InteractiveTagoloanMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusTarget != null &&
        widget.focusTarget?.seq != oldWidget.focusTarget?.seq &&
        _layerMode != _MapLayerMode.vector) {
      final f = widget.focusTarget!;
      _currentZoom = 15.2;
      _mapController.move(LatLng(f.lat, f.lng), _currentZoom);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  String _trackerLabel(double progress) {
    if (widget.activeTransactions.isNotEmpty && widget.pickup == null) {
      final txCount = widget.activeTransactions.length;
      final onlineCount = widget.riders.where((r) => r.isOnline).length;
      return 'GOOGLE LIVE · $txCount Active Trip${txCount == 1 ? '' : 's'} · $onlineCount Online';
    }
    if (widget.liveTransaction != null) {
      final tx = widget.liveTransaction!;
      final first = (tx.riderName ?? 'Rider').split(' ').first;
      final motion = tx.speedKmh > 0.5
          ? '${tx.speedKmh.round()} km/h'
          : 'Stationary';
      return 'LIVE GPS · $first · $motion';
    }
    final riderFirst =
        (widget.assignedRiderLabel ??
                widget.riders
                    .where((r) => r.isAssigned)
                    .map((r) => r.label)
                    .firstOrNull ??
                'Rider')
            .split(' ')
            .first;
    switch (widget.trackingStatus) {
      case 'searching':
        return 'Scanning nearby riders...';
      case 'assigned':
      case 'arriving':
        return '$riderFirst assigned · waiting for GPS move';
      case 'arrived':
        return '$riderFirst at pickup (Stationary)';
      case 'started':
        return 'Live GPS tracking · $riderFirst';
      case 'completed':
        return 'Arrived at destination';
      default:
        return widget.title ?? 'Google Live Tagoloan Map';
    }
  }

  void _cycleLayer() {
    setState(() {
      switch (_layerMode) {
        case _MapLayerMode.googleRoad:
          _layerMode = _MapLayerMode.googleSatellite;
          break;
        case _MapLayerMode.googleSatellite:
          _layerMode = _MapLayerMode.vector;
          break;
        case _MapLayerMode.vector:
          _layerMode = _MapLayerMode.googleRoad;
          break;
      }
    });
  }

  String get _layerLabel {
    switch (_layerMode) {
      case _MapLayerMode.googleRoad:
        return 'Google Map';
      case _MapLayerMode.googleSatellite:
        return 'Satellite';
      case _MapLayerMode.vector:
        return 'Vector';
    }
  }

  void _zoomBy(double delta) {
    setState(() {
      _currentZoom = (_currentZoom + delta).clamp(11.5, 18.5);
    });
    if (_layerMode != _MapLayerMode.vector) {
      _mapController.move(_mapController.camera.center, _currentZoom);
    }
  }

  void _recenter() {
    widget.onLocateMe?.call();
    final target = widget.pickup ?? widget.presets.firstOrNull;
    final lat = widget.liveTransaction?.currentLat ??
        target?.lat ??
        tagoloanCenterLat;
    final lng = widget.liveTransaction?.currentLng ??
        target?.lng ??
        tagoloanCenterLng;
    setState(() => _currentZoom = 14.5);
    if (_layerMode != _MapLayerMode.vector) {
      _mapController.move(LatLng(lat, lng), _currentZoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? BrandColors.darkBorder
        : const Color(0xFFE2E8F0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: widget.height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? BrandColors.darkSurface : const Color(0xFFE6EFF8),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: borderColor),
        ),
        child: AnimatedBuilder(
          animation: _animController,
          builder: (context, _) {
            final t = _animController.value;
            return Stack(
              children: [
                if (_layerMode == _MapLayerMode.vector)
                  _buildVectorFallback(isDark, t)
                else
                  _buildGoogleTileMap(isDark, t),

                // Top-left live telemetry badge
                Positioned(
                  top: 12,
                  left: 12,
                  right: 136,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: BrandColors.navy.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: BrandColors.emerald,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _trackerLabel(t),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Top-right Google Map / Satellite / Vector switcher
                Positioned(
                  top: 12,
                  right: 12,
                  child: Material(
                    color: (isDark ? BrandColors.darkSurface : Colors.white)
                        .withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(999),
                    elevation: 2,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _cycleLayer,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.layers_rounded,
                              size: 14,
                              color: BrandColors.primary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _layerLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.white : BrandColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Bottom-left route distance/ETA OR legend for Admin multi-transaction view
                if (widget.routeDistanceKm != null ||
                    widget.routeEtaMin != null)
                  Positioned(
                    bottom: 12,
                    left: 12,
                    right: 58,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: (isDark
                                  ? BrandColors.darkSurface
                                  : Colors.white)
                              .withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.route_rounded,
                              size: 15,
                              color: BrandColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${widget.routeDistanceKm?.toStringAsFixed(1) ?? '--'} km · ${widget.routeEtaMin ?? '--'} min',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      isDark ? Colors.white : BrandColors.navy,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (widget.activeTransactions.isNotEmpty)
                  Positioned(
                    bottom: 12,
                    left: 12,
                    right: 58,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: BrandColors.navy.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.directions_car_rounded,
                                  size: 14,
                                  color: BrandColors.emerald,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  '3D Vehicle = Active Trip',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.person_pin_circle_rounded,
                                  size: 14,
                                  color: BrandColors.amber,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Passenger',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Bottom-left Interactive Layer Toggles when Rush layers are supplied
                if (widget.showLayerToggles ||
                    widget.terminals.isNotEmpty ||
                    widget.serviceAreas.isNotEmpty)
                  Positioned(
                    bottom: 12,
                    left: 12,
                    right: 58,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _layerChip(
                            'Rush Terminals',
                            _showRushTerminals,
                            BrandColors.emerald,
                            () => setState(
                              () => _showRushTerminals = !_showRushTerminals,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _layerChip(
                            'Public Terminals',
                            _showPublicTerminals,
                            const Color(0xFF475569),
                            () => setState(
                              () =>
                                  _showPublicTerminals = !_showPublicTerminals,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _layerChip(
                            'Barangays',
                            _showServiceAreas,
                            BrandColors.amber,
                            () => setState(
                              () => _showServiceAreas = !_showServiceAreas,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _layerChip(
                            'Riders',
                            _showRidersLayer,
                            BrandColors.primary,
                            () => setState(
                              () => _showRidersLayer = !_showRidersLayer,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _layerChip(
                            'Security Pins',
                            _showSecurityPins,
                            BrandColors.violet,
                            () => setState(
                              () => _showSecurityPins = !_showSecurityPins,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Bottom-right Zoom & Locate controls
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _mapControlBtn(
                        icon: Icons.add_rounded,
                        tooltip: 'Zoom in',
                        isDark: isDark,
                        onTap: () => _zoomBy(1.0),
                      ),
                      const SizedBox(height: 6),
                      _mapControlBtn(
                        icon: Icons.remove_rounded,
                        tooltip: 'Zoom out',
                        isDark: isDark,
                        onTap: () => _zoomBy(-1.0),
                      ),
                      const SizedBox(height: 6),
                      _mapControlBtn(
                        icon: Icons.my_location_rounded,
                        tooltip: 'Center on Tagoloan',
                        isDark: isDark,
                        onTap: _recenter,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _layerChip(
    String label,
    bool active,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? color.withValues(alpha: 0.92)
              : Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? Colors.white : Colors.white38,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              active ? Icons.visibility_rounded : Icons.visibility_off_rounded,
              size: 11,
              color: Colors.white,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapControlBtn({
    required IconData icon,
    required String tooltip,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: (isDark ? BrandColors.darkSurface : Colors.white).withValues(
        alpha: 0.95,
      ),
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(
              icon,
              size: 18,
              color: isDark ? Colors.white : BrandColors.navy,
            ),
          ),
        ),
      ),
    );
  }

  List<LatLng> _curvedRoute(GeoPoint a, GeoPoint b) {
    const steps = 18;
    final midLat = (a.lat + b.lat) / 2 + 0.0016;
    final midLng = (a.lng + b.lng) / 2 + 0.0014;
    return List<LatLng>.generate(steps + 1, (i) {
      final u = i / steps;
      final inv = 1 - u;
      return LatLng(
        inv * inv * a.lat + 2 * inv * u * midLat + u * u * b.lat,
        inv * inv * a.lng + 2 * inv * u * midLng + u * u * b.lng,
      );
    });
  }

  Widget _buildGoogleTileMap(bool isDark, double t) {
    final pickup = widget.pickup;
    final dest = widget.destination;
    final initialCenter = pickup != null
        ? LatLng(pickup.lat, pickup.lng)
        : const LatLng(tagoloanCenterLat, tagoloanCenterLng);

    final tileUrl = _layerMode == _MapLayerMode.googleSatellite
        ? 'https://mt1.google.com/vt/lyrs=y&x={x}&y={y}&z={z}'
        : 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}';

    final polylines = <Polyline>[];
    final markers = <Marker>[];

    // 1. Single-trip route polyline (Passenger / Rider views)
    final singleRoute = (pickup != null && dest != null)
        ? _curvedRoute(pickup, dest)
        : const <LatLng>[];
    if (singleRoute.length >= 2) {
      polylines.add(
        Polyline(
          points: singleRoute,
          color: BrandColors.primary,
          strokeWidth: 4.5,
        ),
      );
    }

    // Live breadcrumb trail for single trip
    final singleTrail =
        widget.liveTransaction?.trail ?? widget.liveTrailPoints;
    if (singleTrail.length >= 2) {
      polylines.add(
        Polyline(
          points: singleTrail.map((p) => LatLng(p.lat, p.lng)).toList(),
          color: BrandColors.emerald,
          strokeWidth: 4.2,
        ),
      );
    }

    // 2. Multi-transaction routes, passengers, and LIVE 3D RUNNING CARS (Admin Monitoring!)
    final txRiderIds = <String>{};
    for (final tx in widget.activeTransactions) {
      if (tx.riderId != null) txRiderIds.add(tx.riderId!);
      final txRoute = _curvedRoute(tx.pickup, tx.destination);
      polylines.add(
        Polyline(
          points: txRoute,
          color: BrandColors.primary.withValues(alpha: 0.72),
          strokeWidth: 4.0,
        ),
      );
      if (tx.trail.length >= 2) {
        polylines.add(
          Polyline(
            points: tx.trail.map((p) => LatLng(p.lat, p.lng)).toList(),
            color: BrandColors.emerald,
            strokeWidth: 4.5,
          ),
        );
      }

      // Passenger pickup pin (amber/navy person marker)
      markers.add(
        Marker(
          point: LatLng(tx.pickup.lat, tx.pickup.lng),
          width: 155,
          height: 54,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: BrandColors.amber,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 5,
                    ),
                  ],
                ),
                child: Text(
                  'Passenger · ${tx.passengerName.split(' ').first}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: BrandColors.navy,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: BrandColors.navy,
                  shape: BoxShape.circle,
                  border: Border.all(color: BrandColors.amber, width: 2.2),
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );

      // Transaction Destination pin
      markers.add(
        Marker(
          point: LatLng(tx.destination.lat, tx.destination.lng),
          width: 130,
          height: 44,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  tx.destination.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              const Icon(
                Icons.flag_circle_rounded,
                size: 18,
                color: BrandColors.emerald,
              ),
            ],
          ),
        ),
      );

      // 3D RUNNING CAR / MOTORCYCLE MODEL for active rider with passenger!
      if (tx.riderId != null) {
        markers.add(
          Marker(
            point: LatLng(tx.currentLat, tx.currentLng),
            width: 175,
            height: 86,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: BrandColors.navy.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: BrandColors.emerald,
                      width: 1.4,
                    ),
                  ),
                  child: Text(
                    '${(tx.riderName ?? 'Rider').split(' ').first} ↔ ${tx.passengerName.split(' ').first} · ${tx.speedKmh > 0.5 ? '${tx.speedKmh.round()}km/h' : 'Stationary'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Vehicle3DMapModel(
                  vehicleSlug: tx.vehicleSlug,
                  headingDeg: tx.headingDeg,
                  hasPassenger: true,
                  isMoving: tx.speedKmh > 0.5,
                  size: 56,
                  pulsePhase: t,
                ),
              ],
            ),
          ),
        );
      }
    }

    // 3. Preset clickable Tagoloan landmarks
    for (final loc in widget.presets) {
      if (loc.name == pickup?.name || loc.name == dest?.name) continue;
      markers.add(
        Marker(
          point: LatLng(loc.lat, loc.lng),
          width: 26,
          height: 26,
          child: GestureDetector(
            onTap: () => widget.onSelectLocation?.call(loc),
            child: Tooltip(
              message: loc.name,
              child: Center(
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: BrandColors.navy, width: 2),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 3b. Confirmed Barangay Service Coverage Areas (only verified PhilAtlas barangay coordinates)
    if (_showServiceAreas && widget.barangays.isNotEmpty) {
      final areaByBrgy = {
        for (final s in widget.serviceAreas) s.barangayId: s,
      };
      for (final b in widget.barangays) {
        final area = areaByBrgy[b.id];
        final isActive = area?.overallStatus == 'active';
        final isUnavail = area?.overallStatus == 'temporarily_unavailable';
        final badgeColor = isActive
            ? BrandColors.emerald
            : (isUnavail ? BrandColors.rose : BrandColors.amber);
        markers.add(
          Marker(
            point: LatLng(b.lat, b.lng),
            width: 112,
            height: 28,
            child: Tooltip(
              message:
                  'Brgy. ${b.name} (${area?.overallStatus.replaceAll('_', ' ') ?? 'pending confirmation'})',
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                  child: Text(
                    b.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    // 3c. Verified Tagoloan Rush Terminals vs Other Documented Public Terminals
    // Phase 6 accuracy rule: NEVER invent markers for terminals with null/unverified coordinates!
    for (final term in widget.terminals) {
      if (!term.hasVerifiedCoordinates) continue;
      final isRush = term.isVerifiedRushTerminal;
      if (isRush && !_showRushTerminals) continue;
      if (!isRush && !_showPublicTerminals) continue;
      final pinColor = isRush ? BrandColors.emerald : const Color(0xFF475569);
      markers.add(
        Marker(
          point: LatLng(term.lat!, term.lng!),
          width: 132,
          height: 46,
          child: Tooltip(
            message:
                '${term.name} (${term.verificationStatus} · ${term.rushAffiliation})',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: pinColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                  child: Text(
                    isRush ? 'Rush: ${term.name}' : term.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Icon(
                  term.isMotorcycleTerminal
                      ? Icons.two_wheeler_rounded
                      : Icons.directions_bus_rounded,
                  size: 18,
                  color: pinColor,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 3b. Automatic Security Audit Pins (Last Dispatch & Last Passenger Drop-Off per Rider)
    if (_showSecurityPins) {
      for (final r in widget.riders) {
        final riderShort = r.label.split(' ').first;
        final disp = r.lastDispatchPin;
        if (disp != null && disp.lat != 0 && disp.lng != 0) {
          markers.add(
            Marker(
              point: LatLng(disp.lat, disp.lng),
              width: 140,
              height: 46,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: BrandColors.violet.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: Text(
                      'Dispatch · $riderShort',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8.6,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.shield_rounded,
                    size: 16,
                    color: BrandColors.violet,
                  ),
                ],
              ),
            ),
          );
        }
        final drop = r.lastDropoffPin;
        if (drop != null && drop.lat != 0 && drop.lng != 0) {
          markers.add(
            Marker(
              point: LatLng(drop.lat, drop.lng),
              width: 156,
              height: 48,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: BrandColors.emerald.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: Text(
                      drop.passengerName != null &&
                              drop.passengerName!.isNotEmpty
                          ? 'Drop-off · $riderShort → ${drop.passengerName!.split(' ').first}'
                          : 'Last Drop-off · $riderShort',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.where_to_vote_rounded,
                    size: 17,
                    color: BrandColors.emerald,
                  ),
                ],
              ),
            ),
          );
        }
      }
    }

    // 4. Online & Idle Riders (rendered as directional 3D mini vehicles, excluding those already drawn in activeTransactions)
    if (_showRidersLayer) {
      for (final r in widget.riders) {
        if (txRiderIds.contains(r.id)) continue;
        if (widget.liveTransaction != null &&
            widget.liveTransaction!.riderId == r.id) {
          continue;
        }
        final lat = r.lat ?? tagoloanCenterLat;
        final lng = r.lng ?? tagoloanCenterLng;
        final srcTag = r.locationStale
            ? 'STALE'
            : (r.locationSource == 'demo'
                  ? 'DEMO'
                  : (r.locationSource == 'gps' ? 'GPS' : null));
        markers.add(
          Marker(
            point: LatLng(lat, lng),
            width: 126,
            height: 68,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: r.locationStale || r.locationSource == 'demo'
                        ? BrandColors.amber.withValues(alpha: 0.92)
                        : (r.isOnline
                              ? Colors.white.withValues(alpha: 0.95)
                              : const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: r.isOnline && !r.locationStale
                          ? BrandColors.emerald
                          : const Color(0xFF94A3B8),
                      width: 1.4,
                    ),
                  ),
                  child: Text(
                    srcTag != null
                        ? '${r.label.split(' ').first} · $srcTag'
                        : r.label.split(' ').first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9.2,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.navy,
                    ),
                  ),
                ),
                Vehicle3DMapModel(
                  vehicleSlug: r.vehicleSlug ?? 'car',
                  headingDeg: r.headingDeg,
                  hasPassenger: r.inTransaction,
                  isMoving: r.speedKmh > 0.5 && !r.locationStale,
                  size: 42,
                  pulsePhase: t,
                ),
              ],
            ),
          ),
        );
      }
    }

    // 5. Single-trip live 3D vehicle (Passenger / Rider portal)
    if (widget.liveTransaction != null &&
        widget.liveTransaction!.riderId != null) {
      final tx = widget.liveTransaction!;
      markers.add(
        Marker(
          point: LatLng(tx.currentLat, tx.currentLng),
          width: 150,
          height: 82,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: BrandColors.navy,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: BrandColors.emerald),
                ),
                child: Text(
                  '${(tx.riderName ?? 'Rider').split(' ').first} · ${tx.speedKmh > 0.5 ? '${tx.speedKmh.round()} km/h' : 'Stationary'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Vehicle3DMapModel(
                vehicleSlug: tx.vehicleSlug,
                headingDeg: tx.headingDeg,
                hasPassenger: true,
                isMoving: tx.speedKmh > 0.5,
                size: 56,
                pulsePhase: t,
              ),
            ],
          ),
        ),
      );
    }

    // 6. Single-trip Pickup & Destination markers
    if (pickup != null) {
      markers.add(
        Marker(
          point: LatLng(pickup.lat, pickup.lng),
          width: 150,
          height: 52,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: BrandColors.navy,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Pickup · ${pickup.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: BrandColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (dest != null) {
      markers.add(
        Marker(
          point: LatLng(dest.lat, dest.lng),
          width: 150,
          height: 54,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Drop-off · ${dest.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: BrandColors.emerald,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: initialCenter,
        initialZoom: _currentZoom,
        minZoom: 11.5,
        maxZoom: 18.5,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: tileUrl,
          userAgentPackageName: 'com.tagoloan.rides',
          tileBuilder:
              (isDark && _layerMode == _MapLayerMode.googleRoad)
              ? (context, tileWidget, tile) => ColorFiltered(
                  colorFilter: const ColorFilter.matrix(<double>[
                    -0.8, 0, 0, 0, 220, //
                    0, -0.8, 0, 0, 225, //
                    0, 0, -0.75, 0, 235, //
                    0, 0, 0, 1, 0,
                  ]),
                  child: tileWidget,
                )
              : null,
        ),
        if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
        MarkerLayer(markers: markers),
      ],
    );
  }

  Widget _buildVectorFallback(bool isDark, double t) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final pickup = widget.pickup;
        final dest = widget.destination;
        final liveTx = widget.liveTransaction;

        return Stack(
          children: [
            CustomPaint(
              size: Size(w, h),
              painter: _TagoloanVectorPainter(
                isDark: isDark,
                pickup: pickup,
                destination: dest,
                progress: t,
                liveTrailPoints:
                    widget.liveTransaction?.trail ?? widget.liveTrailPoints,
                activeTransactions: widget.activeTransactions,
              ),
            ),

            // Multi-transaction 3D vehicles & passengers in Vector mode
            for (final tx in widget.activeTransactions) ...[
              Positioned(
                left: ((tx.pickup.mapX / 100.0) * w - 12).clamp(4.0, w - 28),
                top: ((tx.pickup.mapY / 100.0) * h - 12).clamp(4.0, h - 28),
                child: Tooltip(
                  message: 'Passenger: ${tx.passengerName}',
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: BrandColors.amber,
                      shape: BoxShape.circle,
                      border: Border.all(color: BrandColors.navy, width: 2),
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      size: 12,
                      color: BrandColors.navy,
                    ),
                  ),
                ),
              ),
              if (tx.riderId != null)
                Positioned(
                  left: ((tx.currentMapX / 100.0) * w - 24).clamp(4.0, w - 52),
                  top: ((tx.currentMapY / 100.0) * h - 24).clamp(4.0, h - 52),
                  child: Vehicle3DMapModel(
                    vehicleSlug: tx.vehicleSlug,
                    headingDeg: tx.headingDeg,
                    hasPassenger: true,
                    isMoving: tx.speedKmh > 0,
                    size: 48,
                    pulsePhase: t,
                  ),
                ),
            ],

            // Preset clickable dots
            for (final loc in widget.presets)
              if (loc.name != pickup?.name && loc.name != dest?.name)
                Positioned(
                  left: (loc.mapX / 100.0) * w - 12,
                  top: (loc.mapY / 100.0) * h - 12,
                  child: GestureDetector(
                    onTap: () => widget.onSelectLocation?.call(loc),
                    child: Tooltip(
                      message: loc.name,
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: Center(
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: BrandColors.navy,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

            // Real-position single-trip vehicle in vector mode (stationary if speed <= 0.5 km/h)
            if (liveTx != null && liveTx.riderId != null)
              Positioned(
                left: ((liveTx.currentMapX / 100.0) * w - 24).clamp(
                  4.0,
                  w - 52,
                ),
                top: ((liveTx.currentMapY / 100.0) * h - 24).clamp(
                  4.0,
                  h - 52,
                ),
                child: Vehicle3DMapModel(
                  vehicleSlug: liveTx.vehicleSlug,
                  headingDeg: liveTx.headingDeg,
                  hasPassenger: true,
                  isMoving: liveTx.speedKmh > 0.5,
                  size: 48,
                  pulsePhase: t,
                ),
              ),

            if (pickup != null)
              Positioned(
                left: ((pickup.mapX / 100.0) * w - 8).clamp(8.0, w - 120),
                top: ((pickup.mapY / 100.0) * h - 8).clamp(8.0, h - 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: BrandColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: BrandColors.navy,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        pickup.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            if (dest != null)
              Positioned(
                left: ((dest.mapX / 100.0) * w - 8).clamp(8.0, w - 120),
                top: ((dest.mapY / 100.0) * h - 8).clamp(8.0, h - 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: BrandColors.emerald,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.flag_rounded,
                        size: 9,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        dest.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TagoloanVectorPainter extends CustomPainter {
  _TagoloanVectorPainter({
    required this.isDark,
    required this.pickup,
    required this.destination,
    required this.progress,
    required this.liveTrailPoints,
    required this.activeTransactions,
  });

  final bool isDark;
  final GeoPoint? pickup;
  final GeoPoint? destination;
  final double progress;
  final List<({double lat, double lng, double mapX, double mapY})>
  liveTrailPoints;
  final List<LiveTransactionSnapshot> activeTransactions;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 100.0;
    final sy = size.height / 100.0;

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = isDark ? const Color(0xFF0F172A) : const Color(0xFFEEF3F9),
    );

    final bay = Path()
      ..moveTo(0, 0)
      ..lineTo(34 * sx, 0)
      ..quadraticBezierTo(25 * sx, 18 * sy, 16 * sx, 32 * sy)
      ..quadraticBezierTo(11 * sx, 48 * sy, 6 * sx, 70 * sy)
      ..lineTo(0, 70 * sy)
      ..close();
    canvas.drawPath(
      bay,
      Paint()
        ..color = isDark
            ? const Color(0xFF0C4A6E).withValues(alpha: 0.65)
            : const Color(0xFFCFE7FA),
    );

    final river = Path()
      ..moveTo(100 * sx, 72 * sy)
      ..quadraticBezierTo(70 * sx, 64 * sy, 46 * sx, 56 * sy)
      ..quadraticBezierTo(28 * sx, 50 * sy, 14 * sx, 40 * sy);
    canvas.drawPath(
      river,
      Paint()
        ..color = const Color(0xFF93C5FD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );

    final highway = Path()
      ..moveTo(24 * sx, 100 * sy)
      ..lineTo(26 * sx, 78 * sy)
      ..quadraticBezierTo(28 * sx, 56 * sy, 34 * sx, 38 * sy)
      ..lineTo(46 * sx, 0);
    canvas.drawPath(
      highway,
      Paint()
        ..color = isDark ? const Color(0xFF334155) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );

    final corridor = Path()
      ..moveTo(25 * sx, 46 * sy)
      ..quadraticBezierTo(55 * sx, 46 * sy, 88 * sx, 52 * sy);
    canvas.drawPath(
      corridor,
      Paint()
        ..color = isDark ? const Color(0xFF334155) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );

    // Multi-transaction routes
    for (final tx in activeTransactions) {
      final p = MapPoint2D(tx.pickup.mapX, tx.pickup.mapY);
      final d = MapPoint2D(tx.destination.mapX, tx.destination.mapY);
      final ctrl = getRouteControlPoint(p, d);
      final txPath = Path()
        ..moveTo(p.x * sx, p.y * sy)
        ..quadraticBezierTo(ctrl.x * sx, ctrl.y * sy, d.x * sx, d.y * sy);
      canvas.drawPath(
        txPath,
        Paint()
          ..color = BrandColors.primary.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );
    }

    if (pickup != null && destination != null) {
      final p = MapPoint2D(pickup!.mapX, pickup!.mapY);
      final d = MapPoint2D(destination!.mapX, destination!.mapY);
      final ctrl = getRouteControlPoint(p, d);

      final routePath = Path()
        ..moveTo(p.x * sx, p.y * sy)
        ..quadraticBezierTo(ctrl.x * sx, ctrl.y * sy, d.x * sx, d.y * sy);
      canvas.drawPath(
        routePath,
        Paint()
          ..color = BrandColors.primary.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );

      final trail = buildRouteTrailPoints(p, d, progress, steps: 24);
      if (trail.length >= 2) {
        final activePath = Path()..moveTo(trail.first.x * sx, trail.first.y * sy);
        for (int i = 1; i < trail.length; i++) {
          activePath.lineTo(trail[i].x * sx, trail[i].y * sy);
        }
        canvas.drawPath(
          activePath,
          Paint()
            ..color = BrandColors.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    if (liveTrailPoints.length >= 2) {
      final wsPath = Path()
        ..moveTo(
          liveTrailPoints.first.mapX * sx,
          liveTrailPoints.first.mapY * sy,
        );
      for (int i = 1; i < liveTrailPoints.length; i++) {
        wsPath.lineTo(
          liveTrailPoints[i].mapX * sx,
          liveTrailPoints[i].mapY * sy,
        );
      }
      canvas.drawPath(
        wsPath,
        Paint()
          ..color = BrandColors.emerald
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TagoloanVectorPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.isDark != isDark ||
      oldDelegate.pickup != pickup ||
      oldDelegate.destination != destination ||
      oldDelegate.liveTrailPoints.length != liveTrailPoints.length ||
      oldDelegate.activeTransactions.length !=
          activeTransactions.length;
}
