import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import 'package:vanguard_mobile/core/utils/myr_time.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/incidents/pending_report_store.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/incidents/pending_reports_cubit.dart';

/// State for the citizen emergency assistance request flow (Rescue / Medical).
class EmergencyRequestState {
  const EmergencyRequestState({
    this.requestType = 'Rescue',
    this.disasterType,
    this.description = '',
    this.lat,
    this.lng,
    this.locationName = '',
    this.peopleAffected = 1,
    this.mediaFiles = const [],
    this.isUploading = false,
    this.isSubmitting = false,
    this.submittedReference,
    this.submittedUnlinked = false,
    this.queued = false,
    this.error,
    this.isDirty = false,
  });

  /// 'Rescue' | 'Medical Assistance' | 'Other'.
  final String requestType;
  final String? disasterType;
  final String description;
  final double? lat;
  final double? lng;
  final String locationName;
  final int peopleAffected;
  final List<XFile> mediaFiles;
  final bool isUploading;
  final bool isSubmitting;

  /// Public reference (SOS-YYYY-NNN) once submitted.
  final String? submittedReference;

  /// Sent, but not linked to the account (sign-in could not be verified).
  final bool submittedUnlinked;

  /// No connection: saved on the phone, sent automatically once back online.
  final bool queued;
  final String? error;
  final bool isDirty;

  bool get isValid =>
      description.trim().isNotEmpty &&
      (lat != null &&
          lng != null &&
          lat!.isFinite &&
          lng!.isFinite &&
          lat! >= -90 &&
          lat! <= 90 &&
          lng! >= -180 &&
          lng! <= 180);

  EmergencyRequestState copyWith({
    String? requestType,
    String? disasterType,
    String? description,
    double? lat,
    double? lng,
    String? locationName,
    int? peopleAffected,
    List<XFile>? mediaFiles,
    bool? isUploading,
    bool? isSubmitting,
    String? submittedReference,
    bool? submittedUnlinked,
    bool? queued,
    String? error,
    bool? isDirty,
    bool clearCoordinates = false,
  }) {
    return EmergencyRequestState(
      requestType: requestType ?? this.requestType,
      disasterType: disasterType ?? this.disasterType,
      description: description ?? this.description,
      lat: clearCoordinates ? null : lat ?? this.lat,
      lng: clearCoordinates ? null : lng ?? this.lng,
      locationName: locationName ?? this.locationName,
      peopleAffected: peopleAffected ?? this.peopleAffected,
      mediaFiles: mediaFiles ?? this.mediaFiles,
      isUploading: isUploading ?? this.isUploading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submittedReference: submittedReference ?? this.submittedReference,
      submittedUnlinked: submittedUnlinked ?? this.submittedUnlinked,
      queued: queued ?? this.queued,
      error: error,
      isDirty: isDirty ?? this.isDirty,
    );
  }
}

/// Submits citizen emergency Rescue / Medical assistance requests to the
/// `assistance_requests` table via the Vanguard API. Separate from incident
/// hazard reporting.
class EmergencyRequestCubit extends Cubit<EmergencyRequestState> {
  EmergencyRequestCubit(
    this._incidentService,
    this._mediaService, {
    void Function()? onQueued,
    void Function(Map<String, dynamic> payload)? onSavedOffline,
    PendingReportStore? store,
    Connectivity? connectivity,
  }) : _onQueued = onQueued,
       _onSavedOffline = onSavedOffline,
       _store = store ?? PendingReportStore(),
       _connectivity = connectivity ?? Connectivity(),
       super(const EmergencyRequestState());

  final IncidentService _incidentService;
  final MediaUploadService _mediaService;

  /// Tells the app-wide [PendingReportsCubit] a request was queued.
  final void Function()? _onQueued;

  /// Hands a request saved offline to any other route that can still deliver it.
  final void Function(Map<String, dynamic> payload)? _onSavedOffline;
  final PendingReportStore _store;
  final Connectivity _connectivity;

  static const _maxAttachments = 5;

  /// However many routes deliver this request, the backend files one SOS.
  String _requestId = const Uuid().v4();

  void setRequestType(String type) =>
      emit(state.copyWith(requestType: type, isDirty: true));

  void setDisasterType(String? type) =>
      emit(state.copyWith(disasterType: type, isDirty: true));

  void setDescription(String text) =>
      emit(state.copyWith(description: text, isDirty: true));

