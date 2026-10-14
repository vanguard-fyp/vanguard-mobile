import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';

import 'package:vanguard_mobile/presentation/views/user_home/medical_info_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/voice_message_page.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

class QuickActionsRow extends StatelessWidget {
  const QuickActionsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final actions = <_QuickAction>[
      _QuickAction(
        icon: Icons.medical_information_rounded,
        label: 'Medical\nInfo',
        iconColor: const Color(0xFF0891B2), // cyan-600
        bgColor: const Color(0xFFE0F2FE), // sky-100
        onTap: () => Navigator.of(
          context,
          rootNavigator: true,
        ).push(MaterialPageRoute(builder: (_) => const MedicalInfoPage())),
      ),
      _QuickAction(
        icon: Icons.mic_rounded,
        label: 'Voice\nMessage',
        iconColor: const Color(0xFF7C3AED), // violet-700
        bgColor: const Color(0xFFEDE9FE), // violet-100
        onTap: () => Navigator.of(
          context,
          rootNavigator: true,
        ).push(MaterialPageRoute(builder: (_) => const VoiceMessagePage())),
      ),
      _QuickAction(
        icon: Icons.volunteer_activism_rounded,
        label: 'Request\nHelp',
        // Calm aid green: asking for help is not an alarm, and orange sat too
        // close to the SOS red right beside it.
        iconColor: AppColors.successGreen,
        iconColorDark: AppColors.successGreenDark,
        bgColor: const Color(0xFFE3F1EA),
        onTap: () => context.push('/request-help'),
      ),
      _QuickAction(
        icon: Icons.smart_toy_rounded,
        label: 'AI\nAssist',
        iconColor: const Color(0xFF2563EB), // blue-600
        bgColor: const Color(0xFFDBEAFE), // blue-100
        // Create the AI voice room first so the call is persisted and can be
        // closed / handed over like a matched call.
        onTap: () async {
          final room = await context.read<MatchingCubit>().openAIRoom();
          if (context.mounted) context.push('/ai-assist', extra: room);
        },
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          Expanded(child: actions[i]),
          if (i != actions.length - 1) const SizedBox(width: 10),
        ],
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.iconColor,
    required this.bgColor,
    this.iconColorDark,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color iconColor;
  final Color bgColor;

  /// Lighter icon tone for dark mode when [iconColor] is too deep on navy.
  final Color? iconColorDark;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedIcon = isDark ? (iconColorDark ?? iconColor) : iconColor;
    final resolvedBg = isDark ? resolvedIcon.withValues(alpha: 0.15) : bgColor;

    return Semantics(
      button: true,
      label: label.replaceAll('\n', ' '),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: resolvedBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: resolvedIcon, size: 24),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
