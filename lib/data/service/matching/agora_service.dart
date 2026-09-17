import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';

class AgoraService {
  RtcEngine? _engine;
  bool _isSpeaking = false;

  Future<void> initialize(String appId) async {
    await [Permission.microphone].request();

    _engine = createAgoraRtcEngine();
    await _engine!.initialize(
      RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );

    await _engine!.enableAudio();
    await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
  }

  Future<void> joinChannel(String token, String channelName, int uid) async {
    await _engine?.joinChannel(
      token: token,
      channelId: channelName,
      uid: uid,
      options: const ChannelMediaOptions(
        publishMicrophoneTrack: true,
        autoSubscribeAudio: true,
      ),
    );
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
  }
}
