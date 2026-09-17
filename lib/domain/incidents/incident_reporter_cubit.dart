import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';

class IncidentReporterState {
  const IncidentReporterState({
    this.requestType = 'Rescue',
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
    this.isDirty = false,
    this.failedUploads = const [],
    this.rejectedMedia = const [],
  });

  final String requestType;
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
  final bool isDirty;
  final List<int> failedUploads; // indices of failed files
  final List<int> rejectedMedia; // indices rejected (e.g. oversized video)

  bool get isValid =>
      description.trim().isNotEmpty &&
      ((lat != null && lng != null && lat != 0) || locationName.trim().isNotEmpty);

  IncidentReporterState copyWith({
    String? requestType,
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
    bool? isDirty,
    List<int>? failedUploads,
    List<int>? rejectedMedia,
  }) {
    return IncidentReporterState(
      requestType: requestType ?? this.requestType,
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
      isDirty: isDirty ?? this.isDirty,
      failedUploads: failedUploads ?? this.failedUploads,
      rejectedMedia: rejectedMedia ?? this.rejectedMedia,
    );
  }

}

class IncidentReporterCubit extends Cubit<IncidentReporterState> {
  IncidentReporterCubit(this._incidentService, this._mediaService, [this._prefs])
    : super(const IncidentReporterState());

  final IncidentService _incidentService;
  final MediaUploadService _mediaService;
  final SharedPreferences? _prefs;

  static const _maxAttachments = 5;
  static const _maxVideoBytes = 50 * 1024 * 1024; // 50 MB

  void setRequestType(String type) =>
      emit(state.copyWith(requestType: type, isDirty: true));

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
      state.copyWith(
        mediaFiles: [...state.mediaFiles, file],
        isDirty: true,
      ),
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
      state.copyWith(
        mediaFiles: [...state.mediaFiles, file],
        isDirty: true,
      ),
    );
  }

  void removeMedia(int index) {
    final updated = [...state.mediaFiles]..removeAt(index);
    emit(state.copyWith(mediaFiles: updated, isDirty: true));
  }

  /// Uploads media files sequentially, then submits the incident.
  Future<void> submit(String reporterContact) async {
    if (!state.isValid) return;

    emit(state.copyWith(isUploading: true, error: null, failedUploads: []));

    // Phase 1: upload all media sequentially or fallback to local path
    final urls = <String>[];

    for (int i = 0; i < state.mediaFiles.length; i++) {
      try {
        final url = await _mediaService.uploadFile(state.mediaFiles[i]);
        urls.add(url);
      } catch (_) {
        urls.add(state.mediaFiles[i].path);
      }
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

      final payload = {
        'type': state.disasterType ?? 'Other',
        'title': '${state.requestType} Request',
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
      };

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
    } catch (e) {

      emit(state.copyWith(isSubmitting: false, error: e.toString()));
    }
  }


  void reset() => emit(const IncidentReporterState());
}
