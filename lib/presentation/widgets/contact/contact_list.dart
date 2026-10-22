import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/contact_card.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_bottom_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_error.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/empty_contact.dart';

/// Trusted people who get the SOS text: a short explainer, the contact
/// cards, and a navy "Add contact" button pinned at the bottom.
class ContactList extends StatefulWidget {
  const ContactList({super.key});

  @override
  State<ContactList> createState() => _ContactListState();
}

class _ContactListState extends State<ContactList> {
  @override
  void initState() {
    super.initState();
    // Reload now that the user is authenticated (the provider's initial load
    // at app start runs before sign-in, so it returns nothing).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<EmergencyContactsCubit>().loadContacts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>(
      (cubit) => cubit.state.elderMode,
    );
    final state = context.watch<EmergencyContactsCubit>().state;
    final palette = HomePalette.of(context);
    final hasContacts = state.contacts.isNotEmpty;

    final Widget body;
    if (state.isLoading && !hasContacts) {
      body = const Center(child: CircularProgressIndicator());
    } else if (state.error != null && !hasContacts) {
      body = const ContactError();
    } else if (!hasContacts) {
      body = const EmptyContact();
    } else {
      body = RefreshIndicator(
        onRefresh: () => context.read<EmergencyContactsCubit>().loadContacts(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 4, 20, elderMode ? 110 : 100),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: palette.disc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: 
              Row(
                children: [
                  Icon(Icons.sms_rounded, size: 20, color: palette.discIcon),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'These people get a text with your location when you '
                      'send an SOS.',
                      style: TextStyle(
                        fontSize: elderMode ? 15 : 13.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final c in state.contacts) ContactCard(c: c),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Swipe left on a contact to remove it.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: palette.inkSoft),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.chevron_left, size: elderMode ? 28 : 24),
          onPressed: () {
            HapticFeedback.lightImpact();
            context.pop();
          },
          tooltip: 'Back',
        ),
        title: Text(
          hasContacts
              ? 'Emergency contacts (${state.contacts.length})'
              : 'Emergency contacts',
          style: TextStyle(
            fontSize: elderMode ? 21 : 18,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
      ),
      body: body,
      bottomNavigationBar: hasContacts
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    AddEditContactSheet.show(context);
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: Text(
                    'Add contact',
                    style: TextStyle(
                      fontSize: elderMode ? 17 : 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                    minimumSize: Size(double.infinity, elderMode ? 58 : 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
