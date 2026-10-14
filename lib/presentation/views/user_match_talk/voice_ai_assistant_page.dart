import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vanguard_mobile/data/model/matching/ai_chat_message.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_provider.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';

/// Emergency AI Voice Call screen designed for high-stress disaster assistance.
///
/// Supports both Dynamic Light and Dark modes with real-time theme toggling,
/// interactive voice waveforms, call timer, and emergency text input sheet.
class AIVoiceAssistantPage extends StatefulWidget {
  final VoiceRoom? room;
  const AIVoiceAssistantPage({super.key, this.room});

  @override
  State<AIVoiceAssistantPage> createState() => _AIVoiceAssistantPageState();
}

class _AIVoiceAssistantPageState extends State<AIVoiceAssistantPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  Timer? _callTimer;
  int _secondsElapsed = 0;
  bool _speakerOn = true;
  bool? _isDarkModeOverride;

  late final AIAssistantCubit _assistant;
  late final MatchingCubit _matching;
  StreamSubscription<AIAssistantState>? _assistantSub;
  bool _handingOver = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    _assistant = context.read<AIAssistantCubit>()
      ..startSession(room: widget.room);
    _matching = context.read<MatchingCubit>();
    // "Let me talk to a person" said to the AI starts the same handover as the
    // Talk to a Human chip (after the AI has said it is connecting them).
    _assistantSub = _assistant.stream.listen((s) {
      if (s.handoverRequested && !_handingOver && mounted) _talkToHuman();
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
    _pulseController.dispose();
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

  void _openTextSheet(BuildContext context, bool isDark) {
    final textCtrl = TextEditingController();
    final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final inputBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final hintColor = isDark ? Colors.white38 : const Color(0xFF94A3B8);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            16 + MediaQuery.of(sheetCtx).viewInsets.bottom,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Type Emergency Question',
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: textCtrl,
                        autofocus: true,
                        style: TextStyle(color: textColor),
                        decoration: InputDecoration(
                          hintText: 'e.g. Flash flood trapped in car…',
                          hintStyle: TextStyle(color: hintColor),
                          filled: true,
                          fillColor: inputBg,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (val) {
                          final trimmed = val.trim();
                          if (trimmed.isNotEmpty) {
                            context.read<AIAssistantCubit>().sendTextMessage(
                              trimmed,
                            );
                            Navigator.pop(sheetCtx);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                      ),
                      icon: const Icon(Icons.send_rounded, color: Colors.white),
                      onPressed: () {
                        final trimmed = textCtrl.text.trim();
                        if (trimmed.isNotEmpty) {
                          context.read<AIAssistantCubit>().sendTextMessage(
                            trimmed,
                          );
                          Navigator.pop(sheetCtx);
                        }
                      },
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
    final systemIsDark = Theme.of(context).brightness == Brightness.dark;
    final isDark = _isDarkModeOverride ?? systemIsDark;

    final state = context.watch<AIAssistantCubit>().state;
    final notifier = context.read<AIAssistantCubit>();

    // Theme adaptive colors
    final bgGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F172A), Color(0xFF0A0E1A)],
          )
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF8FAFC), Color(0xFFEFF6FF)],
          );

    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white70 : const Color(0xFF64748B);
    final cardBg = isDark
        ? const Color(0xFF1E293B).withValues(alpha: 0.85)
        : Colors.white.withValues(alpha: 0.92);
    final cardBorder = isDark
        ? Colors.white12
        : Colors.black.withValues(alpha: 0.08);
    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.4)
        : Colors.black.withValues(alpha: 0.06);

    String statusText;
    Color statusColor;
    switch (state.status) {
      case AIAssistantStatus.listening:
        statusText = 'Listening to your voice…';
        statusColor = const Color(0xFFEF4444);
        break;
      case AIAssistantStatus.thinking:
        statusText = 'Analyzing situation…';
        statusColor = const Color(0xFF3B82F6);
        break;
      case AIAssistantStatus.speaking:
        statusText = 'Vanguard AI Speaking…';
        statusColor = const Color(0xFF10B981);
        break;
      default:
        statusText = 'Emergency AI Call Connected';
        statusColor = const Color(0xFF0D9488);
    }

    // Get last assistant message for live caption. Guard against the brief
    // first-build window where the cubit is still initialising and has no
    // messages yet (previously this threw "No element" → red error screen).
    String lastAssistantMessage = 'Connecting to Vanguard Emergency AI…';
    List<AICallPlace> lastPlaces = const [];
    if (state.messages.isNotEmpty) {
      final assistantMsgs = state.messages
          .where((m) => m.role == 'assistant')
          .toList();
      lastAssistantMessage = assistantMsgs.isNotEmpty
          ? assistantMsgs.last.content
          : state.messages.last.content;
      // Places belong to the latest reply only (hidden once the caller asks
      // something else).
      if (state.messages.last.role == 'assistant') {
        lastPlaces = state.messages.last.places;
      }
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: bgGradient),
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
                        border: Border.all(color: cardBorder),
                        boxShadow: [
                          BoxShadow(
                            color: shadowColor,
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF10B981),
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
                      icon: Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: textColor,
                      ),
                      tooltip: 'Type Emergency Query',
                      onPressed: () => _openTextSheet(context, isDark),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // Header info
              Text(
                'Vanguard Emergency AI',
                style: GoogleFonts.inter(
                  color: textColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                  letterSpacing: -0.3,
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
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.6),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    statusText,
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),

              // Central Animated Voice Call Waveform Orb. It fills the space
              // left over and scales down when the caption / place cards need
              // room, so the screen never overflows.
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 250,
                      height: 250,
                      child: AnimatedBuilder(
                        animation: _pulseController,
                        builder: (context, child) {
                          final scale = 1.0 + (_pulseController.value * 0.12);
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              // Outer pulse ring
                              Container(
                                width: 220 * scale,
                                height: 220 * scale,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: statusColor.withValues(alpha: 0.08),
                                  border: Border.all(
                                    color: statusColor.withValues(alpha: 0.25),
                                    width: 2,
                                  ),
                                ),
                              ),
                              // Middle pulse ring
                              Container(
                                width:
                                    170 *
                                    (1.0 + (_pulseController.value * 0.08)),
                                height:
                                    170 *
                                    (1.0 + (_pulseController.value * 0.08)),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: statusColor.withValues(
                                    alpha: isDark ? 0.15 : 0.12,
                                  ),
                                ),
                              ),
                              // Center Orb
                              Container(
                                width: 120,
                                height: 120,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      statusColor,
                                      isDark
                                          ? const Color(0xFF1E1B4B)
                                          : const Color(0xFF2563EB),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: statusColor.withValues(
                                        alpha: isDark ? 0.4 : 0.28,
                                      ),
                                      blurRadius: 24,
                                      spreadRadius: 4,
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Icon(
                                    state.status == AIAssistantStatus.listening
                                        ? Icons.mic_rounded
                                        : (state.status ==
                                                  AIAssistantStatus.speaking
                                              ? Icons.volume_up_rounded
                                              : Icons.smart_toy_rounded),
                                    color: Colors.white,
                                    size: 48,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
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
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: cardBorder),
                  boxShadow: [
                    BoxShadow(
                      color: shadowColor,
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  child: Text(
                    lastAssistantMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 14,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                    ),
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
                    itemBuilder: (_, i) => _PlaceCard(
                      place: lastPlaces[i],
                      isBest: i == 0,
                      isDark: isDark,
                    ),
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
                      icon: '🧑‍🚒',
                      label: _handingOver ? 'Connecting…' : 'Talk to a Human',
                      isDark: isDark,
                      onTap: _talkToHuman,
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: '🌊',
                      label: 'Flood Safety',
                      isDark: isDark,
                      onTap: () => notifier.sendTextMessage(
                        'I am in a flood area. What are my immediate evacuation steps?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: '🏥',
                      label: 'First Aid CPR',
                      isDark: isDark,
                      onTap: () => notifier.sendTextMessage(
                        'How do I stop severe bleeding or perform emergency CPR?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: '🏕️',
                      label: 'Nearest Shelter',
                      isDark: isDark,
                      onTap: () => notifier.sendTextMessage(
                        'Where are the nearest evacuation shelters?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: '🚑',
                      label: 'Nearest Hospital',
                      isDark: isDark,
                      onTap: () => notifier.sendTextMessage(
                        'Where is the nearest hospital?',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CallQuickChip(
                      icon: '📞',
                      label: 'Hotlines (999)',
                      isDark: isDark,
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
                  children: [
                    // Speaker toggle
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: isDark
                                ? (_speakerOn
                                      ? const Color(0xFF334155)
                                      : const Color(0xFF1E293B))
                                : (_speakerOn
                                      ? const Color(0xFFE2E8F0)
                                      : const Color(0xFFF1F5F9)),
                            padding: const EdgeInsets.all(16),
                          ),
                          icon: Icon(
                            _speakerOn
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            size: 26,
                          ),
                          onPressed: () {
                            setState(() => _speakerOn = !_speakerOn);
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
                              color: Color(0xFFEF4444),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x66EF4444),
                                  blurRadius: 18,
                                  spreadRadius: 2,
                                ),
                              ],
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
                          'End Call',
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
                                ? const Color(0xFFEF4444)
                                : (isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0)),
                            padding: const EdgeInsets.all(16),
                          ),
                          icon: Icon(
                            state.status == AIAssistantStatus.listening
                                ? Icons.mic_rounded
                                : Icons.mic_none_rounded,
                            color: state.status == AIAssistantStatus.listening
                                ? Colors.white
                                : (isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A)),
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
                              : 'Talk (Mic)',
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
  const _PlaceCard({
    required this.place,
    required this.isBest,
    required this.isDark,
  });

  final AICallPlace place;
  final bool isBest;
  final bool isDark;

  Future<void> _navigate() => launchUrl(
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${place.lat},${place.lng}',
      'travelmode': 'driving',
    }),
    mode: LaunchMode.externalApplication,
  );

  @override
  Widget build(BuildContext context) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final muted = isDark ? Colors.white70 : const Color(0xFF64748B);
    final safetyColor = switch (place.safetyLevel) {
      'Safe' => const Color(0xFF10B981),
      'Caution' => const Color(0xFFF59E0B),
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
          color: const Color(0xFF2563EB),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        );

    return Container(
      width: 250,
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.9)
            : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isBest
              ? const Color(0xFF2563EB)
              : (isDark ? Colors.white12 : Colors.black12),
          width: isBest ? 1.5 : 1,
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
          action(Icons.directions_rounded, 'Navigate', _navigate),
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
    required this.isDark,
    required this.onTap,
  });

  final String icon;
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Text(icon, style: const TextStyle(fontSize: 14)),
      label: Text(
        label,
        style: TextStyle(
          color: isDark ? Colors.white : const Color(0xFF0F172A),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      side: BorderSide(
        color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.08),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      onPressed: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}
