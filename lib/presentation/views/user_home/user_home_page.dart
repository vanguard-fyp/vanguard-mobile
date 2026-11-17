import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';

import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
import 'package:vanguard_mobile/core/sos_shortcut.dart';
import 'package:vanguard_mobile/data/model/home/weather.dart';
import 'package:vanguard_mobile/domain/weather/weather_cubit.dart';
import 'package:vanguard_mobile/presentation/layout/user_home/panic_overlay.dart';
import 'package:vanguard_mobile/presentation/widgets/home/flood_sensor_card.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_greeting_header.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_header_scene.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/home/proximity_warning_banner.dart';
import 'package:vanguard_mobile/presentation/widgets/home/quick_actions_row.dart';
import 'package:vanguard_mobile/presentation/widgets/home/safety_tips_carousel.dart';
import 'package:vanguard_mobile/presentation/widgets/home/sos_action_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/home/sos_hero_card.dart';
import 'package:vanguard_mobile/presentation/widgets/home/sos_relay_status_card.dart';
import 'package:vanguard_mobile/presentation/widgets/home/trending_incidents_section.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const double _pagePadding = 20;

  Position? _userPosition;

  @override
  void initState() {
    super.initState();
    SosShortcut.requested.addListener(_onShortcut);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onShortcut();
      _loadIncidents();
    });
  }

  @override
  void dispose() {
    SosShortcut.requested.removeListener(_onShortcut);
    super.dispose();
  }

  void _startSos() {
    HapticFeedback.heavyImpact();
    context.read<HomeCubit>().setPanicMode(true);
  }

  /// "Send SOS" chosen from the app icon: start the same countdown.
  void _onShortcut() {
    if (mounted && SosShortcut.take()) _startSos();
  }

  Future<void> _loadIncidents() async {
    Position? pos;
    try {
      pos =
          await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              timeLimit: Duration(seconds: 8),
            ),
          );
    } catch (_) {
      pos = null;
    }
    if (!mounted) return;
    if (pos != null && pos != _userPosition) {
      setState(() => _userPosition = pos);
    }
    await context.read<IncidentFeedCubit>().loadFeed(pos);
  }

  Future<void> _refresh() async {
    context.read<LocationCubit>().load();
    await Future.wait([
      context.read<WeatherCubit>().loadNearby(),
      _loadIncidents(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final panicMode = context.select<HomeCubit, bool>((c) => c.state.panicMode);
    final palette = HomePalette.of(context);
    final topInset = MediaQuery.paddingOf(context).top;
    // the first entry is the user's own place
    final weather = context.select<WeatherCubit, WeatherInfo?>(
      (c) => c.state.data?.firstOrNull,
    );

    return Scaffold(
      backgroundColor: palette.background,
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 110),
              children: [
                Stack(
                  children: [
                    HomeHeaderScene(height: topInset + 155, weather: weather),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        _pagePadding,
                        topInset + 14,
                        _pagePadding,
                        0,
                      ),
                      child: Column(
                        children: [
                          const HomeGreetingHeader(),
                          const SizedBox(height: 45),
                          SosHeroCard(
                            onActivate: _startSos,
                            onOptions: () => showSosActionSheet(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SosRelayStatusCard(
                  padding: EdgeInsets.fromLTRB(
                    _pagePadding,
                    16,
                    _pagePadding,
                    0,
                  ),
                ),
                ProximityWarningBanner(position: _userPosition),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: _pagePadding),
                  child: QuickActionsRow(),
                ),
                const SizedBox(height: 16),
                const FloodSensorCard(pagePadding: _pagePadding),
                const SafetyTipsCarousel(pagePadding: _pagePadding),
                const SizedBox(height: 24),
                TrendingIncidentsSection(
                  pagePadding: _pagePadding,
                  userPosition: _userPosition,
                ),
              ],
            ),
          ),
          if (panicMode) const PanicOverlay(),
        ],
      ),
    );
  }
}
