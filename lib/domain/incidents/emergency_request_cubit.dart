import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';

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
  final String? error;
  final bool isDirty;

  bool get isValid =>
      description.trim().isNotEmpty &&
      ((lat != null && lng != null && lat != 0) ||
          locationName.trim().isNotEmpty);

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
    String? error,
    bool? isDirty,
  }) {
    return EmergencyRequestState(
      requestType: requestType ?? this.requestType,
      disasterType: disasterType ?? this.disasterType,
      description: description ?? this.description,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      locationName: locationName ?? this.locationName,
      peopleAffected: peopleAffected ?? this.peopleAffected,
      mediaFiles: mediaFiles ?? this.mediaFiles,
      isUploading: isUploading ?? this.isUploading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submittedReference: submittedReference ?? this.submittedReference,
      error: error,
      isDirty: isDirty ?? this.isDirty,
    );
  }
}

/// Submits citizen emergency Rescue / Medical assistance requests to the
/// `assistance_requests` table via the Vanguard API. Separate from incident
/// hazard reporting.
class EmergencyRequestCubit extends Cubit<EmergencyRequestState> {
  EmergencyRequestCubit(this._incidentService, this._mediaService)
    : super(const EmergencyRequestState());

  final IncidentService _incidentService;
  final MediaUploadService _mediaService;

  static const _maxAttachments = 5;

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
    if (!state.isValid) return;

    emit(state.copyWith(isUploading: true, error: null));

    final urls = <String>[];
    for (final file in state.mediaFiles) {
      try {
        urls.add(await _mediaService.uploadFile(file));
      } catch (_) {
        urls.add(file.path);
      }
    }

    emit(state.copyWith(isUploading: false, isSubmitting: true));

    try {
      final resolvedLat = state.lat ?? 3.0738;
      final resolvedLng = state.lng ?? 101.5183;
      final resolvedLocation = state.locationName.trim().isNotEmpty
          ? state.locationName.trim()
          : 'Shah Alam, Selangor';

      final reference = await _incidentService.createAssistanceRequest({
        'request_type': state.requestType,
        if (state.disasterType != null) 'disaster_type': state.disasterType,
        'description': state.description,
        'location': resolvedLocation,
        'lat': resolvedLat,
        'lng': resolvedLng,
        'people_affected': state.peopleAffected,
        'media_urls': urls,
        'reporter_contact': reporterContact,
      });

      emit(
        state.copyWith(
          isSubmitting: false,
          submittedReference: reference,
          isDirty: false,
        ),
      );
    } catch (e) {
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

  void reset() => emit(const EmergencyRequestState());
}
