import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/edge_ai/photo_triage_service.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/incidents/pending_report_store.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/incidents/pending_reports_cubit.dart';

class IncidentReporterState {
  const IncidentReporterState({
    this.disasterType,
    this.description = '',
    this.lat,
    this.lng,
    this.locationName = '',
    this.affectedCount = 1,
    this.mediaFiles = const [],
    this.uploadedUrls = const [],
    this.isUploading = false,
    this.isSubmitting = false,
    this.submittedId,
    this.submittedDisplayId,
    this.createdIncident,
    this.error,
    this.isDuplicate = false,
    this.duplicateReference,
    this.isDirty = false,
    this.failedUploads = const [],
    this.rejectedMedia = const [],
    this.queued = false,
    this.isAnalysing = false,
    this.triage,
    this.triageError,
  });

  final String? disasterType;
  final String description;
  final double? lat;
  final double? lng;
  final String locationName;
  final int affectedCount;
  final List<XFile> mediaFiles;
  final List<String> uploadedUrls;
  final bool isUploading;
  final bool isSubmitting;
  final String? submittedId;
  final String? submittedDisplayId;
  final LocalIncident? createdIncident;
  final String? error;

  /// True when the backend rejected the report as a duplicate of an existing
  /// one from the same citizen.
  final bool isDuplicate;

  /// Public id of the existing report that this submission duplicated.
  final String? duplicateReference;

  final bool isDirty;
  final List<int> failedUploads; // indices of failed files
  final List<int> rejectedMedia; // indices rejected (e.g. oversized video)

  /// No connection: the report was saved on the phone and will be sent
  /// automatically when the connection returns.
  final bool queued;

  /// The on-device model is looking at a photo.
  final bool isAnalysing;

  /// What the model saw in the photo — a suggestion until the user applies it.
  final PhotoTriage? triage;
  final String? triageError;

  /// A report needs a chosen type and a real position (GPS or a picked
  /// place). Nothing is filled in for the citizen.
  bool get isValid =>
      description.trim().isNotEmpty &&
      disasterType != null &&
      lat != null &&
      lng != null &&
      lat!.isFinite &&
      lng!.isFinite &&
      lat! >= -90 &&
      lat! <= 90 &&
      lng! >= -180 &&
      lng! <= 180;

  IncidentReporterState copyWith({
    String? disasterType,
    String? description,
    double? lat,
    double? lng,
    String? locationName,
    int? affectedCount,
    List<XFile>? mediaFiles,
    List<String>? uploadedUrls,
    bool? isUploading,
    bool? isSubmitting,
    String? submittedId,
    String? submittedDisplayId,
    LocalIncident? createdIncident,
    String? error,
    bool? isDuplicate,
    String? duplicateReference,
    bool? isDirty,
    List<int>? failedUploads,
    List<int>? rejectedMedia,
    bool? queued,
    bool? isAnalysing,
    PhotoTriage? triage,
    bool clearTriage = false,
    String? triageError,
    bool clearCoordinates = false,
  }) {
    return IncidentReporterState(
      disasterType: disasterType ?? this.disasterType,
      description: description ?? this.description,
      lat: clearCoordinates ? null : lat ?? this.lat,
      lng: clearCoordinates ? null : lng ?? this.lng,
      locationName: locationName ?? this.locationName,
      affectedCount: affectedCount ?? this.affectedCount,
      mediaFiles: mediaFiles ?? this.mediaFiles,
      uploadedUrls: uploadedUrls ?? this.uploadedUrls,
      isUploading: isUploading ?? this.isUploading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submittedId: submittedId ?? this.submittedId,
      submittedDisplayId: submittedDisplayId ?? this.submittedDisplayId,
      createdIncident: createdIncident ?? this.createdIncident,
      error: error,
      isDuplicate: isDuplicate ?? this.isDuplicate,
      duplicateReference: duplicateReference ?? this.duplicateReference,
      isDirty: isDirty ?? this.isDirty,
      failedUploads: failedUploads ?? this.failedUploads,
      rejectedMedia: rejectedMedia ?? this.rejectedMedia,
      queued: queued ?? this.queued,
      isAnalysing: isAnalysing ?? this.isAnalysing,
      triage: clearTriage ? null : (triage ?? this.triage),
      // Like [error]: one-shot, cleared by the next emit unless repeated.
      triageError: triageError,
    );
  }
}

class IncidentReporterCubit extends Cubit<IncidentReporterState> {
  /// [onQueued] runs after a report is saved for later (no connection), so
  /// the app-wide [PendingReportsCubit] can pick it up.
  IncidentReporterCubit(
    this._incidentService,
    this._mediaService, [
    this._prefs,
    this._onQueued,
  ]) : super(const IncidentReporterState());

