import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/domain/agora/agora_provider.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/buttons/mic_button.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/user_avatar.dart';

class VoiceCallPage extends StatefulWidget {
  final VoiceRoom room;
  const VoiceCallPage({super.key, required this.room});

  @override
  State<VoiceCallPage> createState() => _VoiceCallPageState();
}

class _VoiceCallPageState extends State<VoiceCallPage> {
  // Local UI state
  bool _speakerOn = true;
  bool _loopbackActive = false;

  /// What Vanguard AI learned before handing this caller over (helper only).
  Map<String, dynamic>? _handoverNotes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final cubit = context.read<VoiceCallCubit>();
      final matching = context.read<MatchingCubit>();
      final currentUserId =
          Supabase.instance.client.auth.currentUser?.id ?? 'mock-user';
      final uid = widget.room.getCurrentUserUid(currentUserId);

      final room = widget.room;
      final isRequester = currentUserId == room.requesterId;

      if (!isRequester) {
        matching.fetchHandoverNotes(room.requesterId).then((notes) {
          if (mounted && notes != null) setState(() => _handoverNotes = notes);
        });
      }

      debugPrint('┌─── [VoiceCall] Join Info ──────────────────────────────');
      debugPrint('│ role         : ${isRequester ? "REQUESTER" : "HELPER"}');
      debugPrint('│ currentUser  : $currentUserId');
      debugPrint('│ requesterId  : ${room.requesterId}');
      debugPrint('│ helperId     : ${room.helperId}');
      debugPrint('│ channel      : ${room.roomId}');
      debugPrint('│ myUid        : $uid');
      debugPrint('│ requesterUid : ${room.requesterUid}');
      debugPrint('│ helperUid    : ${room.helperUid}');
      debugPrint(
        '│ token        : ${room.agoraToken != null ? "set" : "null (token-less)"}',
      );
      debugPrint('└────────────────────────────────────────────────────────');

      // ── Sanity checks that catch the most common silent failures ──────────
      // Use AppConfig.agoraAppId which has --dart-define fallback, unlike
      // dotenv.env[] which only reads the loaded .env file.
      final appId = AppConfig.agoraAppId;
      if (appId.isEmpty) {
        debugPrint(
          '[VoiceCall] ❌ FLUTTER_AGORA_APP_ID is empty — '
          'check AppConfig.agoraAppId / .env file loading. '
          'This is the cause of Agora error -2 (ERR_INVALID_ARGUMENT).',
        );
      } else {
        debugPrint('[VoiceCall] ✓ appId loaded (${appId.length} chars)');
      }
      if (uid == 1) {
        debugPrint(
          '[VoiceCall] ⚠ uid=1 (fallback) — requesterUid/helperUid may not '
          'have been saved or parsed from the DB. Both sides joining with '
          'uid=1 will cause one to kick the other out of the channel.',
        );
      }
      if (room.roomId.isEmpty) {
        debugPrint('[VoiceCall] ❌ roomId is empty — channel name is missing');
      }
      // ─────────────────────────────────────────────────────────────────────

