import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';

import 'package:vanguard_mobile/presentation/views/user_home/medical_info_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/voice_message_page.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// "Quick access": one white panel holding the four actions as light-blue
/// icon discs, so they read as one group rather than four separate tiles.
class QuickActionsRow extends StatelessWidget {
  const QuickActionsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final actions = <_QuickAction>[
      _QuickAction(
        icon: Icons.medical_information_rounded,
        label: 'Medical\nInfo',
        onTap: () => Navigator.of(
          context,
          rootNavigator: true,
        ).push(MaterialPageRoute(builder: (_) => const MedicalInfoPage())),
      ),
      _QuickAction(
        icon: Icons.mic_rounded,
        label: 'Voice\nMessage',
        onTap: () => Navigator.of(
          context,
          rootNavigator: true,
        ).push(MaterialPageRoute(builder: (_) => const VoiceMessagePage())),
      ),
      _QuickAction(
        icon: Icons.volunteer_activism_rounded,
        label: 'Request\nHelp',
        onTap: () => context.push('/request-help'),
      ),
      _QuickAction(
        icon: Icons.smart_toy_rounded,
        label: 'AI\nAssist',
        // Create the AI voice room first so the call is persisted and can be
        // closed / handed over like a matched call.
        onTap: () async {
          final room = await context.read<MatchingCubit>().openAIRoom();
          if (context.mounted) context.push('/ai-assist', extra: room);
        },
      ),
    ];

    final palette = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick access',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final a in actions) Expanded(child: a)],
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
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
    return Semantics(
      button: true,
      label: label.replaceAll('\n', ' '),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.disc,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: palette.discIcon, size: 24),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