  void setLocation({required double lat, required double lng, String? name}) =>
      emit(
        state.copyWith(
          lat: lat,
          lng: lng,
          locationName: name ?? state.locationName,
          isDirty: true,
        ),
      );

  void clearLocation(String name) => emit(
    state.copyWith(clearCoordinates: true, locationName: name, isDirty: true),
  );

  void setPeopleAffected(int count) =>
      emit(state.copyWith(peopleAffected: count, isDirty: true));

  void addMedia(XFile file) {
    if (state.mediaFiles.length >= _maxAttachments) return;
    emit(
      state.copyWith(mediaFiles: [...state.mediaFiles, file], isDirty: true),
    );
  }

  void removeMedia(int index) {
    final updated = [...state.mediaFiles]..removeAt(index);
    emit(state.copyWith(mediaFiles: updated, isDirty: true));
  }

  /// Uploads any attached media, then submits the assistance request.
  Future<void> submit(String reporterContact) async {
    if (!state.isValid || state.isUploading || state.isSubmitting) return;

    // Marked busy before any await, so a second tap cannot send it twice.
    emit(state.copyWith(isUploading: true, error: null));
    // If the send fails for lack of connection (immediate when offline), the
    // request is kept on the phone and sent automatically later.
    final payload = _payload(reporterContact);

    final urls = <String>[];
    for (final file in state.mediaFiles) {
      try {
        urls.add(await _mediaService.uploadFile(file));
      } catch (e) {
        if (PendingReportsCubit.isNetworkError(e) || !await _online()) {
          await _queue(payload);
          return;
        }
        emit(
          state.copyWith(
            isUploading: false,
            error: 'An attachment could not be uploaded. Remove it or retry before sending your SOS.',
          ),
        );
        return;
      }
    }

    emit(state.copyWith(isUploading: false, isSubmitting: true));

    try {
      final receipt = await _incidentService.createAssistanceRequest({
        ...payload,
        'media_urls': urls,
      });

      emit(
        state.copyWith(
          isSubmitting: false,
          submittedReference: receipt.reference,
          submittedUnlinked: receipt.unlinked,
          isDirty: false,
        ),
      );
    } catch (e) {
      if (PendingReportsCubit.isNetworkError(e) || !await _online()) {
        await _queue(payload);
        return;
      }
      final msg = e.toString();
      // Map raw HTTP / network errors to user-friendly messages.
      final friendly =
          msg.contains('SocketException') ||
              msg.contains('Connection refused') ||
              msg.contains('Failed host lookup') ||
              msg.contains('network')
          ? 'No internet connection. Check your network and try again.'
          : msg.contains('API_BASE_URL') || msg.contains('not configured')
          ? 'Service is not reachable right now. Please try again later.'
          : msg.contains('HTTP 4') || msg.contains('HTTP 5')
          ? 'Server error. Please try again shortly.'
          : 'Could not send your request. Please check your connection and try again.';
      emit(state.copyWith(isSubmitting: false, error: friendly));
    }
  }

  Map<String, dynamic> _payload(String reporterContact) => {
    'request_type': state.requestType,
    if (state.disasterType != null) 'disaster_type': state.disasterType,
    'description': state.description,
    'location': state.locationName.trim().isNotEmpty
        ? state.locationName.trim()
        : '${state.lat}, ${state.lng}',
    'lat': state.lat!,
    'lng': state.lng!,
    'people_affected': state.peopleAffected,
    'reporter_contact': reporterContact,
    'client_request_id': _requestId,
  };

  /// Saves the request (and copies of its media) on the phone; the app-wide
  /// [PendingReportsCubit] sends it when the connection returns.
  Future<void> _queue(Map<String, dynamic> payload) async {
    emit(state.copyWith(isUploading: false, isSubmitting: true));
    try {
      // When help was asked for, not when it finally goes out (MYR).
      final saved = {...payload, 'requested_at': myrIso(DateTime.now())};
      await _store.add(
        saved,
        state.mediaFiles,
        kind: PendingReport.kindAssistance,
      );
      emit(state.copyWith(isSubmitting: false, queued: true, isDirty: false));
      _onQueued?.call();
      _onSavedOffline?.call(saved);
    } catch (e) {
      emit(
        state.copyWith(
          isSubmitting: false,
          error: 'No connection, and your request could not be saved. Call 999 if you are in danger.',
        ),
      );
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

  void reset() {
    _requestId = const Uuid().v4();
    emit(const EmergencyRequestState());
  }
}
