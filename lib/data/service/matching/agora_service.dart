import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class AgoraService {
  RtcEngine? _engine;
  bool _isSpeaking = false;

  Future<void> initialize(String appId) async {
    final micStatus = await Permission.microphone.request();

    debugPrint('[Agora] Microphone permission: $micStatus');

    if (!micStatus.isGranted) {
      throw Exception('Microphone permission was not granted');
    }

    _engine = createAgoraRtcEngine();

    await _engine!.initialize(
      RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );

    _engine!.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          debugPrint(
            '[Agora] Joined channel: '
            '${connection.channelId}, uid=${connection.localUid}',
          );
        },

        onUserJoined: (connection, remoteUid, elapsed) {
          debugPrint(
            '[Agora] ★★★ REMOTE USER JOINED ★★★ '
            'remoteUid=$remoteUid '
            'channel=${connection.channelId}',
          );

          _engine?.muteRemoteAudioStream(uid: remoteUid, mute: false);
        },

        onUserMuteAudio: (connection, remoteUid, muted) {
          debugPrint(
            '[Agora] REMOTE AUDIO MUTED '
            'uid=$remoteUid muted=$muted',
          );
        },

        onRemoteAudioStateChanged:
            (connection, remoteUid, state, reason, elapsed) {
              debugPrint(
                '[Agora] ★★★ REMOTE AUDIO ★★★ '
                'uid=$remoteUid '
                'state=$state '
                'reason=$reason',
              );
            },

        onLocalAudioStateChanged: (connection, state, errorCode) {
          debugPrint(
            '[Agora] Local audio state: '
            'state=$state error=$errorCode',
          );
        },

        onAudioVolumeIndication: (connection, speakers, totalVolume, totalVad) {
          for (final speaker in speakers) {
            debugPrint(
              '[Agora] Audio volume: '
              'uid=${speaker.uid}, volume=${speaker.volume}',
            );
          }
        },

        onConnectionStateChanged: (connection, state, reason) {
          debugPrint('[Agora] Connection state: $state reason=$reason');
        },

        onError: (err, msg) {
          debugPrint('[Agora] ERROR: $err $msg');
        },
      ),
    );

    await _engine!.enableAudio();

    await _engine!.setDefaultAudioRouteToSpeakerphone(true);

    await _engine!.muteAllRemoteAudioStreams(false);

    await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
  }

  // Future<void> initialize(String appId) async {
  //   await [Permission.microphone].request();

  //   _engine = createAgoraRtcEngine();
  //   await _engine!.initialize(
  //     RtcEngineContext(
  //       appId: appId,
  //       channelProfile: ChannelProfileType.channelProfileCommunication,
  //     ),
  //   );

  //   // Register event handlers for remote user connectivity & debug logging.
  //   _engine!.registerEventHandler(
  //     RtcEngineEventHandler(
  //       onJoinChannelSuccess: (connection, elapsed) {
  //         debugPrint('[Agora] Joined channel: ${connection.channelId} uid=${connection.localUid}');
  //       },
  //       onUserJoined: (connection, remoteUid, elapsed) {
  //       debugPrint('[Agora] REMOTE USER JOINED: $remoteUid');

  //       // Explicitly make sure this user's audio is subscribed.
  //       _engine?.muteRemoteAudioStream(
  //         uid: remoteUid,
  //         mute: false,
  //       );
  //     },
  //       onUserOffline: (connection, remoteUid, reason) {
  //         debugPrint('[Agora] Remote user offline: $remoteUid reason=$reason');
  //       },
  //       onConnectionStateChanged: (connection, state, reason) {
  //         debugPrint('[Agora] Connection state: $state reason=$reason');
  //       },
  //       onError: (err, msg) {
  //         debugPrint('[Agora] Error: $err $msg');
  //       },
  //     ),
  //   );

  //   await _engine!.enableAudio();
  //   // Ensure remote audio is not globally muted.
  //   await _engine!.muteAllRemoteAudioStreams(false);
  //   // Route audio to speaker (default is earpiece on Android — inaudible unless
  //   // the phone is held to ear).
  //   await _engine!.setDefaultAudioRouteToSpeakerphone(true);
  //   await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
  // }

  Future<void> joinChannel(String token, String channelName, int uid) async {
    debugPrint(
      '[Agora] joinChannel — channel=$channelName uid=$uid token=${token.isEmpty ? "(empty)" : "set"}',
    );
    await _engine?.joinChannel(
      token: token,
      channelId: channelName,
      uid: uid,
      options: const ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileCommunication,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        publishMicrophoneTrack: true,
        autoSubscribeAudio: true,
        enableAudioRecordingOrPlayout: true,
      ),
    );

    // Unmute local mic immediately so both sides can hear each other from
    // the moment the call connects (not push-to-talk by default).
    await _engine?.muteLocalAudioStream(false);
    _isSpeaking = true;
  }

  Future<void> startSpeaking() async {
    if (!_isSpeaking) {
      await _engine?.muteLocalAudioStream(false);
      _isSpeaking = true;
    }
  }

  Future<void> stopSpeaking() async {
    if (_isSpeaking) {
      await _engine?.muteLocalAudioStream(true);
      _isSpeaking = false;
    }
  }

  Future<void> leaveChannel() async {
    await _engine?.leaveChannel();
  }

  Future<void> dispose() async {
    await _engine?.release();
    _engine = null;
  }
}
