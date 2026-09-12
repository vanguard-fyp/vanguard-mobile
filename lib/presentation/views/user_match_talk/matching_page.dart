import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/domain/matching/matching_state.dart';
import 'package:vanguard_mobile/presentation/layout/user_match_talk/idle_view.dart';
import 'package:vanguard_mobile/presentation/layout/user_match_talk/searching_view.dart';

class MatchingPage extends StatelessWidget {
  const MatchingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Find a Match'),
        leading: GestureDetector(
          child: const Icon(Icons.chevron_left),
          onTap: () => context.go('/home'),
        ),
      ),
      body: Center(
        child: BlocListener<MatchingCubit, MatchingState>(
          listener: (context, state) {
            final room = state.currentRoom;
            if (room == null) return;

            if (room.isAI == true) {
              context.go('/ai-voice', extra: room);
            } else {
              context.go('/voice-call', extra: room);
            }
          },
          child: BlocBuilder<MatchingCubit, MatchingState>(
            builder: (context, state) {
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: state.isSearching
                    ? SearchingView(
                        theme: theme,
                        role: state.role ?? 'requester',
                        onCancel: () =>
                            context.read<MatchingCubit>().cancelMatching(),
                      )
                    : IdleView(theme: theme, isDark: isDark),
              );
            },
          ),
        ),
      ),
    );
  }
}
