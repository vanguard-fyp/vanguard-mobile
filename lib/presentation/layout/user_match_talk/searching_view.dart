import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

class SearchingView extends StatelessWidget {
  final ThemeData theme;
  final String role;
  final VoidCallback onCancel;

  const SearchingView({
    super.key,
    required this.theme,
    required this.role,
    required this.onCancel,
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
            role == 'requester'
                ? 'If no responder connects within 10 seconds, Vanguard AI Assist will answer automatically.'
                : 'Please stay on this screen while we route an incoming distress call.',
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