  final IncidentService _incidentService;
  final MediaUploadService _mediaService;
  final SharedPreferences? _prefs;
  final void Function()? _onQueued;
  final PendingReportStore _pendingStore = PendingReportStore();
  final PhotoTriageService _triage = PhotoTriageService();
  final Connectivity _connectivity = Connectivity();

  static const _maxAttachments = 5;
  static const _maxVideoBytes = 50 * 1024 * 1024; // 50 MB

  // ── Photo triage (on-device Gemma; works online and offline) ────────────

  /// Looks at [photo] with the on-device model and keeps its suggestion in
  /// [IncidentReporterState.triage] for the user to apply or dismiss.
  Future<void> analysePhoto(XFile photo) async {
    if (state.isAnalysing) return;
    emit(state.copyWith(isAnalysing: true, clearTriage: true));
    try {
      final result = await _triage.analyse(await photo.readAsBytes());
      if (isClosed) return;
      emit(state.copyWith(isAnalysing: false, triage: result));
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          isAnalysing: false,
          triageError:
              "Couldn't analyse that photo. You can still fill in "
              'the report yourself.',
        ),
      );
    }
  }

  /// Fills the form with the model's suggestion (the user can still edit).
  /// A description the user already wrote is kept, with the AI's added below.
  void applyTriage() {
    final t = state.triage;
    if (t == null) return;
    final own = state.description.trim();
    final ai = t.description.trim();
    final merged = ai.isEmpty
        ? state.description
        : own.isEmpty
        ? ai
        : '$own\n$ai';
    emit(
      state.copyWith(
        disasterType: t.type ?? state.disasterType,
        description: merged.length > 500 ? merged.substring(0, 500) : merged,
        isDirty: true,
        clearTriage: true,
      ),
    );
  }

  void dismissTriage() => emit(state.copyWith(clearTriage: true));

  /// Records a report the backend accepted as the citizen's own (My Reports).
  static Future<void> rememberSubmitted(
    LocalIncident result, [
    SharedPreferences? prefs,
  ]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setString('last_submitted_id', result.id);
    await p.setString('last_submitted_display_id', result.displayId);
    final myReportIds = p.getStringList('my_report_ids') ?? <String>[];
    if (!myReportIds.contains(result.id)) {
      myReportIds.add(result.id);
      await p.setStringList('my_report_ids', myReportIds);
    }
  }

  void setDisasterType(String type) =>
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

  /// The typed place has no coordinates until a suggestion is picked.
  void clearLocation(String name) => emit(
    state.copyWith(clearCoordinates: true, locationName: name, isDirty: true),
  );

  void setAffectedCount(int count) =>
      emit(state.copyWith(affectedCount: count, isDirty: true));

  /// Adds a media [file], guarding only the attachment count.
  void addMedia(XFile file) {
    if (state.mediaFiles.length >= _maxAttachments) return;
    emit(
      state.copyWith(mediaFiles: [...state.mediaFiles, file], isDirty: true),
    );
  }

  /// Adds a media [file] whose byte length ([lengthBytes]) is already known.
  /// Rejects files larger than [_maxVideoBytes] by recording the index in
  /// [IncidentReporterState.rejectedMedia] instead of adding them.
  void addMediaChecked(XFile file, int lengthBytes) {
    if (state.mediaFiles.length >= _maxAttachments) return;
    if (lengthBytes > _maxVideoBytes) {
      emit(
        state.copyWith(
          rejectedMedia: [...state.rejectedMedia, state.mediaFiles.length],
        ),
      );
      return;
    }
    emit(
      state.copyWith(mediaFiles: [...state.mediaFiles, file], isDirty: true),
    );
  }

  void removeMedia(int index) {
    final updated = [...state.mediaFiles]..removeAt(index);
    // Keep failed-upload markers pointing at the same files after the shift.
    final failed = [
      for (final i in state.failedUploads)
        if (i != index) i > index ? i - 1 : i,
    ];
    emit(
      state.copyWith(mediaFiles: updated, failedUploads: failed, isDirty: true),
    );
  }

  /// Uploads media files sequentially, then submits the incident.
  Future<void> submit(
    String reporterContact, {
    String? district,
    String? postcode,
    String?
    stateProvince, // renamed: avoids shadowing the cubit's 'state' getter
    String? weatherCondition,
  }) async {
    if (!state.isValid) return;

    final payload = _payload(
      reporterContact,
      district: district,
      postcode: postcode,
      stateProvince: stateProvince,
      weatherCondition: weatherCondition,
    );

    // No connection at all: keep the report on the phone and send it
    // automatically later, instead of failing every upload.
    if (!await _online()) {
      await _queue(payload);
      return;
    }

    emit(
      state.copyWith(
        isUploading: true,
        error: null,
        isDuplicate: false,
        failedUploads: [],
      ),
    );

    // Phase 1: upload all media. If any file fails, stop before submitting so
    // the citizen sees which ones failed and can retry (submit again) or
    // remove them — a phone-only path is never sent as evidence.
    final urls = <String>[];
    final failed = <int>[];

    var networkFailure = false;
    for (int i = 0; i < state.mediaFiles.length; i++) {
      try {
        final url = await _mediaService.uploadFile(state.mediaFiles[i]);
        urls.add(url);
      } catch (e) {
        failed.add(i);
        if (PendingReportsCubit.isNetworkError(e)) networkFailure = true;
      }
    }

    // The connection dropped mid-upload: save the whole report for later
    // (photos are uploaded again then) rather than asking for a retry.
    if (failed.isNotEmpty && (networkFailure || !await _online())) {
      await _queue(payload);
      return;
    }

    if (failed.isNotEmpty) {
      emit(
        state.copyWith(
          isUploading: false,
          failedUploads: failed,
          error:
              '${failed.length} attachment${failed.length == 1 ? '' : 's'} failed to upload. '
              'Tap submit to retry, or remove ${failed.length == 1 ? 'it' : 'them'}.',
        ),
      );
      return;
    }

    // Phase 2: submit incident
    emit(
      state.copyWith(
        isUploading: false,
        isSubmitting: true,
        uploadedUrls: urls,
      ),
    );

    try {
      final result = await _incidentService.createIncident({
        ...payload,
        'media_urls': urls,
      });

      await rememberSubmitted(result, _prefs);

      emit(
        state.copyWith(
          isSubmitting: false,
          submittedId: result.id,
          submittedDisplayId: result.displayId,
          createdIncident: result,
          isDirty: false,
        ),
      );
    } on DuplicateReportException catch (e) {
      // Rejected: the same disaster was already reported by this citizen.
      emit(
        state.copyWith(
          isSubmitting: false,
          isDuplicate: true,
          duplicateReference: e.reference,
          error: e.message,
        ),
      );
    } catch (e) {
      // Lost the connection while sending: keep it for later.
      if (PendingReportsCubit.isNetworkError(e) || !await _online()) {
        await _queue(payload);
        return;
      }
      emit(state.copyWith(isSubmitting: false, error: e.toString()));
    }
  }

  /// The incident payload (without `media_urls`, added once uploaded).
  Map<String, dynamic> _payload(
    String reporterContact, {
    String? district,
    String? postcode,
    String? stateProvince,
    String? weatherCondition,
  }) {
    // submit() only runs when isValid, so type and coordinates are set.
    final resolvedLat = state.lat!;
    final resolvedLng = state.lng!;
    final resolvedLocation = state.locationName.trim().isNotEmpty
        ? state.locationName.trim()
        : '$resolvedLat, $resolvedLng';
    final resolvedType = state.disasterType!;

    final payload = <String, dynamic>{
      'type': resolvedType,
      'title': '$resolvedType Hazard Report',
      'description': state.description,
      'latitude': resolvedLat,
      'longitude': resolvedLng,
      'lat': resolvedLat,
      'lng': resolvedLng,
      'location': resolvedLocation,
      'affected_population': state.affectedCount,
      'source': 'Citizen Report',
      'reporter_contact': reporterContact,
    };
    // Unknown weather is left out, never assumed.
    if (weatherCondition != null && weatherCondition.isNotEmpty) {
      payload['weather_condition'] = weatherCondition;
    }

    // Location breakdown — parsed from reverse geocoding in the sheet.
    // Omitted when GPS/geocoding was unavailable.
    if (district != null && district.isNotEmpty) {
      payload['district'] = district;
    }
    if (postcode != null && postcode.isNotEmpty) {
      payload['postcode'] = postcode;
    }
    if (stateProvince != null && stateProvince.isNotEmpty) {
      payload['state'] = stateProvince;
    }
    return payload;
  }

  /// Saves the report (and copies of its media) on the phone; the app-wide
  /// [PendingReportsCubit] sends it when the connection returns.
  Future<void> _queue(Map<String, dynamic> payload) async {
    emit(state.copyWith(isUploading: false, isSubmitting: true));
    try {
      await _pendingStore.add({
        ...payload,
        // When it was reported, not when it is finally sent — Malaysia time,
        // as every timestamp the backend stores.
        'occurred_at': myrIso(DateTime.now()),
      }, state.mediaFiles);
      emit(
        state.copyWith(
          isSubmitting: false,
          queued: true,
          isDirty: false,
          failedUploads: [],
        ),
      );
      _onQueued?.call();
    } catch (e) {
      emit(
        state.copyWith(
          isSubmitting: false,
          error: 'No connection, and the report could not be saved: $e',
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

  void reset() => emit(const IncidentReporterState());
}
