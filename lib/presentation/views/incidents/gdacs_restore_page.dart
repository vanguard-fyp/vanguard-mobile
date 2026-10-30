import 'package:flutter/material.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/service/incidents/gdacs_service.dart';
import 'package:vanguard_mobile/presentation/views/incidents/gdacs_detail_page.dart';
import 'package:vanguard_mobile/presentation/views/navigation_unavailable_page.dart';

class GdacsRestorePage extends StatefulWidget {
  const GdacsRestorePage({super.key, required this.eventId});
  final String eventId;

  @override
  State<GdacsRestorePage> createState() => _GdacsRestorePageState();
}

class _GdacsRestorePageState extends State<GdacsRestorePage> {
  late Future<GdacsEvent?> _event;

  @override
  void initState() {
    super.initState();
    _event = _restore();
  }

  @override
  void didUpdateWidget(covariant GdacsRestorePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.eventId != widget.eventId) _event = _restore();
  }

  Future<GdacsEvent?> _restore() async {
    final requestedId = widget.eventId;
    final events = await GdacsService().fetchGlobalAlerts();
    for (final event in events) {
      if (event.eventId == requestedId) return event;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<GdacsEvent?>(
    future: _event,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final event = snapshot.data;
      if (event != null) return GdacsDetailPage(event: event);
      return const NavigationUnavailablePage(
        message: 'This global alert could not be restored. Open the incident list to try again.',
        returnPath: '/search',
        actionLabel: 'Open incidents',
      );
    },
  );
}
