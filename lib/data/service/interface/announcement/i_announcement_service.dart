import 'package:vanguard_mobile/data/model/announcement/announcement.dart';

/// Source of active announcements / notifications.
///
/// Implemented by [AnnouncementService] (Vanguard API).
abstract interface class IAnnouncementService {
  Future<List<Announcement>> fetchActive();

  /// AI early warnings sent to this device's area (advisory, not orders).
  /// Empty when the device has no push token or no stored area.
  Future<List<Announcement>> fetchWarnings(String? deviceToken);

  /// Emits whenever announcements change on the server (Supabase Realtime).
  Stream<void> watchChanges();
}
