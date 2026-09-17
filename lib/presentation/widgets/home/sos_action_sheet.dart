import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_palette.dart';

/// Opens the SOS action sheet: one deliberate choice under calm, three help
/// paths under stress.
///
///  1. Alert my contacts — activates the panic overlay, which alerts the user's
///     saved emergency contacts with their live location.
///  2. Connect to a responder — opens the matching flow, where the user can
///     request a helper or offer to help someone.
///  3. Call nearby authorities — opens the emergency contacts directory.
Future<void> showSosActionSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HomePalette.of(context).background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => const _SosActionSheet(),
  );
}

class _SosActionSheet extends StatelessWidget {
  const _SosActionSheet();

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How can we help?',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose the fastest way to get help right now.',
              style: TextStyle(fontSize: 13.5, color: palette.inkSoft),
            ),
            const SizedBox(height: 20),
            _SosOption(
              icon: Icons.notifications_active_rounded,
              accent: AppColors.urgencyRed,
              title: 'Alert my contacts',
              subtitle: 'Send an SOS and your live location to your emergency contacts.',
              onTap: () {
                HapticFeedback.heavyImpact();
                Navigator.of(context).pop();
                context.read<HomeCubit>().setPanicMode(true);
              },
            ),
            const SizedBox(height: 12),
            _SosOption(
              icon: Icons.support_agent_rounded,
              accent: palette.accent,
              title: 'Connect to a responder',
              subtitle:
                  'Get matched with a nearby helper, or offer to help someone.',
              onTap: () {
                HapticFeedback.mediumImpact();
                Navigator.of(context).pop();
                context.push('/matching');
              },
            ),
            const SizedBox(height: 12),
            _SosOption(
              icon: Icons.local_hospital_rounded,
              accent: palette.accent,
              title: 'Call nearby authorities',
              subtitle: 'Reach hospitals, fire & rescue, police and relief hotlines near you.',
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).pop();
                context.push('/emergency-contacts');
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SosOption extends StatelessWidget {
  const _SosOption({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Semantics(
      button: true,
      label: title,
      hint: subtitle,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: accent, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.3,
                          color: palette.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
