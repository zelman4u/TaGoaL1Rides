import 'dart:async';

import 'package:flutter/material.dart';

import '../../../data/models/models.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/realtime_service.dart';
import '../theme/app_theme.dart';
import '../theme/responsive.dart';

/// All-time live Tagoloan weather banner with tailored Rain, Sunny, and Midnight
/// advisories for both Passengers and Riders. Automatically updates via WebSocket
/// (`weather:updated`) and periodic refresh.
class WeatherLiveBanner extends StatefulWidget {
  const WeatherLiveBanner({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.role, // 'passenger' | 'rider'
    this.initialWeather,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final String role;
  final WeatherUpdate? initialWeather;

  @override
  State<WeatherLiveBanner> createState() => _WeatherLiveBannerState();
}

class _WeatherLiveBannerState extends State<WeatherLiveBanner> {
  WeatherUpdate? _weather;
  bool _refreshing = false;
  StreamSubscription<WsEvent>? _wsSub;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _weather = widget.initialWeather;
    if (_weather == null) {
      _load(force: false);
    }
    _wsSub = widget.wsEvents.listen((ev) {
      if (ev.type == 'weather:updated' && ev.payload is Map<String, dynamic>) {
        if (!mounted) return;
        setState(() {
          _weather = WeatherUpdate.fromJson(ev.payload as Map<String, dynamic>);
        });
      }
    });
    _pollTimer = Timer.periodic(const Duration(minutes: 3), (_) {
      _load(force: false);
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({required bool force}) async {
    if (_refreshing) return;
    if (mounted) setState(() => _refreshing = true);
    try {
      final latest = await widget.api.getCurrentWeather(refresh: force);
      if (mounted) setState(() => _weather = latest);
    } catch (_) {
      // Keep last known weather gracefully when offline
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  ({List<Color> colors, IconData icon, String badge}) _themeFor(
    WeatherUpdate w,
  ) {
    switch (w.condition) {
      case 'rainy_midnight':
        return (
          colors: const [Color(0xFF0F172A), Color(0xFF1E3A5F)],
          icon: Icons.thunderstorm_rounded,
          badge: 'RAINY MIDNIGHT',
        );
      case 'clear_midnight':
        return (
          colors: const [Color(0xFF1E1B4B), Color(0xFF312E81)],
          icon: Icons.nightlight_round,
          badge: 'MIDNIGHT',
        );
      case 'stormy':
        return (
          colors: const [Color(0xFF1E293B), Color(0xFF0F766E)],
          icon: Icons.thunderstorm_rounded,
          badge: 'STORM ALERT',
        );
      case 'rainy':
        return (
          colors: const [Color(0xFF0C4A6E), Color(0xFF0284C7)],
          icon: Icons.water_drop_rounded,
          badge: 'RAINING',
        );
      case 'sunny':
        return (
          colors: const [Color(0xFFD97706), Color(0xFFF59E0B)],
          icon: Icons.wb_sunny_rounded,
          badge: 'SUNNY',
        );
      case 'clear_night':
        return (
          colors: const [Color(0xFF1E293B), Color(0xFF334155)],
          icon: Icons.nights_stay_rounded,
          badge: 'EVENING',
        );
      default:
        return (
          colors: const [Color(0xFF334155), Color(0xFF475569)],
          icon: Icons.cloud_rounded,
          badge: 'CLOUDY',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = _weather;
    if (w == null) {
      return const SizedBox.shrink();
    }
    final visual = _themeFor(w);
    final compact = AppResponsive.isCompactPhone(context);
    final tip = widget.role == 'rider' ? w.riderTip : w.passengerTip;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: visual.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: visual.colors.first.withValues(alpha: 0.24),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: compact ? 36 : 42,
                height: compact ? 36 : 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  visual.icon,
                  color: Colors.white,
                  size: compact ? 20 : 23,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'LIVE · ${visual.badge}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Text(
                          w.location,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      w.headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displayStyle(
                        fontSize: compact ? 13.5 : 15,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${w.temperatureC.toStringAsFixed(0)}°C',
                    style: AppTheme.monoStyle(
                      fontSize: compact ? 17 : 20,
                      color: Colors.white,
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: _refreshing ? null : () => _load(force: true),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.refresh_rounded,
                            size: 13,
                            color: _refreshing ? Colors.white38 : Colors.white70,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${w.humidityPct}%',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  w.advisoryMessage,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (tip.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${widget.role == 'rider' ? 'Rider Tip' : 'Tip'}: $tip',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
