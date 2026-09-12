import "package:flutter/material.dart";
import "package:flutter_bloc/flutter_bloc.dart";
import "package:lottie/lottie.dart";
import "package:vanguard_mobile/domain/matching/matching_cubit.dart";

class IdleView extends StatelessWidget {
  final ThemeData theme;
  final bool isDark;

  const IdleView({super.key, required this.theme, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        mainAxisSize: MainAxisSize.min,
        children: [
          Lottie.asset('assets/lottie/chat_lottie.json', height: 280),
          const SizedBox(height: 20),
          Text(
            'Instant Matching',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Connect people who need help with those who can help',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () =>
                  context.read<MatchingCubit>().startMatching('requester'),
              child: const Text('I NEED HELP'),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () =>
                  context.read<MatchingCubit>().startMatching('helper'),
              child: Text(
                'I WANT TO HELP',
                style: TextStyle(color: theme.colorScheme.onSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
