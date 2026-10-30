import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/incidents/pending_report_store.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/incidents/incident_reporter_cubit.dart';

class PendingReportsState {
  const PendingReportsState({
    this.pending = 0,
    this.sending = false,
    this.sent,
    this.notice,
    this.eventId = 0,
  });

  /// Reports waiting on the phone.
  final int pending;
  final bool sending;

  /// The report the backend just accepted (for My Reports and the snackbar).
  final LocalIncident? sent;

  /// A one-off message for the user (sent / already reported).
  final String? notice;

  /// Bumped with every [notice] so listeners fire once per event.
  final int eventId;
}

/// Sends hazard reports and help requests that were saved offline, automatically: at app start,
/// when the app returns to the foreground and whenever the connection
/// changes. Each report keeps the `occurred_at` (Malaysia time) of when it
/// was made, not when it finally went out.
class PendingReportsCubit extends Cubit<PendingReportsState>
    with WidgetsBindingObserver {
  PendingReportsCubit(
    this._incidents,
    this._media, {
    PendingReportStore? store,
    Connectivity? connectivity,
  }) : _store = store ?? PendingReportStore(),
       _connectivity = connectivity ?? Connectivity(),
       super(const PendingReportsState()) {
    WidgetsBinding.instance.addObserver(this);
    _netSub = _connectivity.onConnectivityChanged.listen((_) => flush());
  }

  final IncidentService _incidents;
  final MediaUploadService _media;
  final PendingReportStore _store;
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  bool _flushing = false;

  PendingReportStore get store => _store;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) flush();
  }

  /// Re-reads the queue size (after a report was queued) and tries to send.
  Future<void> refresh() async {
    final pending = (await _store.load()).length;
    if (!isClosed) _emit(pending: pending);
    await flush();
  }

  Future<void> flush() async {
    if (_flushing || isClosed) return;
    _flushing = true;
    try {
      var queue = await _store.load();
      if (queue.isEmpty || !await _online()) {
        _emit(pending: queue.length);
        return;
      }
      _emit(pending: queue.length, sending: true);
      for (final report in queue) {
        try {
          final urls = <String>[
            for (final path in report.mediaPaths)
              if (await File(path).exists())
                await _media.uploadFile(XFile(path)),
          ];
          if (report.isAssistance) {
            final receipt = await _incidents.createAssistanceRequest({
              ...report.payload,
              'media_urls': urls,
            });
            await _store.remove(report.id);
            queue = await _store.load();
            _emit(
              pending: queue.length,
              sending: queue.isNotEmpty,
              notice:
                  'Your saved help request was sent — #${receipt.reference}.',
            );
            continue;
          }
          final created = await _incidents.createIncident({
            ...report.payload,
            'media_urls': urls,
          });
          await IncidentReporterCubit.rememberSubmitted(created);
          await _store.remove(report.id);
          queue = await _store.load();
          _emit(
            pending: queue.length,
            sending: queue.isNotEmpty,
            sent: created,
            notice: 'Your saved report was sent — #${created.displayId}.',
          );
        } on DuplicateReportException catch (e) {
          // Someone (or this citizen, from another device) already reported
          // it while we were offline: nothing left to send.
          await _store.remove(report.id);
          queue = await _store.load();
          _emit(
            pending: queue.length,
            sending: queue.isNotEmpty,
            notice: 'Your saved report was not needed: ${e.message}',
          );
        } catch (e) {
          // Connection dropped again (or a server error): keep it and every
          // later report for the next attempt, in order.
          debugPrint('PendingReportsCubit: send failed, keeping: $e');
          break;
        }
      }
      _emit(pending: (await _store.load()).length);
    } finally {
      _flushing = false;
    }
  }

  Future<bool> _online() async {
    try {
      final net = await _connectivity.checkConnectivity();
      return !(net.isEmpty ||
          (net.length == 1 && net.first == ConnectivityResult.none));
    } catch (_) {
      return true;
    }
  }

  void _emit({
    required int pending,
    bool sending = false,
    LocalIncident? sent,
    String? notice,
  }) {
    if (isClosed) return;
    emit(
      PendingReportsState(
        pending: pending,
        sending: sending,
        sent: sent,
        notice: notice,
        eventId: notice == null ? state.eventId : state.eventId + 1,
      ),
    );
  }

  /// Whether [e] means "no connection" rather than a rejected report.
  static bool isNetworkError(Object e) {
    if (e is SocketException ||
        e is TimeoutException ||
        e is http.ClientException ||
        e is HandshakeException) {
      return true;
    }
    final s = e.toString();
    return s.contains('SocketException') ||
        s.contains('ClientException') ||
        s.contains('Failed host lookup') ||
        s.contains('TimeoutException') ||
        s.contains('Network is unreachable');
  }

  @override
  Future<void> close() async {
    WidgetsBinding.instance.removeObserver(this);
    await _netSub?.cancel();
    return super.close();
  }
}
