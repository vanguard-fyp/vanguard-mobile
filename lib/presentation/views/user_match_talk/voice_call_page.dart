import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/domain/agora/agora_provider.dart';
import 'package:vanguard_mobile/presentation/widgets/buttons/mic_button.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/user_avatar.dart';

class VoiceCallPage extends StatefulWidget {
  final VoiceRoom room;
  const VoiceCallPage({super.key, required this.room});

  @override
  State<VoiceCallPage> createState() => _VoiceCallPageState();
}

class _VoiceCallPageState extends State<VoiceCallPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final agoraNotifier = context.read<VoiceCallCubit>();
      final currentUserId =
          Supabase.instance.client.auth.currentUser?.id ?? 'mock-user';
      final uid = widget.room.getCurrentUserUid(currentUserId);

      // ── Diagnostic: confirms channel/uid match between both devices ──
      final room = widget.room;
      final isRequester = currentUserId == room.requesterId;
      debugPrint('┌─── [VoiceCall] Join Info ─────────────────────────────');
      debugPrint('│ role        : ${isRequester ? "REQUESTER" : "HELPER"}');
      debugPrint('│ currentUser : $currentUserId');
      debugPrint('│ requesterId : ${room.requesterId}');
      debugPrint('│ helperId    : ${room.helperId}');
      debugPrint('│ channel     : ${room.roomId}');
      debugPrint('│ myUid       : $uid');
      debugPrint('│ requesterUid: ${room.requesterUid}');
      debugPrint('│ helperUid   : ${room.helperUid}');
      debugPrint('│ token       : ${room.agoraToken != null ? "set" : "null (token-less)"}');
      debugPrint('└───────────────────────────────────────────────────────');

      await agoraNotifier.joinCall(
        dotenv.env['FLUTTER_AGORA_APP_ID'] ?? '',
        widget.room.agoraToken ?? '',
        widget.room.roomId,
        uid,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final voiceCallState = context.watch<VoiceCallCubit>().state;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: const Text('Voice Call'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.call_end_rounded),
            color: theme.colorScheme.error,
            onPressed: () async {
              await context.read<VoiceCallCubit>().leaveCall();
              if (mounted) context.go('/home');
            },
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              UserAvatar(theme),
              const SizedBox(height: 20),

              // Call duration
              Text(
                voiceCallState.formattedTime,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 6),

              // Connection status
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: voiceCallState.isInCall
                        ? theme.colorScheme.primary
                        : theme.hintColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    voiceCallState.isInCall ? 'Connected' : 'Connecting...',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.hintColor,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 48),

              //  MIC BUTTON
              MicButton(
                theme: theme,
                isSpeaking: voiceCallState.isSpeaking,
                onStart: () =>
                    context.read<VoiceCallCubit>().startSpeaking(),
                onStop: () =>
                    context.read<VoiceCallCubit>().stopSpeaking(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
