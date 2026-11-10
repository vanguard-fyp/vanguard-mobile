import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/core/utils/phone_formatter.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_bottom_sheet.dart';

/// One trusted contact: initial avatar, name, relationship and number, with
/// one-tap call and edit. Swipe left (or tap → Delete) to remove, after a
/// confirmation.
class ContactCard extends StatelessWidget {
  final EmergencyContact c;

  const ContactCard({super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>(
      (cubit) => cubit.state.elderMode,
    );
    final palette = HomePalette.of(context);
    final radius = BorderRadius.circular(20);

    return Semantics(
      label: 'Contact ${c.name}, ${c.relationship}, ${displayPhone(c.phoneNumber)}',
      button: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: elderMode ? 14 : 10),
        child: Dismissible(
          key: Key(c.id),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => confirmDeleteContact(context, c),
          onDismissed: (_) =>
              context.read<EmergencyContactsCubit>().deleteContact(c.id),
          background: Container(
            decoration: BoxDecoration(
              color: AppColors.criticalBrick,
              borderRadius: radius,
            ),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 22),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.delete_outline_rounded, color: Colors.white),
                SizedBox(width: 6),
                Text(
                  'Delete',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          child: Material(
            color: palette.surface,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                _showContactActions(context);
              },
              child: Padding(
                padding: EdgeInsets.all(elderMode ? 16 : 12),
                child: Row(
                  children: [
                    Hero(
                      tag: 'contact_${c.id}',
                      child: Container(
                        width: elderMode ? 56 : 48,
                        height: elderMode ? 56 : 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: palette.disc,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          c.name.trim().isEmpty
                              ? '?'
                              : c.name.trim()[0].toUpperCase(),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: elderMode ? 22 : 19,
                            color: palette.discIcon,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: elderMode ? 14 : 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: elderMode ? 17 : 15,
                              fontWeight: FontWeight.w700,
                              color: palette.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Column(
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.person_rounded,
                                    size: 16,
                                    color: palette.inkSoft,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    c.relationship,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: elderMode ? 14 : 12.5,
                                      color: palette.inkSoft,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Icon(
                                    Icons.phone_rounded,
                                    size: 16,
                                    color: palette.inkSoft,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    displayPhone(c.phoneNumber),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: elderMode ? 14 : 12.5,
                                      color: palette.inkSoft,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          // Text(
                          //   [
                          //     if (c.relationship.trim().isNotEmpty)
                          //       c.relationship,
                          //     c.phoneNumber,
                          //   ].join(' · '),
                          //   maxLines: 1,
                          //   overflow: TextOverflow.ellipsis,
                          //   style: TextStyle(
                          //     fontSize: elderMode ? 14 : 12.5,
                          //     color: palette.inkSoft,
                          //   ),
                          // ),
                        ],
                      ),
                    ),
                    _RoundAction(
                      icon: Icons.call_rounded,
                      tooltip: 'Call ${c.name}',
                      onTap: () => launchUrl(
                        Uri(
                          scheme: 'tel',
                          path: c.phoneNumber.replaceAll(
                            RegExp(r'[^0-9+]'),
                            '',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _RoundAction(
                      icon: Icons.edit_rounded,
                      tooltip: 'Edit ${c.name}',
                      onTap: () =>
                          AddEditContactSheet.show(context, contact: c),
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

  void _showContactActions(BuildContext context) {
    final palette = HomePalette.of(context);
    Widget action(
      BuildContext ctx,
      IconData icon,
      String label, {
      Color? color,
      required VoidCallback onTap,
    }) => ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color == null ? palette.disc : color.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 20, color: color ?? palette.discIcon),
      ),
      title: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: color ?? palette.ink,
        ),
      ),
      onTap: () {
        HapticFeedback.selectionClick();
        Navigator.pop(ctx);
        onTap();
      },
    );

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  c.name,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
              ),
              action(
                ctx,
                Icons.call_rounded,
                'Call ${displayPhone(c.phoneNumber)}',
                onTap: () => launchUrl(
                  Uri(
                    scheme: 'tel',
                    path: c.phoneNumber.replaceAll(RegExp(r'[^0-9+]'), ''),
                  ),
                ),
              ),
              action(
                ctx,
                Icons.edit_rounded,
                'Edit contact',
                onTap: () => AddEditContactSheet.show(context, contact: c),
              ),
              action(
                ctx,
                Icons.delete_outline_rounded,
                'Delete contact',
                color: AppColors.criticalBrick,
                onTap: () async {
                  final confirmed = await confirmDeleteContact(context, c);
                  if (confirmed == true && context.mounted) {
                    context.read<EmergencyContactsCubit>().deleteContact(c.id);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks before removing [c]. Returns true only when the user confirms; the
/// caller does the deleting (so it happens exactly once).
Future<bool?> confirmDeleteContact(BuildContext context, EmergencyContact c) {
  final palette = HomePalette.of(context);
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.criticalBrick.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_remove_rounded,
                size: 26,
                color: AppColors.criticalBrick,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Remove ${c.name}?',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'They will no longer be texted when you send an SOS.',
              style: TextStyle(fontSize: 13.5, color: palette.inkSoft),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                Navigator.pop(ctx, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.criticalBrick,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Remove',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: TextButton.styleFrom(
                foregroundColor: palette.discIcon,
                minimumSize: const Size(double.infinity, 46),
              ),
              child: const Text(
                'Keep',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: palette.disc,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: SizedBox.square(
            dimension: 40,
            child: Icon(icon, size: 19, color: palette.discIcon),
          ),
        ),
      ),
    );
  }
}
