import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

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
              'Get help now',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose how you want to reach people.',
              style: TextStyle(fontSize: 13.5, color: palette.inkSoft),
            ),
            const SizedBox(height: 16),
            _SosOption(
              icon: Icons.notifications_active_outlined,
              tone: AppTone.sos,
              title: 'Send an SOS alert',
              subtitle: 'Alert the response team and text your contacts with your location.',
              onTap: () {
                HapticFeedback.heavyImpact();
                Navigator.of(context).pop();
                context.read<HomeCubit>().setPanicMode(true);
              },
            ),
            const SizedBox(height: 10),
            _SosOption(
              icon: Icons.headset_mic_outlined,
              tone: AppTone.brand,
              title: 'Connect to a responder',
              subtitle: 'Talk to a nearby volunteer, or offer to help someone.',
              onTap: () {
                HapticFeedback.mediumImpact();
                Navigator.of(context).pop();
                context.push('/matching');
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
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final AppTone tone;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    // The urgent action is a navy card like the Home SOS hero (white text,
    // red disc); the other is a white card with the light-blue disc.
    final urgent = tone == AppTone.sos;
    final titleColor = urgent ? Colors.white : palette.ink;
    final subColor = urgent
        ? Colors.white.withValues(alpha: 0.75)
        : palette.inkSoft;
    return Semantics(
      button: true,
      label: title,
      hint: subtitle,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: urgent ? null : palette.surface,
            gradient: urgent
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: palette.hero,
                  )
                : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 12, 18),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: urgent ? AppColors.urgencyRed : palette.disc,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      color: urgent ? Colors.white : palette.discIcon,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: subColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: subColor),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
