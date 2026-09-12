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
            'Matching you now...',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text(
            'Please stay here',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.hintColor),
          ),
          const SizedBox(height: 24),
          TextButton(
            onPressed: onCancel,
            child: const Text('Cancel'),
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
