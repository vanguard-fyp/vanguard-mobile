import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/announcement/announcement.dart';
import 'package:vanguard_mobile/data/service/interface/announcement/i_announcement_service.dart';

class AnnouncementState {
  const AnnouncementState({
    this.announcements = const [],
    this.isLoading = false,
    this.error,
    this.readIds = const {},
    this.dismissedIds = const {},
  });

  final List<Announcement> announcements;
  final bool isLoading;
  final String? error;

  /// Read / deleted on this device (announcements are shared, so these are
  /// remembered locally rather than changed on the server).
  final Set<String> readIds;
  final Set<String> dismissedIds;

  /// Announcements the user has not deleted, newest first.
  List<Announcement> get visible =>
      announcements.where((a) => !dismissedIds.contains(a.id)).toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

  int get unreadCount => visible.where((a) => !readIds.contains(a.id)).length;

  bool isRead(Announcement a) => readIds.contains(a.id);

  AnnouncementState copyWith({
    List<Announcement>? announcements,
    bool? isLoading,
    String? error,
    Set<String>? readIds,
    Set<String>? dismissedIds,
  }) {
    return AnnouncementState(
      announcements: announcements ?? this.announcements,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      readIds: readIds ?? this.readIds,
      dismissedIds: dismissedIds ?? this.dismissedIds,
    );
  }
}

class AnnouncementCubit extends Cubit<AnnouncementState> {
  AnnouncementCubit(this._service) : super(const AnnouncementState());

  final IAnnouncementService _service;

  static const _readKey = 'announcements_read_ids';
  static const _dismissedKey = 'announcements_dismissed_ids';

  Future<void> loadAnnouncements() async {
    emit(state.copyWith(isLoading: true, error: null));
    Set<String> read = state.readIds, dismissed = state.dismissedIds;
    try {
      final prefs = await SharedPreferences.getInstance();
      read = (prefs.getStringList(_readKey) ?? const []).toSet();
      dismissed = (prefs.getStringList(_dismissedKey) ?? const []).toSet();
    } catch (_) {
      // Preferences unavailable: everything simply shows as unread.
    }
    try {
      final list = await _service.fetchActive();
      emit(
        state.copyWith(
          announcements: list,
          isLoading: false,
          readIds: read,
          dismissedIds: dismissed,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          isLoading: false,
          error: e.toString(),
          readIds: read,
          dismissedIds: dismissed,
        ),
      );
    }
  }

  Future<void> markRead(String id, {bool read = true}) async {
    final ids = {...state.readIds};
    read ? ids.add(id) : ids.remove(id);
    emit(state.copyWith(readIds: ids));
    await _save(_readKey, ids);
  }

  Future<void> markAllRead() async {
    final ids = {...state.readIds, for (final a in state.visible) a.id};
    emit(state.copyWith(readIds: ids));
    await _save(_readKey, ids);
  }

  Future<void> dismiss(String id) async {
    final ids = {...state.dismissedIds, id};
    emit(state.copyWith(dismissedIds: ids));
    await _save(_dismissedKey, ids);
  }

  /// Undo for [dismiss].
  Future<void> restore(String id) async {
    final ids = {...state.dismissedIds}..remove(id);
    emit(state.copyWith(dismissedIds: ids));
    await _save(_dismissedKey, ids);
  }

  Future<void> _save(String key, Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, ids.toList());
    } catch (_) {}
  }
}
