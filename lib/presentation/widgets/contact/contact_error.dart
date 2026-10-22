import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';

class ContactError extends StatelessWidget {
  const ContactError({super.key});

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>(
      (cubit) => cubit.state.elderMode,
    );

    return Center(
      child: Padding(
        padding: EdgeInsets.all(elderMode ? 32 : 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: elderMode ? 72 : 64,
              color: Theme.of(context).colorScheme.error,
            ),
            SizedBox(height: elderMode ? 20 : 16),
            Text(
              'Failed to Load',
              style: TextStyle(
                fontSize: elderMode ? 22 : 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: elderMode ? 12 : 8),
            Text(
              'Could not load your emergency contacts',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: elderMode ? 16 : 14,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
            SizedBox(height: elderMode ? 24 : 20),
            FilledButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                context.read<EmergencyContactsCubit>().loadContacts();
              },
              icon: Icon(Icons.refresh, size: elderMode ? 24 : 20),
              label: Text(
                'Try Again',
                style: TextStyle(fontSize: elderMode ? 18 : 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