      await cubit.joinCall(
        appId,
        widget.room.agoraToken ?? '',
        widget.room.roomId,
        uid,
      );
    });
  }

  void _toggleSpeaker() {
    setState(() => _speakerOn = !_speakerOn);
    // Access the service through the cubit's service reference isn't public,
    // so we call the Agora engine directly via a helper on the service.
    // The cubit exposes the service indirectly — easiest is to re-use
    // the existing adjustPlaybackSignalVolume approach here.
    // For now, toggle is handled via a method we expose on the cubit.
    context.read<VoiceCallCubit>().setSpeaker(_speakerOn);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = context.watch<VoiceCallCubit>().state;

    // Derive connection label from both Agora join state and remote presence.
    final String statusLabel;
    final Color statusColor;
    if (state.error != null) {
      statusLabel = 'Error: ${state.error}';
      statusColor = theme.colorScheme.error;
    } else if (!state.isInCall) {
      statusLabel = 'Connecting…';
      statusColor = theme.hintColor;
    } else if (!state.remoteUserPresent) {
      statusLabel = state.elapsedSeconds > 40
          ? "The other person hasn't joined yet. You can end and try again."
          : 'Waiting for other person…';
      statusColor = theme.colorScheme.tertiary;
    } else {
      statusLabel = 'Connected';
      statusColor = theme.colorScheme.primary;
    }

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: const Text('Voice Call'),
        centerTitle: true,
        actions: [
          // Speaker toggle
          IconButton(
            icon: Icon(
              _speakerOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            ),
            tooltip: _speakerOn ? 'Speaker on' : 'Speaker off',
            onPressed: _toggleSpeaker,
          ),
          // Loopback test — tap to hear your own mic with ~2s delay.
          // If you hear yourself: mic + speaker both work.
          // If silent: mic or audio pipeline is broken.
          IconButton(
            icon: Icon(
              _loopbackActive ? Icons.loop : Icons.hearing,
              color: _loopbackActive ? theme.colorScheme.error : null,
            ),
            tooltip: _loopbackActive
                ? 'Stop mic test'
                : 'Test mic (hear yourself)',
            onPressed: () async {
              final cubit = context.read<VoiceCallCubit>();
              if (_loopbackActive) {
                await cubit.stopLoopbackTest();
                setState(() => _loopbackActive = false);
              } else {
                await cubit.startLoopbackTest();
                setState(() => _loopbackActive = true);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.call_end_rounded),
            color: theme.colorScheme.error,
            tooltip: 'End call',
            onPressed: () async {
              await context.read<VoiceCallCubit>().leaveCall();
              if (context.mounted) context.go('/home');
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

              // Call duration.
              Text(
                state.formattedTime,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 6),

              // Connection / remote-presence status.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.circle, size: 10, color: statusColor),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      statusLabel,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.hintColor,
                      ),
                    ),
                  ),
                ],
              ),

              // Speaker indicator pill — visible hint of current routing.
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _speakerOn
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _speakerOn
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      size: 14,
                      color: _speakerOn
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.hintColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _speakerOn ? 'Speaker' : 'Earpiece',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: _speakerOn
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.hintColor,
                      ),
                    ),
                  ],
                ),
              ),

              if (_handoverNotes != null) ...[
                const SizedBox(height: 20),
                _HandoverNotesCard(notes: _handoverNotes!),
              ],

              const SizedBox(height: 48),

              MicButton(
                theme: theme,
                isSpeaking: state.isSpeaking,
                onStart: () => context.read<VoiceCallCubit>().startSpeaking(),
                onStop: () => context.read<VoiceCallCubit>().stopSpeaking(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Notes from the AI assistant for the human helper, so the caller does not
/// have to repeat where they are and what is happening.
class _HandoverNotesCard extends StatelessWidget {
  const _HandoverNotesCard({required this.notes});

  final Map<String, dynamic> notes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final location = notes['location']?.toString();
    final hazard = notes['hazard_type']?.toString();
    final said = (notes['caller_said'] as List? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final advised = notes['ai_advised']?.toString();

    Widget row(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: value),
                ],
              ),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.smart_toy_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 6),
              Text(
                'Notes from Vanguard AI',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (location != null && location.isNotEmpty)
            row(Icons.place_outlined, 'Location', location),
          if (hazard != null && hazard.isNotEmpty)
            row(Icons.warning_amber_rounded, 'Emergency', hazard),
          if (said.isNotEmpty)
            row(Icons.record_voice_over_outlined, 'Caller said',
                said.map((s) => '"$s"').join('  ')),
          if (advised != null && advised.isNotEmpty)
            row(Icons.checklist_rounded, 'AI already advised', advised),
        ],
      ),
    );
  }
}
