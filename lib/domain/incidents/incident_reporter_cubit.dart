import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';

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

  bool get isValid =>
      description.trim().isNotEmpty &&
      ((lat != null && lng != null && lat != 0) ||
          locationName.trim().isNotEmpty);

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
  }) {
    return IncidentReporterState(
      disasterType: disasterType ?? this.disasterType,
      description: description ?? this.description,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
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
    );
  }
}

class IncidentReporterCubit extends Cubit<IncidentReporterState> {
  IncidentReporterCubit(
    this._incidentService,
    this._mediaService, [
    this._prefs,
  ]) : super(const IncidentReporterState());

  final IncidentService _incidentService;
  final MediaUploadService _mediaService;
  final SharedPreferences? _prefs;

  static const _maxAttachments = 5;
  static const _maxVideoBytes = 50 * 1024 * 1024; // 50 MB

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
    emit(state.copyWith(mediaFiles: updated, failedUploads: failed, isDirty: true));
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

    for (int i = 0; i < state.mediaFiles.length; i++) {
      try {
        final url = await _mediaService.uploadFile(state.mediaFiles[i]);
        urls.add(url);
      } catch (_) {
        failed.add(i);
      }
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
      final resolvedLat = state.lat ?? 3.0738;
      final resolvedLng = state.lng ?? 101.5183;
      final resolvedLocation = state.locationName.trim().isNotEmpty
          ? state.locationName.trim()
          : 'Shah Alam, Selangor';
      // The backend disaster type is a fixed enum; fall back to 'Flood' rather
      // than an unsupported 'Other' when the citizen skipped the chip.
      final resolvedType = state.disasterType ?? 'Flood';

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
        'media_urls': urls,
        'source': 'Citizen Report',
        'reporter_contact': reporterContact,
        'weather_condition': weatherCondition ?? 'Clear',
      };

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

      final result = await _incidentService.createIncident(payload);

      final prefs = _prefs ?? await SharedPreferences.getInstance();

      await prefs.setString('last_submitted_id', result.id);
      await prefs.setString('last_submitted_display_id', result.displayId);

      final myReportIds = prefs.getStringList('my_report_ids') ?? <String>[];
      if (!myReportIds.contains(result.id)) {
        myReportIds.add(result.id);
        await prefs.setStringList('my_report_ids', myReportIds);
      }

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
      emit(state.copyWith(isSubmitting: false, error: e.toString()));
    }
  }

  void reset() => emit(const IncidentReporterState());
}
