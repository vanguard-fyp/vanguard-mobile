import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_bottom_sheet.dart';

class EmptyContact extends StatelessWidget {
  const EmptyContact({super.key});

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>((cubit) => cubit.state.elderMode);

    return Center(
      child: Padding(
        padding: EdgeInsets.all(elderMode ? 40 : 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: EdgeInsets.all(elderMode ? 32 : 28),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primaryContainer.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_add_outlined,
                size: elderMode ? 80 : 64,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            SizedBox(height: elderMode ? 24 : 20),
            Text(
              'No Contacts Yet',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: elderMode ? 24 : 20,
              ),
            ),
            SizedBox(height: elderMode ? 12 : 8),
            Text(
              'Add trusted contacts who can help you in emergencies',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.6),
                fontSize: elderMode ? 16 : 14,
              ),
            ),
            SizedBox(height: elderMode ? 32 : 24),
            FilledButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                AddEditContactSheet.show(context);
              },
              icon: Icon(Icons.add, size: elderMode ? 24 : 20),
              label: Text(
                'Add First Contact',
                style: TextStyle(fontSize: elderMode ? 18 : 16),
              ),
              style: FilledButton.styleFrom(
                padding: EdgeInsets.symmetric(
                  horizontal: elderMode ? 32 : 24,
                  vertical: elderMode ? 16 : 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
