import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/domain/incidents/emergency_request_cubit.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';

class _DelayedSosService extends IncidentService {
  final saved = Completer<SosReceipt>();
  int writes = 0;
  @override
  Future<SosReceipt> createAssistanceRequest(Map<String, dynamic> payload) {
    writes++;
    return saved.future;
  }
}

void main() {
  test(
    'repeated taps do not duplicate an SOS mutation already in flight',
    () async {
      final service = _DelayedSosService();
      final cubit = EmergencyRequestCubit(service, MediaUploadService());
      cubit.setDescription('Need help');
      cubit.setLocation(lat: 6.12, lng: 102.24);
      final first = cubit.submit('integration contact');
      final second = cubit.submit('integration contact');
      expect(service.writes, 1);
      service.saved.complete(const SosReceipt('SOS-INTEGRATION'));
      await Future.wait([first, second]);
      expect(cubit.state.submittedReference, 'SOS-INTEGRATION');
      await cubit.close();
    },
  );
  test(
    'SOS requires actual valid coordinates rather than a location label',
    () {
      const textOnly = EmergencyRequestState(
        description: 'Need help',
        locationName: 'Typed location',
      );
      expect(textOnly.isValid, isFalse);
      expect(textOnly.copyWith(lat: 6.12, lng: 102.24).isValid, isTrue);
      expect(textOnly.copyWith(lat: 91, lng: 102.24).isValid, isFalse);
      expect(textOnly.copyWith(lat: double.nan, lng: 102.24).isValid, isFalse);
      final edited = textOnly
          .copyWith(lat: 6.12, lng: 102.24)
          .copyWith(clearCoordinates: true);
      expect(edited.lat, isNull);
      expect(edited.isValid, isFalse);
    },
  );

  test(
    'population zero, unknown and disputed values survive both mobile models',
    () {
      for (final record in [
        {
          'affected_population': 0,
          'field_verification': {'affected_population': 'verified'},
        },
        {
          'affected_population': 0,
          'field_verification': {'affected_population': 'unknown'},
        },
        {
          'affected_population': 17,
          'field_verification': {'affected_population': 'disputed'},
        },
      ]) {
        final local = LocalIncident.fromJson(record);
        final overlay = AffectedArea.fromJson(local.toJson());
        final expected = local.populationState == 'unknown'
            ? null
            : record['affected_population'];
        expect(local.affectedPopulation, expected);
        expect(overlay.affectedPopulation, expected);
        expect(overlay.populationState, local.populationState);
      }
    },
  );

  test('closed and malformed voice rooms are never joinable', () {
    final room = VoiceRoom(
      id: 'test-room',
      roomId: 'test-channel',
      requesterId: 'citizen-a',
      helperId: 'citizen-b',
      status: 'active',
      createdAt: DateTime(2026),
    );
    expect(room.isJoinable, isTrue);
    expect(room.copyWith(roomId: '').isJoinable, isFalse);
    expect(room.copyWith(status: 'completed').isJoinable, isFalse);
    expect(room.copyWith(endedAt: DateTime(2026)).isJoinable, isFalse);
  });
}
