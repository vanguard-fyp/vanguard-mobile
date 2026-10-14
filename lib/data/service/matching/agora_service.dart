import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class AgoraService {
  RtcEngine? _engine;
  bool _isSpeaking = false;
  int? _remoteUid;
  int? _localUid; // actual UID assigned after join (may differ from requested if 0 was passed)

  void Function(int localUid)? onJoinedChannel;
  void Function(int remoteUid)? onRemoteUserJoined;
  void Function(int remoteUid)? onRemoteUserLeft;

  /// The call cannot connect (bad/expired token, rejected join, wrong app id).
  /// Without this the screen would sit on "Connecting…" forever.
  void Function(String message)? onFatalError;

  Future<void> initialize(String appId) async {
    // Release any existing engine so re-navigation never hits ERR_INVALID_ARGUMENT (-2).
    if (_engine != null) {
      debugPrint('[Agora] Releasing existing engine before re-init');
      await _engine!.release();
      _engine = null;
      _isSpeaking = false;
      _remoteUid = null;
      _localUid = null;
    }

    final micStatus = await Permission.microphone.request();
    debugPrint('[Agora] Mic permission: $micStatus');
    if (!micStatus.isGranted) {
      throw Exception('Microphone permission denied');
    }

    _engine = createAgoraRtcEngine();

    // FIX: Use channelProfileLiveBroadcasting instead of Communication.
    // Communication profile has been deprecated in Agora v4+ for 1-to-1 calls.
    // Live Broadcasting with clientRoleBroadcaster is the correct equivalent —
    // it guarantees both publish AND subscribe for all participants.
    await _engine!.initialize(
      RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ),
    );

    _engine!.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          _localUid = connection.localUid;
          debugPrint(
            '[Agora] ✓ JOIN SUCCESS '
            'channel="${connection.channelId}" myUid=${connection.localUid}',
          );
          // Set speakerphone after join — some Android builds reset routing
          // during joinChannel so setting it here is the reliable point.
          _engine?.setEnableSpeakerphone(true);
          // Boost volume after join — engine is fully ready at this point.
          _engine?.adjustPlaybackSignalVolume(400);
          onJoinedChannel?.call(connection.localUid ?? 0);
        },

        onUserJoined: (connection, remoteUid, elapsed) {
          _remoteUid = remoteUid;
          debugPrint(
            '[Agora] ★ REMOTE JOINED uid=$remoteUid '
            '(my uid=${connection.localUid})',
          );
          // Explicitly unmute remote stream — belt and suspenders.
          _engine?.muteRemoteAudioStream(uid: remoteUid, mute: false);
          _engine?.setEnableSpeakerphone(true);
          onRemoteUserJoined?.call(remoteUid);
        },

        onUserOffline: (connection, remoteUid, reason) {
          debugPrint('[Agora] REMOTE LEFT uid=$remoteUid reason=$reason');
          if (_remoteUid == remoteUid) _remoteUid = null;
          onRemoteUserLeft?.call(remoteUid);
        },

        onUserMuteAudio: (connection, remoteUid, muted) {
          debugPrint(
            '[Agora] Remote ${muted ? "MUTED 🔇" : "UNMUTED 🔊"} uid=$remoteUid',
          );
        },

        onRemoteAudioStateChanged: (connection, remoteUid, state, reason, elapsed) {
          // state 0=Stopped 1=Starting 2=Decoding 3=Frozen 4=Failed
          final label = switch (state) {
            RemoteAudioState.remoteAudioStateDecoding =>
              '✓ DECODING — audio should be audible',
            RemoteAudioState.remoteAudioStateStopped =>
              '✗ STOPPED — remote not publishing',
            RemoteAudioState.remoteAudioStateFailed =>
              '✗ FAILED — decoder error',
            RemoteAudioState.remoteAudioStateFrozen =>
              '⚠ FROZEN — network packet loss',
            _ => '(starting)',
          };
          debugPrint(
            '[Agora] Remote audio uid=$remoteUid state=$state $label reason=$reason',
          );
        },

        onLocalAudioStateChanged: (connection, state, errorCode) {
          // state 0=Stopped 1=Recording 2=Encoding 3=Failed
          final label = switch (state) {
            LocalAudioStreamState.localAudioStreamStateRecording =>
              '✓ RECORDING mic',
            LocalAudioStreamState.localAudioStreamStateEncoding =>
              '✓ ENCODING — mic data reaching Agora encoder',
            LocalAudioStreamState.localAudioStreamStateFailed =>
              '✗ FAILED — mic capture broken (error=$errorCode)',
            LocalAudioStreamState.localAudioStreamStateStopped => 'STOPPED',
            _ => '$state',
          };
          debugPrint('[Agora] Local audio: $label');
        },

        onAudioVolumeIndication: (connection, speakers, totalVolume, totalVad) {
          for (final s in speakers) {
            final vol = s.volume ?? 0;
            if (vol > 5) {
              if (s.uid == 0 || s.uid == _localUid) {
                debugPrint(
                  '[Agora] 🎤 LOCAL vol=$vol — '
                  'remote SHOULD hear you if state=Encoding',
                );
              } else {
                debugPrint(
                  '[Agora] 🔊 REMOTE uid=${s.uid} vol=$vol — '
                  'audio arriving; if silent → speaker routing issue',
                );
              }
            }
          }

          if (_remoteUid != null) {
            final remoteVol = speakers
                .where((s) => s.uid == _remoteUid)
                .map((s) => s.volume ?? 0)
                .fold<int>(0, (a, b) => a + b);
            if (remoteVol == 0) {
              debugPrint(
                '[Agora] ⚠ Remote uid=$_remoteUid vol=0 — '
                'not publishing. Check: 1) Agora Console certificate mode, '
                '2) remote localAudioState=Encoding?',
              );
            }
          }
        },

        onConnectionStateChanged: (connection, state, reason) {
          debugPrint('[Agora] Connection $state reason=$reason');
          final message = switch (reason) {
            ConnectionChangedReasonType.connectionChangedInvalidToken ||
            ConnectionChangedReasonType.connectionChangedTokenExpired =>
              'Call security token was rejected. End the call and try again.',
            ConnectionChangedReasonType.connectionChangedInvalidAppId =>
              'Voice service is misconfigured (Agora App ID).',
            ConnectionChangedReasonType.connectionChangedRejectedByServer =>
              'The voice server rejected the call. End the call and try again.',
            _ => state == ConnectionStateType.connectionStateFailed
                ? 'Lost connection to the voice server.'
                : null,
          };
          if (message != null) onFatalError?.call(message);
          if (reason ==
              ConnectionChangedReasonType.connectionChangedKeepAliveTimeout) {
            debugPrint('[Agora] ⚠ keepAliveTimeout — emulator UDP issue');
          }
        },

        onError: (err, msg) {
          debugPrint('[Agora] ❌ ERROR code=$err msg=$msg');
        },
      ),
    );

    await _engine!.enableAudio();

    await _engine!.enableAudioVolumeIndication(
      interval: 200,
      smooth: 3,
      reportVad: true,
    );

    await _engine!.setCloudProxy(CloudProxyType.tcpProxy);

    // FIX: Set broadcaster role on the engine level BEFORE joinChannel.
    // This is the fix for checklist point 3 — role must be set explicitly.
    await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);

    // Set default speaker route before join as a baseline.
    await _engine!.setDefaultAudioRouteToSpeakerphone(true);

    debugPrint('[Agora] ✓ Engine ready. appId.length=${appId.length}');
  }

  Future<void> joinChannel(String token, String channelName, int uid) async {
    if (_engine == null) {
      throw StateError('joinChannel called but engine is null');
    }

    // Guard: stop any active echo test — joinChannel returns -8 if one is
    // still running.
    try {
      await _engine!.stopEchoTest();
    } catch (_) {}

    debugPrint(
      '[Agora] ▶ JOINING\n'
      '  channel : "$channelName"\n'
      '  uid     : $uid  ← must differ from the other device\n'
      '  token   : ${token.isEmpty ? "EMPTY (token-less mode)" : "SET len=${token.length}"}',
    );

    if (token.isEmpty) {
      debugPrint(
        '[Agora] ⚠ Token-less join. '
        'If remote vol=0, check Agora Console → your project → '
        '"Primary Certificate". If a cert is set, tokens are required.',
      );
    }

    if (uid == 0) {
      debugPrint(
        '[Agora] ⚠ uid=0 → Agora will auto-assign a random UID. '
        'This is fine but ensure the other side also uses 0 or a '
        'different fixed value — never the same non-zero integer.',
      );
    }

    await _engine!.joinChannel(
      token: token,
      channelId: channelName,
      uid: uid,
      options: const ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        publishMicrophoneTrack: true,
        autoSubscribeAudio: true,
        enableAudioRecordingOrPlayout: true,
      ),
    );

    // Unmute local mic immediately.
    await _engine!.muteLocalAudioStream(false);
    _isSpeaking = true;

    debugPrint('[Agora] joinChannel sent — awaiting onJoinChannelSuccess');
  }

  // Called from cubit after join — no-op here since volume is now set inside
  // onJoinChannelSuccess where the engine is fully ready.
  Future<void> setMaxVolume() async {
    await _engine?.adjustPlaybackSignalVolume(400);
  }

  Future<void> setSpeaker(bool enabled) async {
    await _engine?.setEnableSpeakerphone(enabled);
    debugPrint('[Agora] Speakerphone → ${enabled ? "ON" : "OFF"}');
  }

  // Echo/loopback test — hear yourself to verify mic+speaker independently.
  Future<void> startLoopbackTest() async {
    await _engine?.startEchoTest(
      const EchoTestConfiguration(
        enableAudio: true,
        enableVideo: false,
        intervalInSeconds: 2,
      ),
    );
    debugPrint(
      '[Agora] 🔁 Echo test started — speak, hear yourself in ~2 s. '
      'Silent = mic/audio pipeline broken on this device.',
    );
  }

  Future<void> stopLoopbackTest() async {
    await _engine?.stopEchoTest();
    debugPrint('[Agora] 🔁 Echo test stopped');
  }

  Future<void> startSpeaking() async {
    if (!_isSpeaking) {
      await _engine?.muteLocalAudioStream(false);
      _isSpeaking = true;
      debugPrint('[Agora] Mic unmuted');
    }
  }

  Future<void> stopSpeaking() async {
    if (_isSpeaking) {
      await _engine?.muteLocalAudioStream(true);
      _isSpeaking = false;
      debugPrint('[Agora] Mic muted');
    }
  }

  bool get isSpeaking => _isSpeaking;

  Future<void> leaveChannel() async {
    await _engine?.leaveChannel();
    _isSpeaking = false;
    _remoteUid = null;
    _localUid = null;
  }

  Future<void> dispose() async {
    await _engine?.release();
    _engine = null;
    onJoinedChannel = null;
    onRemoteUserJoined = null;
    onRemoteUserLeft = null;
    onFatalError = null;
  }
}
