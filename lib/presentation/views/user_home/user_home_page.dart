import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';

import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
import 'package:vanguard_mobile/domain/weather/weather_cubit.dart';
import 'package:vanguard_mobile/presentation/layout/user_home/panic_overlay.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_greeting_header.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/home/proximity_warning_banner.dart';
import 'package:vanguard_mobile/presentation/widgets/home/quick_actions_row.dart';
import 'package:vanguard_mobile/presentation/widgets/home/safety_tips_carousel.dart';
import 'package:vanguard_mobile/presentation/widgets/home/sos_action_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/home/sos_hero_card.dart';
import 'package:vanguard_mobile/presentation/widgets/home/trending_incidents_section.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const double _pagePadding = 16;

  /// Last known device position, reused for the proximity warning banner.
  Position? _userPosition;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadIncidents());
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

    return Scaffold(
      backgroundColor: palette.background,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 12, bottom: 110),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      _pagePadding,
                      0,
                      _pagePadding,
                      0,
                    ),
                    child: HomeGreetingHeader(),
                  ),
                  // Temporary cartoon "be careful" nudge when near an incident.
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: ProximityWarningBanner(position: _userPosition),
                  ),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _pagePadding,
                    ),
                    child: SosHeroCard(
                      onActivate: () => showSosActionSheet(context),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: _pagePadding),
                    child: _SectionTitle('Quick Actions'),
                  ),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: _pagePadding),
                    child: QuickActionsRow(),
                  ),
                  const SizedBox(height: 26),
                  const SafetyTipsCarousel(pagePadding: _pagePadding),
                  const SizedBox(height: 26),
                  TrendingIncidentsSection(
                    pagePadding: _pagePadding,
                    userPosition: _userPosition,
                  ),
                ],
              ),
            ),
          ),
          if (panicMode) const PanicOverlay(),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: HomePalette.of(context).ink,
      ),
    );
  }
}
