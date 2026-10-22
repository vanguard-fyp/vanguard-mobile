import 'dart:async';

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
  /// [deviceToken] gives this device's push token, used to also list the AI
  /// early warnings sent to its area. [pushes] fires when a push arrives
  /// while the app is open.
  AnnouncementCubit(
    this._service, {
    String? Function()? deviceToken,
    Stream<void>? pushes,
  }) : _tokenOf = deviceToken,
       super(const AnnouncementState()) {
    _subscriptions.add(_service.watchChanges().listen((_) => _refreshSoon()));
    if (pushes != null) {
      _subscriptions.add(pushes.listen((_) => _refreshSoon()));
    }
  }

  final IAnnouncementService _service;
  final String? Function()? _tokenOf;
  final List<StreamSubscription<void>> _subscriptions = [];
  Timer? _debounce;

  static const _readKey = 'announcements_read_ids';
  static const _dismissedKey = 'announcements_dismissed_ids';

  /// Several changes in a row (e.g. an edit then a re-send) reload once.
  void _refreshSoon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), () {
      if (!isClosed) loadAnnouncements(silent: true);
    });
  }

  Future<List<Announcement>> _warnings() async {
    try {
      return await _service.fetchWarnings(_tokenOf?.call());
    } catch (_) {
      return const []; // Warnings are extra; announcements still show.
    }
  }

  @override
  Future<void> close() async {
    _debounce?.cancel();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }

  /// [silent] reloads without the loading spinner (live updates).
  Future<void> loadAnnouncements({bool silent = false}) async {
    if (!silent) emit(state.copyWith(isLoading: true, error: null));
    Set<String> read = state.readIds, dismissed = state.dismissedIds;
    try {
      final prefs = await SharedPreferences.getInstance();
      read = (prefs.getStringList(_readKey) ?? const []).toSet();
      dismissed = (prefs.getStringList(_dismissedKey) ?? const []).toSet();
    } catch (_) {
      // Preferences unavailable: everything simply shows as unread.
    }
    try {
      final results = await Future.wait([_service.fetchActive(), _warnings()]);
      if (isClosed) return;
      emit(
        state.copyWith(
          announcements: [...results[0], ...results[1]],
          isLoading: false,
          readIds: read,
          dismissedIds: dismissed,
        ),
      );
    } catch (e) {
      if (isClosed) return;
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
