import 'dart:async';

import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/layout/user_match_talk/matching_zone.dart';

/// Searching state of "Connect to a responder": the matching zone pulses
/// around the user, with what is happening, how long it has been, and a way
/// out.
class SearchingView extends StatefulWidget {
  final ThemeData theme;
  final String role;
  final VoidCallback onCancel;

  /// Whether the AI answers automatically after 10 s (see MatchingState).
  final bool aiFallback;

  /// Shown when [aiFallback] is off, so a caller waiting for a human can go
  /// back to the AI assistant instead.
  final VoidCallback? onBackToAI;

  const SearchingView({
    super.key,
    required this.theme,
    required this.role,
    required this.onCancel,
    this.aiFallback = true,
    this.onBackToAI,
  });

  @override
  State<SearchingView> createState() => _SearchingViewState();
}

class _SearchingViewState extends State<SearchingView> {
  final _started = DateTime.now();
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    // Re-render every second for the elapsed-time label.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String get _elapsed {
    final d = DateTime.now().difference(_started);
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final requester = widget.role == 'requester';
    final title = requester
        ? 'Finding a responder near you'
        : 'Waiting for someone who needs help';
    final detail = !requester
        ? 'Keep this screen open. You will be connected as soon as someone asks for help.'
        : widget.aiFallback
        ? 'If no one answers within 10 seconds, Vanguard AI picks up.'
        : 'Connecting you to a person. You can go back to AI Assist at any time.';

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(),
            Center(
              child: MatchingZone(
                active: true,
                icon: requester
                    ? Icons.person_rounded
                    : Icons.volunteer_activism_rounded,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _elapsed,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: palette.discIcon,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: palette.inkSoft,
              ),
            ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: widget.onCancel,
              icon: const Icon(Icons.close_rounded),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.discIcon,
                minimumSize: const Size(double.infinity, 52),
                side: BorderSide(color: palette.discIcon, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              label: const Text(
                'Cancel search',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            if (!widget.aiFallback && widget.onBackToAI != null) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: widget.onBackToAI,
                icon: const Icon(Icons.smart_toy_outlined),
                label: const Text('Back to AI Assist'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
