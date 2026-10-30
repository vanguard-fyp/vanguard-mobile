import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/domain/agora/agora_provider.dart';
import 'package:vanguard_mobile/domain/agora/agora_state.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/domain/matching/matching_state.dart';

class VoiceCallPage extends StatefulWidget {
  final VoiceRoom room;
  const VoiceCallPage({super.key, required this.room});

  @override
  State<VoiceCallPage> createState() => _VoiceCallPageState();
}

class _VoiceCallPageState extends State<VoiceCallPage> {
  bool _speakerOn = true;

  /// What Vanguard AI learned before handing this caller over (helper only).
  Map<String, dynamic>? _handoverNotes;

  /// Set once this side is leaving, so the end-of-call prompt is not shown to
  /// the person who ended it.
  bool _leaving = false;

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

      await cubit.joinCall(
        appId,
        widget.room.agoraToken ?? '',
        widget.room.roomId,
        uid,
      );
    });
  }

  void _toggleSpeaker() {
    HapticFeedback.selectionClick();
    setState(() => _speakerOn = !_speakerOn);
    context.read<VoiceCallCubit>().setSpeaker(_speakerOn);
  }

  /// Asks before hanging up; ending here ends the call for the other person too.
  Future<void> _confirmEndCall() async {
    HapticFeedback.mediumImpact();
    final end = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End this call?'),
        content: const Text('The call will end for both of you.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.urgencyRed,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End call'),
          ),
        ],
      ),
    );
    if (end == true && mounted) await _leave(endForBoth: true);
  }

  Future<void> _leave({required bool endForBoth}) async {
    if (_leaving) return;
    _leaving = true;
    final matching = context.read<MatchingCubit>();
    final call = context.read<VoiceCallCubit>();
    if (endForBoth) {
      try {
        await matching.endCall(widget.room.roomId);
      } catch (e) {
        debugPrint('[VoiceCall] could not mark the room ended: $e');
      }
    }
    await call.leaveCall();
    if (mounted) context.go('/home');
  }

  /// The other person ended the call: leave the channel and offer to go back.
  Future<void> _onCallEnded() async {
    if (_leaving) return;
    _leaving = true;
    await context.read<VoiceCallCubit>().leaveCall();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Call ended'),
        content: const Text('The other person has ended the call.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final state = context.watch<VoiceCallCubit>().state;
    final currentUserId =
        Supabase.instance.client.auth.currentUser?.id ?? 'mock-user';
    final isRequester = currentUserId == widget.room.requesterId;

    final String statusLabel;
    final Color statusColor;
    if (state.error != null) {
      statusLabel = state.error!;
      statusColor = Theme.of(context).colorScheme.error;
    } else if (!state.isInCall) {
      statusLabel = 'Connecting…';
      statusColor = palette.inkSoft;
    } else if (!state.remoteUserPresent) {
      statusLabel = state.elapsedSeconds > 40
          ? "The other person hasn't joined yet. You can end and try again."
          : 'Waiting for the other person…';
      statusColor = palette.inkSoft;
    } else {
      statusLabel = 'Connected';
      statusColor = AppColors.successGreen;
    }

    return MultiBlocListener(
      listeners: [
        BlocListener<VoiceCallCubit, VoiceCallState>(
          listenWhen: (a, b) => !a.callEnded && b.callEnded,
          listener: (_, _) => _onCallEnded(),
        ),
        BlocListener<MatchingCubit, MatchingState>(
          listenWhen: (_, b) =>
              b.currentRoom?.roomId == widget.room.roomId &&
              b.currentRoom?.status == 'completed',
          listener: (context, _) => context.read<VoiceCallCubit>().markEnded(),
        ),
      ],
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_leaving) _confirmEndCall();
        },
        child: Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              child: Column(
                children: [
                  Text(
                    isRequester ? 'Responder' : 'Caller',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: palette.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    state.formattedTime,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: palette.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.circle, size: 8, color: statusColor),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          statusLabel,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13.5, color: statusColor),
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _Speaker(
                              talking: state.remoteUserPresent,
                              palette: palette,
                            ),
                            if (_handoverNotes != null) ...[
                              const SizedBox(height: 24),
                              _HandoverNotesCard(notes: _handoverNotes!),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CallControl(
                        icon: state.isSpeaking
                            ? Icons.mic_rounded
                            : Icons.mic_off_rounded,
                        label: state.isSpeaking ? 'Mute' : 'Unmute',
                        active: !state.isSpeaking,
                        palette: palette,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final cubit = context.read<VoiceCallCubit>();
                          state.isSpeaking
                              ? cubit.stopSpeaking()
                              : cubit.startSpeaking();
                        },
                      ),
                      _CallControl(
                        icon: Icons.call_end_rounded,
                        label: 'End',
                        danger: true,
                        palette: palette,
                        onTap: _confirmEndCall,
                      ),
                      _CallControl(
                        icon: _speakerOn
                            ? Icons.volume_up_rounded
                            : Icons.phone_in_talk_rounded,
                        label: _speakerOn ? 'Speaker' : 'Earpiece',
                        active: _speakerOn,
                        palette: palette,
                        onTap: _toggleSpeaker,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Speaker extends StatelessWidget {
  const _Speaker({required this.talking, required this.palette});

  final bool talking;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: talking
              ? palette.accent.withValues(alpha: 0.35)
              : palette.border,
          width: 6,
        ),
      ),
      child: CircleAvatar(
        radius: 56,
        backgroundColor: palette.accentSoft,
        child: Icon(Icons.person_rounded, size: 60, color: palette.accent),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.palette,
    this.active = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final HomePalette palette;
  final bool active;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final size = danger ? 72.0 : 62.0;
    final bg = danger
        ? AppColors.urgencyRed
        : active
        ? palette.ink
        : palette.surface;
    final fg = danger || active ? Colors.white : palette.ink;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: bg,
          shape: CircleBorder(
            side: danger || active
                ? BorderSide.none
                : BorderSide(color: palette.border),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, color: fg, size: danger ? 32 : 26),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: palette.inkSoft,
          ),
        ),
      ],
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
            row(
              Icons.record_voice_over_outlined,
              'Caller said',
              said.map((s) => '"$s"').join('  '),
            ),
          if (advised != null && advised.isNotEmpty)
            row(Icons.checklist_rounded, 'AI already advised', advised),
        ],
      ),
    );
  }
}
