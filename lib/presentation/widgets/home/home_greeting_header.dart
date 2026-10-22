import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/home/notification_bell.dart';

/// Home header: avatar, a time-of-day greeting and the user's name, with the
/// notification bell on the right. Sits directly on the page (no card) so the
/// navy SOS hero below is the first block of colour.
class HomeGreetingHeader extends StatelessWidget {
  const HomeGreetingHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final name = context.select<AuthCubit, String>(
      (c) => c.state.user?.displayNameOrEmail ?? 'there',
    );
    final profilePic = context.select<AuthCubit, String?>(
      (c) => c.state.user?.profileLink,
    );
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

    final fallback = Text(
      initial,
      style: TextStyle(
        color: palette.discIcon,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    );

    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette.disc,
            border: Border.all(color: palette.surface, width: 2),
          ),
          child: profilePic != null && profilePic.trim().isNotEmpty
              ? ClipOval(
                  child: Image.network(
                    profilePic,
                    width: 46,
                    height: 46,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback,
                  ),
                )
              : fallback,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome Back,',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: palette.inkSoft,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 21,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: palette.ink,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const NotificationBell(),
      ],
    );
  }
}
