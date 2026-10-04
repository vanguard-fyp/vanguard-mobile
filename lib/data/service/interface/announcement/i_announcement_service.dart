import 'package:vanguard_mobile/data/model/announcement/announcement.dart';

/// Source of active announcements / notifications.
///
/// Implemented by [AnnouncementService] (Vanguard API).
abstract interface class IAnnouncementService {
  Future<List<Announcement>> fetchActive();
}
