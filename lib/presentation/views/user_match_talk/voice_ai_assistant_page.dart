import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/map/map_focus.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_provider.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';
import 'package:vanguard_mobile/domain/edge_ai/edge_ai_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/ai_text.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/map/location_map_actions.dart';
import 'package:vanguard_mobile/presentation/widgets/paint/voice_orb.dart';

/// Emergency AI Voice Call screen designed for high-stress disaster assistance.
///
/// Uses the app palette in light and dark: a navy orb with light-blue pulse
/// rings (as on the responder matching screen), white caption and place
/// cards, and red only for recording and ending the call.
class AIVoiceAssistantPage extends StatefulWidget {
  final VoiceRoom? room;
  const AIVoiceAssistantPage({super.key, this.room});

  @override
  State<AIVoiceAssistantPage> createState() => _AIVoiceAssistantPageState();
}

class _AIVoiceAssistantPageState extends State<AIVoiceAssistantPage> {
  Timer? _callTimer;
  int _secondsElapsed = 0;
  bool _speakerOn = true;

  late final AIAssistantCubit _assistant;
  late final MatchingCubit _matching;
  StreamSubscription<AIAssistantState>? _assistantSub;
  bool _handingOver = false;

  @override
  void initState() {
    super.initState();

    _assistant = context.read<AIAssistantCubit>()
      ..startSession(room: widget.room);
    _matching = context.read<MatchingCubit>();
    // "Let me talk to a person" said to the AI starts the same handover as the
    // Talk to a Human chip (after the AI has said it is connecting them).
    _assistantSub = _assistant.stream.listen((s) {
      if (s.handoverRequested && !_handingOver && mounted) _talkToHuman();
      // Mic / speech failures (e.g. no internet for the phone's recogniser)
      // would otherwise leave the mic silently doing nothing.
      final error = s.error;
      if (error != null && mounted) {
        showCustomSnackbar(context, error, isError: true);
      }
    });

    _callTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() => _secondsElapsed++);
    });
  }

  @override
  void dispose() {
    // Covers every exit (End Call, back button, Android system back): the AI
    // session summary is written and the AI room closed. No-op after handover.
    if (!_handingOver) {
      _assistant.endSession();
      final room = widget.room;
      if (room != null) _matching.closeAIRoom(room.roomId);
    }
    _assistantSub?.cancel();
    _callTimer?.cancel();
    super.dispose();
  }

  /// Hands the caller over to a human: records the handover with the details
  /// the AI collected, closes the AI room, and re-queues the caller for a
  /// human responder (without the AI fallback) on the matching screen.
  Future<void> _talkToHuman() async {
    if (_handingOver) return;
    setState(() => _handingOver = true);
    HapticFeedback.mediumImpact();

    await _assistant.handOverToHuman();
    final room = widget.room;
    if (room != null) await _matching.closeAIRoom(room.roomId);
    if (!mounted) return;

    _matching.startMatching('requester', aiFallback: false);
    context.go('/matching');
  }

  String get _formattedDuration {
    final mins = (_secondsElapsed ~/ 60).toString().padLeft(2, '0');
    final secs = (_secondsElapsed % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _openTextSheet(BuildContext context) {
    final textCtrl = TextEditingController();
    final palette = HomePalette.of(context);

    void send(BuildContext sheetCtx) {
      final trimmed = textCtrl.text.trim();
      if (trimmed.isEmpty) return;
      context.read<AIAssistantCubit>().sendTextMessage(trimmed);
      Navigator.pop(sheetCtx);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: palette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            16 + MediaQuery.of(sheetCtx).viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Type your question',
                  style: TextStyle(
                    color: palette.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Useful when it is too loud or unsafe to speak.',
                  style: TextStyle(color: palette.inkSoft, fontSize: 13.5),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: textCtrl,
                        autofocus: true,
                        style: TextStyle(color: palette.ink),
                        textInputAction: TextInputAction.send,
                        decoration: InputDecoration(
                          hintText: 'e.g. Trapped in my car, water rising',
                          hintStyle: TextStyle(color: palette.inkSoft),
                          filled: true,
                          fillColor: palette.surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => send(sheetCtx),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: palette.primary,
                        fixedSize: const Size(52, 52),
                      ),
                      tooltip: 'Send',
                      icon: const Icon(Icons.send_rounded, color: Colors.white),
                      onPressed: () => send(sheetCtx),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    final state = context.watch<AIAssistantCubit>().state;
    final notifier = context.read<AIAssistantCubit>();

    final textColor = palette.ink;
    final textMuted = palette.inkSoft;
    final cardBg = palette.surface;

    String statusText;
    Color statusColor;
    switch (state.status) {
      case AIAssistantStatus.listening:
        // Offline recording has no auto end-of-speech; the tap ends it.
        statusText = notifier.isRecordingOffline
            ? 'Listening… tap the mic when done'
            : 'Listening…';
        statusColor = AppColors.urgencyRed;
        break;
      case AIAssistantStatus.thinking:
        statusText = 'Thinking…';
        statusColor = palette.discIcon;
        break;
      case AIAssistantStatus.speaking:
        statusText = 'Vanguard AI is speaking';
        statusColor = AppColors.successGreen;
        break;
      default:
        statusText = 'Connected';
        statusColor = AppColors.successGreen;
    }
    final edgeAi = context.watch<EdgeAiCubit>().state;

    // Get last assistant message for live caption. Guard against the brief
    // first-build window where the cubit is still initialising and has no
    // messages yet (previously this threw "No element" → red error screen).
    String lastAssistantMessage = 'Connecting to Vanguard Emergency AI…';
    List<AICallPlace> lastPlaces = const [];
    var lastOnDevice = false;
    List<String> lastSources = const [];
    if (state.messages.isNotEmpty) {
      final assistantMsgs = state.messages
          .where((m) => m.role == 'assistant')
          .toList();
      lastAssistantMessage = assistantMsgs.isNotEmpty
          ? assistantMsgs.last.content
          : state.messages.last.content;
      if (assistantMsgs.isNotEmpty) {
        lastOnDevice = assistantMsgs.last.onDevice;
        lastSources = assistantMsgs.last.sources;
        // Streaming has started but no token has arrived yet.
        if (lastAssistantMessage.isEmpty) {
          lastAssistantMessage = 'Checking the safety guides on your phone…';
        }
      }
      // Places belong to the latest reply only (hidden once the caller asks
      // something else).
      if (state.messages.last.role == 'assistant') {
        lastPlaces = state.messages.last.places;
      }
    }

    return Scaffold(
      backgroundColor: palette.background,
      body: Container(
        color: palette.background,
        child: SafeArea(
          child: Column(
            children: [
              // Top Bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.chevron_left, color: textColor),
                      onPressed: () {
                        notifier.endSession();
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/home');
                        }
                      },
                    ),
                    const Spacer(),

                    // Duration Timer Pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.successGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _formattedDuration,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),

                    // Text Sheet Button
                    IconButton(
                      icon: Icon(Icons.keyboard_alt_outlined, color: textColor),
                      tooltip: 'Type instead',
                      onPressed: () => _openTextSheet(context),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // Header info
              Text(
                'Vanguard AI',
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    lastOnDevice && state.status == AIAssistantStatus.idle
                        ? 'Offline · answering on your phone'
                        : statusText,
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (edgeAi.isPreparing) ...[
                const SizedBox(height: 4),
                Text(
                  'Preparing offline mode · ${edgeAi.overallProgress}%',
                  style: TextStyle(color: textMuted, fontSize: 12),
                ),
              ],

              // The AI's presence: a particle orb that reacts to the call
              // state. It fills the space left over and scales down when the
              // caption / place cards need room, so the screen never overflows.
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: VoiceOrb(status: state.status, size: 280),
                  ),
                ),
              ),

              // Live Caption Card
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.all(16),
                constraints: const BoxConstraints(maxHeight: 130),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      AiText(
                        lastAssistantMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 14,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      // On-device replies name the guide sections they used.
                      if (lastOnDevice && lastSources.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'From Vanguard guides: ${lastSources.join(', ')}',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: textMuted, fontSize: 11.5),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              if (lastPlaces.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 60,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: lastPlaces.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, i) =>
                        _PlaceCard(place: lastPlaces[i], isBest: i == 0),
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Quick Emergency Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _CallQuickChip(
                      icon: Icons.support_agent_rounded,
                      label: _handingOver ? 'Connecting…' : 'Talk to a person',
                      onTap: _talkToHuman,
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: Icons.flood_rounded,
                      label: 'Flood safety',
                      onTap: () => notifier.sendTextMessage(
                        'I am in a flood area. What are my immediate evacuation steps?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: Icons.healing_rounded,
                      label: 'First aid',
                      onTap: () => notifier.sendTextMessage(
                        'How do I stop severe bleeding or perform emergency CPR?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: Icons.night_shelter_rounded,
                      label: 'Nearest shelter',
                      onTap: () => notifier.sendTextMessage(
                        'Where are the nearest evacuation shelters?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: Icons.local_hospital_rounded,
                      label: 'Nearest hospital',
                      onTap: () => notifier.sendTextMessage(
                        'Where is the nearest hospital?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: Icons.call_rounded,
                      label: 'Hotlines',
                      onTap: () => notifier.sendTextMessage(
                        'Give me emergency hotlines for Police, Bomba, and APM.',
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Call Action Controls (Mic, End Call, Speaker)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Speaker toggle
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: _speakerOn
                                ? palette.disc
                                : palette.surface,
                            padding: const EdgeInsets.all(16),
                          ),
                          icon: Icon(
                            _speakerOn
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            color: palette.discIcon,
                            size: 26,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _speakerOn = !_speakerOn);
                            // Muted: replies still show, but are not read aloud.
                            notifier.setVoiceMuted(!_speakerOn);
                          },
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _speakerOn ? 'Speaker' : 'Muted',
                          style: TextStyle(color: textMuted, fontSize: 12),
                        ),
                      ],
                    ),

                    // End Call Button (Large Red)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.heavyImpact();
                            notifier.endSession();
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/home');
                            }
                          },
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.urgencyRed,
                            ),
                            child: const Icon(
                              Icons.call_end_rounded,
                              color: Colors.white,
                              size: 34,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'End call',
                          style: TextStyle(color: textMuted, fontSize: 12),
                        ),
                      ],
                    ),

                    // Mic Push-to-Talk Toggle
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor:
                                state.status == AIAssistantStatus.listening
                                ? AppColors.urgencyRed
                                : palette.disc,
                            padding: const EdgeInsets.all(16),
                          ),
                          icon: Icon(
                            state.status == AIAssistantStatus.listening
                                ? Icons.mic_rounded
                                : Icons.mic_none_rounded,
                            color: state.status == AIAssistantStatus.listening
                                ? Colors.white
                                : palette.discIcon,
                            size: 26,
                          ),
                          onPressed: () {
                            HapticFeedback.heavyImpact();
                            notifier.toggleListening();
                          },
                        ),
                        const SizedBox(height: 6),
                        Text(
                          state.status == AIAssistantStatus.listening
                              ? 'Listening'
                              : 'Talk',
                          style: TextStyle(color: textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// A real nearby place suggested by the AI: one compact row with directions
/// and (when known) call buttons.
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place, required this.isBest});

  final AICallPlace place;
  final bool isBest;

  /// Routes to the place on our own map (hazard overlays visible).
  void _showRoute(BuildContext context) => context.go(
    MapFocus(
      point: LatLng(place.lat, place.lng),
      name: place.name,
      route: true,
    ).toLocation(),
  );

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final textColor = palette.ink;
    final muted = palette.inkSoft;
    final safetyColor = switch (place.safetyLevel) {
      'Safe' => AppTint.of(context, AppTone.aid).ink,
      'Caution' => AppTint.of(context, AppTone.caution).ink,
      _ => muted,
    };
    final facts = [
      if (place.distanceKm != null)
        '${place.distanceKm!.toStringAsFixed(1)} km',
      if (place.etaMinutes != null) '${place.etaMinutes} min',
      ?place.safetyLevel,
    ].join(' · ');
    final hasPhone = place.phone != null && place.phone!.isNotEmpty;

    Widget action(IconData icon, String tooltip, VoidCallback onTap) =>
        IconButton(
          onPressed: onTap,
          tooltip: tooltip,
          icon: Icon(icon, size: 20),
          color: palette.discIcon,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        );

    return Container(
      width: 250,
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isBest ? palette.discIcon : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                if (facts.isNotEmpty)
                  Text(
                    facts,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: safetyColor, fontSize: 11.5),
                  ),
              ],
            ),
          ),
          action(
            Icons.directions_rounded,
            'Route on map',
            () => _showRoute(context),
          ),
          action(
            Icons.open_in_new_rounded,
            'Navigate with Google Maps',
            () => openExternalDirections(place.lat, place.lng),
          ),
          if (hasPhone)
            action(
              Icons.call_rounded,
              'Call',
              () => launchUrl(Uri(scheme: 'tel', path: place.phone)),
            ),
        ],
      ),
    );
  }
}

class _CallQuickChip extends StatelessWidget {
  const _CallQuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return ActionChip(
      avatar: Icon(icon, size: 16, color: palette.discIcon),
      label: Text(
        label,
        style: TextStyle(
          color: palette.ink,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: palette.surface,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      onPressed: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}
