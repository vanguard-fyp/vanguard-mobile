import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

import 'package:vanguard_mobile/domain/announcement/announcement_cubit.dart';

/// App-bar bell that opens the notifications page and shows a small count badge
/// with the number of unread announcements ([AnnouncementCubit]).
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return BlocBuilder<AnnouncementCubit, AnnouncementState>(
      buildWhen: (a, b) => a.unreadCount != b.unreadCount,
      builder: (context, state) {
        final count = state.unreadCount;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: palette.surface,
              shape: CircleBorder(side: BorderSide(color: palette.border)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => context.push('/notifications'),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    Icons.notifications_none_rounded,
                    color: palette.discIcon,
                    size: 22,
                  ),
                ),
              ),
            ),
            if (count > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  constraints: const BoxConstraints(minWidth: 16),
                  decoration: BoxDecoration(
                    color: AppColors.urgencyRed,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.surface, width: 1.5),
                  ),
                  child: Text(
                    count > 9 ? '9+' : '$count',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
