import 'package:vanguard_mobile/data/model/announcement/announcement.dart';
import 'package:vanguard_mobile/data/service/interface/announcement/i_announcement_service.dart';

/// Offline, deterministic mock for [IAnnouncementService].
///
/// Feeds the notification bell/list with believable active announcements until
/// the Vanguard API's `/announcements` endpoint is available. Swap for
/// [AnnouncementService] via `APP_DATA_MODE=api`.
class MockAnnouncementService implements IAnnouncementService {
  @override
  Future<List<Announcement>> fetchActive() async {
    await Future.delayed(const Duration(milliseconds: 500));
    final now = DateTime.now();
    return [
      Announcement(
        id: 'a1',
        title: 'Flood warning — Selangor',
        category: 'Warning',
        severity: 'High',
        content:
            'Continuous heavy rain expected across the Klang Valley through '
            'this evening. Avoid low-lying roads and monitor water levels.',
        timestamp: now.subtract(const Duration(minutes: 25)),
        active: true,
      ),
      Announcement(
        id: 'a2',
        title: 'Evacuation centre opened',
        category: 'Advisory',
        severity: 'Medium',
        content:
            'A Pusat Pemindahan Sementara (PPS) has opened at Dewan Serbaguna '
            'nearby. Space and basic supplies are available.',
        timestamp: now.subtract(const Duration(hours: 2)),
        active: true,
      ),
      Announcement(
        id: 'a3',
        title: 'All clear — landslide risk eased',
        category: 'Update',
        severity: 'Low',
        content:
            'Earlier landslide advisory for hillside areas has been lifted '
            'following an assessment by the authorities.',
        timestamp: now.subtract(const Duration(hours: 6)),
        active: true,
      ),
    ];
  }
}
