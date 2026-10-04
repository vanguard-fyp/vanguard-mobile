import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/contact_card.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_bottom_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_error.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/empty_contact.dart';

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
    final contacts = context.watch<EmergencyContactsCubit>().state;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Emergency Contacts',
              style: TextStyle(
                fontSize: elderMode ? 24 : 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Manage your trusted contacts',
              style: TextStyle(
                fontSize: elderMode ? 14 : 12,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
        leading: Row(
          children: [
            IconButton(
              icon: Icon(Icons.chevron_left, size: elderMode ? 28 : 24),
              onPressed: () {
                HapticFeedback.lightImpact();
                context.pop();
              },
              tooltip: 'Back',
            ),
          ],
        ),
        actions: [
          contacts.contacts.isEmpty
              ? SizedBox.shrink()
              : Semantics(
                  label: 'Add new emergency contact',
                  button: true,
                  child: IconButton(
                    icon: Icon(
                      Icons.person_add,
                      size: elderMode ? 28 : 24,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      AddEditContactSheet.show(context);
                    },
                    tooltip: 'Add Contact',
                  ),
                ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<EmergencyContactsCubit>().loadContacts(),
        child: SingleChildScrollView(
          child: SizedBox(
            height:
                MediaQuery.of(context).size.height -
                kToolbarHeight -
                MediaQuery.of(context).padding.top,
            child: Column(
              children: [
                const SizedBox(height: 8),
                const Divider(height: 1, color: Colors.grey),
                Expanded(
                  child: contacts.isLoading
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Lottie.asset(
                                'assets/lottie/loading.json',
                                width: elderMode ? 300 : 250,
                                height: elderMode ? 300 : 250,
                                fit: BoxFit.cover,
                                repeat: true,
                              ),
                              SizedBox(height: elderMode ? 20 : 16),
                              Text(
                                'Loading contacts...',
                                style: TextStyle(fontSize: elderMode ? 16 : 14),
                              ),
                            ],
                          ),
                        )
                      : contacts.error != null
                      ? const ContactError()
                      : contacts.contacts.isEmpty
                      ? const EmptyContact()
                      : ListView.builder(
                          padding: EdgeInsets.symmetric(
                            horizontal: elderMode ? 20 : 16,
                            vertical: elderMode ? 16 : 12,
                          ),
                          itemCount: contacts.contacts.length,
                          itemBuilder: (_, i) =>
                              ContactCard(c: contacts.contacts[i]),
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
