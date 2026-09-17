import 'package:vanguard_mobile/data/model/announcement/announcement.dart';

/// Source of active announcements / notifications.
///
/// [AnnouncementService] talks to the Vanguard API; `MockAnnouncementService`
/// returns deterministic offline data. Chosen by [AppDataMode] in `main.dart`.
abstract interface class IAnnouncementService {
  Future<List<Announcement>> fetchActive();
}
