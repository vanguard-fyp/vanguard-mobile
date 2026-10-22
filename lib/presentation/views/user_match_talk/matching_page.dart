import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/domain/matching/matching_state.dart';
import 'package:vanguard_mobile/presentation/layout/user_match_talk/idle_view.dart';
import 'package:vanguard_mobile/presentation/layout/user_match_talk/searching_view.dart';

/// The "Connect to a Responder" screen.
///
/// When idle it shows the role choice ([IdleView]): the user can request help
/// ("I need help") or offer to help ("I want to help"). Once matching starts it
/// swaps to [SearchingView], and on a match navigates to the voice call (human)
/// or AI assistant page.
class MatchingPage extends StatelessWidget {
  const MatchingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final palette = HomePalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Connect to a responder',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => context.go('/home'),
        ),
      ),
      body: SizedBox.expand(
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
                        aiFallback: state.aiFallback,
                        onBackToAI: () async {
                          final cubit = context.read<MatchingCubit>();
                          await cubit.cancelMatching();
                          await cubit.startAiAssistant();
                        },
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
