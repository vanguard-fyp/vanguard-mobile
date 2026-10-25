import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';

class MyReportsState {
  const MyReportsState({
    this.reports = const [],
    this.isLoading = false,
    this.error,
    this.polledReport,
  });

  final List<LocalIncident> reports;
  final bool isLoading;
  final String? error;
  final LocalIncident? polledReport;

  MyReportsState copyWith({
    List<LocalIncident>? reports,
    bool? isLoading,
    String? error,
    LocalIncident? polledReport,
  }) {
    return MyReportsState(
      reports: reports ?? this.reports,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      polledReport: polledReport ?? this.polledReport,
    );
  }
}

class MyReportsCubit extends Cubit<MyReportsState> {
  MyReportsCubit(this._service, this._notificationsPlugin)
    : super(const MyReportsState());

  final IncidentService _service;
  final FlutterLocalNotificationsPlugin _notificationsPlugin;
  Timer? _pollingTimer;
  String? _polledId;
  String? _lastKnownStatus;

  static const _androidDetails = AndroidNotificationDetails(
    'incident_updates',
    'Incident Updates',
    channelDescription: 'Status updates for your submitted incident reports.',
    importance: Importance.high,
    priority: Priority.high,
    icon: '@drawable/ic_stat_vanguard',
    color: Color(0xFF1565D8),
    largeIcon: DrawableResourceAndroidBitmap('ic_notification_large'),
  );

  static const _notificationDetails = NotificationDetails(
    android: _androidDetails,
  );

  Future<void> loadMyReports(String reporterContact) async {
    // Refresh quietly when there is already something to show, so a freshly
    // submitted report never flickers behind a loading state.
    emit(state.copyWith(isLoading: state.reports.isEmpty, error: null));
    try {
      final all = await _service.fetchAll();
      final prefs = await SharedPreferences.getInstance();
      final myReportIds = prefs.getStringList('my_report_ids') ?? <String>[];

      final mine = all.where((i) {
        if (myReportIds.contains(i.id)) return true;
        if (reporterContact.isNotEmpty &&
            reporterContact != 'anonymous' &&
            i.reporterContact == reporterContact) {
          return true;
        }
        if (i.id.startsWith('inc-citizen-')) return true;
        return false;
      }).toList();

      // Keep reports this device just submitted that the server list does
      // not include yet (e.g. still being processed), newest first.
      final fetchedIds = {for (final r in mine) r.id};
      final pending = state.reports.where(
        (r) => myReportIds.contains(r.id) && !fetchedIds.contains(r.id),
      );
      final merged = [...pending, ...mine]
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

      emit(state.copyWith(reports: merged, isLoading: false));
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  /// Immediately prepends a newly submitted report for instant UI feedback.
  void addReport(LocalIncident incident) {
    final updated = [
      incident,
      ...state.reports.where((r) => r.id != incident.id),
    ];
    emit(state.copyWith(reports: updated));
  }

  /// Begins polling [incidentId] every 30 seconds.
  /// Stops automatically when this cubit is closed.
  void startPolling(String incidentId) {
    _polledId = incidentId;
    _lastKnownStatus = null;
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (_) => _poll());
  }

  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _polledId = null;
    _lastKnownStatus = null;
  }

  Future<void> _poll() async {
    if (_polledId == null) return;
    try {
      final updated = await _service.fetchById(_polledId!);
      final prev = _lastKnownStatus;
      _lastKnownStatus = updated.status;

      if (prev != null && prev != updated.status) {
        if (updated.status == 'Responding') _notifyResponding();
        if (updated.status == 'Resolved') _notifyResolved();
      }
      emit(state.copyWith(polledReport: updated));
    } catch (_) {
      // Silent poll failure — retain last known state
    }
  }

  void _notifyResponding() => _notificationsPlugin.show(
    id: 1,
    title: 'Help is on the way',
    body: 'A rescue team has been assigned to your request.',
    notificationDetails: _notificationDetails,
  );

  void _notifyResolved() => _notificationsPlugin.show(
    id: 2,
    title: 'Incident Resolved',
    body: 'Your incident report has been marked as resolved.',
    notificationDetails: _notificationDetails,
  );

  @override
  Future<void> close() {
    _pollingTimer?.cancel(); // invariant: timer always cancelled on close
    return super.close();
  }
}
