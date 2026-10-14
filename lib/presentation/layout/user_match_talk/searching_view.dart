import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

class SearchingView extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Lottie.asset(
            'assets/lottie/loading.json',
            height: 280,
          ),
          const SizedBox(height: 20),
          Text(
            role == 'requester'
                ? 'Searching for nearby responders…'
                : 'Looking for citizens needing help…',
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            role != 'requester'
                ? 'Please stay on this screen while we route an incoming distress call.'
                : aiFallback
                ? 'If no responder connects within 10 seconds, Vanguard AI Assist will answer automatically.'
                : 'Connecting you to a human responder. Stay on this screen; you can return to AI Assist at any time.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.hintColor,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onCancel,
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Cancel Search'),
          ),
          if (!aiFallback && onBackToAI != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onBackToAI,
              icon: const Icon(Icons.smart_toy_outlined),
              label: const Text('Back to AI Assist'),
            ),
          ],
        ],
      ),
      // child: Column(
      //   mainAxisSize: MainAxisSize.min,
      //   children: [
      //     PulseLoader(color: theme.colorScheme.primary),
      //     const SizedBox(height: 24),
      //     Text(
      //       'Finding a ${role == 'requester' ? 'helper' : 'requester'}...',
      //       style: theme.textTheme.titleMedium,
      //       textAlign: TextAlign.center,
      //     ),
      //     const SizedBox(height: 24),
      //     TextButton(onPressed: onCancel, child: const Text('Cancel')),
      //   ],
      // ),
    );
  }
}
