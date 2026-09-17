import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';

sealed class IncidentFeedItem {
  const IncidentFeedItem({required this.compositeScore});
  final double compositeScore;
}

final class LocalFeedItem extends IncidentFeedItem {
  const LocalFeedItem({
    required this.incident,
    required super.compositeScore,
  });
  final LocalIncident incident;
}

final class GlobalFeedItem extends IncidentFeedItem {
  const GlobalFeedItem({
    required this.event,
    required super.compositeScore,
  });
  final GdacsEvent event;
}
