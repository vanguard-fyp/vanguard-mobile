import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_bottom_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/tiles/contact_tile.dart';

class ContactCard extends StatelessWidget {
  final EmergencyContact c;

  const ContactCard({super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>(
      (cubit) => cubit.state.elderMode,
    );
    return Semantics(
      label: 'Contact ${c.name}, ${c.relationship}, ${c.phoneNumber}',
      button: true,
      child: Dismissible(
        key: Key(c.id),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => _confirmDelete(context, c, elderMode),
        background: Container(
          margin: EdgeInsets.only(bottom: elderMode ? 16 : 12),
          decoration: BoxDecoration(
            color: Colors.red.shade400,
            borderRadius: BorderRadius.circular(elderMode ? 20 : 16),
          ),
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.delete_outline,
                color: Colors.white,
                size: elderMode ? 32 : 28,
              ),
              const SizedBox(height: 4),
              Text(
                'Delete',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: elderMode ? 14 : 12,
                ),
              ),
            ],
          ),
        ),
        child: Card(
          margin: EdgeInsets.only(bottom: elderMode ? 16 : 12),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(elderMode ? 20 : 16),
            side: BorderSide(
              color: Theme.of(
                context,
              ).colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(elderMode ? 20 : 16),
            onTap: () {
              HapticFeedback.lightImpact();
              _showContactActions(context, c, elderMode);
            },
            child: Padding(
              padding: EdgeInsets.all(elderMode ? 18 : 14),
              child: Row(
                children: [
                  _buildAvatar(context, c, elderMode),
                  SizedBox(width: elderMode ? 16 : 12),
                  Expanded(child: ContactTile(c: c)),
                  _buildQuickActions(context, c, elderMode),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(
    BuildContext context,
    EmergencyContact c,
    bool elderMode,
  ) {
    return Hero(
      tag: 'contact_${c.id}',
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).colorScheme.primaryContainer,
              Theme.of(context).colorScheme.secondaryContainer,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.2),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: CircleAvatar(
          radius: elderMode ? 32 : 28,
          backgroundColor: Colors.transparent,
          child: Text(
            c.name[0].toUpperCase(),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: elderMode ? 26 : 22,
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActions(
    BuildContext context,
    EmergencyContact c,
    bool elderMode,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Edit ${c.name}',
          button: true,
          child: Material(
            color: Colors.blue.shade100,
            borderRadius: BorderRadius.circular(elderMode ? 14 : 12),
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                AddEditContactSheet.show(context, contact: c);
              },
              borderRadius: BorderRadius.circular(elderMode ? 14 : 12),
              child: Padding(
                padding: EdgeInsets.all(elderMode ? 12 : 10),
                child: Icon(
                  Icons.edit_outlined,
                  color: Colors.blue,
                  size: elderMode ? 22 : 20,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showContactActions(
    BuildContext context,
    EmergencyContact c,
    bool elderMode,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.all(elderMode ? 24 : 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            _buildActionButton(
              context,
              icon: Icons.edit,
              label: 'Edit Contact',
              color: Colors.blue,
              elderMode: elderMode,
              onTap: () {
                HapticFeedback.lightImpact();
                context.pop();
                AddEditContactSheet.show(context, contact: c);
              },
            ),
            const SizedBox(height: 12),
            _buildActionButton(
              context,
              icon: Icons.delete_outline,
              label: 'Delete Contact',
              color: Colors.red,
              elderMode: elderMode,
              onTap: () async {
                HapticFeedback.lightImpact();
                context.pop();
                final confirmed = await _confirmDelete(context, c, elderMode);
                if (confirmed == true) {
                  context.read<EmergencyContactsCubit>().deleteContact(c.id);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required bool elderMode,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            vertical: elderMode ? 18 : 16,
            horizontal: elderMode ? 20 : 16,
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: elderMode ? 26 : 24),
              SizedBox(width: elderMode ? 16 : 12),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: elderMode ? 18 : 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool?> _confirmDelete(
    BuildContext context,
    EmergencyContact c,
    bool elderMode,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.orange,
          size: 48,
        ),
        title: Text(
          'Delete Contact?',
          style: TextStyle(fontSize: elderMode ? 22 : 18),
        ),
        content: Text(
          'Are you sure you want to remove ${c.name} from your emergency contacts?',
          style: TextStyle(fontSize: elderMode ? 16 : 14),
        ),
        actions: [
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              context.pop(false);
            },
            child: Text(
              'Cancel',
              style: TextStyle(fontSize: elderMode ? 16 : 14),
            ),
          ),
          FilledButton.tonal(
            onPressed: () {
              HapticFeedback.mediumImpact();
              context.read<EmergencyContactsCubit>().deleteContact(c.id);
              context.pop();
            },
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade100,
              foregroundColor: Colors.red.shade700,
            ),
            child: Text(
              'Delete',
              style: TextStyle(fontSize: elderMode ? 16 : 14),
            ),
          ),
        ],
      ),
    );
  }
}
