import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_bloc/flutter_bloc.dart";
import "package:vanguard_mobile/core/theme/app_colors.dart";
import "package:vanguard_mobile/core/theme/app_tints.dart";
import "package:vanguard_mobile/core/theme/home_palette.dart";
import "package:vanguard_mobile/domain/matching/matching_cubit.dart";
import "package:vanguard_mobile/presentation/layout/user_match_talk/matching_zone.dart";

/// Role choice for "Connect to a responder": ask for help or offer it.
/// Two tinted tiles: red for asking, green for offering.
class IdleView extends StatelessWidget {
  final ThemeData theme;
  final bool isDark;

  const IdleView({super.key, required this.theme, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(),
            const Center(child: MatchingZone(active: false)),
            const SizedBox(height: 24),
            Text(
              'Talk to a real person',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'We connect you by voice with someone nearby.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: palette.inkSoft),
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: _RoleTile(
                    icon: Icons.sos_outlined,
                    tone: AppTone.sos,
                    title: 'I need help',
                    subtitle: 'Get a nearby responder on the line',
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      context.read<MatchingCubit>().startMatching('requester');
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _RoleTile(
                    icon: Icons.volunteer_activism_outlined,
                    tone: AppTone.aid,
                    title: 'I can help',
                    subtitle: 'Be ready for someone who needs you',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      context.read<MatchingCubit>().startMatching('helper');
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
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
    // "I need help" is the urgent choice: a navy card like the SOS hero, with
    // a red disc. "I can help" is a white card with the light-blue disc.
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
            child: SizedBox(
              height: 156,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: urgent ? AppColors.urgencyRed : palette.disc,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        icon,
                        color: urgent ? Colors.white : palette.discIcon,
                        size: 24,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: subColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
