import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/dialogs/sos_confirmation.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

class EmergencySosCard extends StatelessWidget {
  const EmergencySosCard({super.key});

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>(
      (cubit) => cubit.state.elderMode,
    );
    return Semantics(
      label: 'Emergency SOS Button',
      hint: 'Long press to activate emergency alert',
      button: true,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.red.shade600, Colors.red.shade800],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(elderMode ? 24 : 20),
          boxShadow: [
            BoxShadow(
              color: Colors.red.withValues(alpha: 0.3),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(elderMode ? 24 : 20),
            onTap: () {
              HapticFeedback.selectionClick();
              showCustomSnackbar(context, 'Long Press to activate SOS');
            },
            onLongPress: () {
              HapticFeedback.heavyImpact();
              showSOSConfirmation(context, elderMode);
            },
            child: Padding(
              padding: EdgeInsets.all(elderMode ? 32.0 : 24.0),
              child: Column(
                children: [
                  Icon(
                    Icons.emergency,
                    size: elderMode ? 80 : 64,
                    color: Colors.white,
                  ),
                  SizedBox(height: elderMode ? 16 : 12),
                  Text(
                    'EMERGENCY SOS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: elderMode ? 28 : 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: elderMode ? 12 : 8),
                  Text(
                    'Tap and hold to alert all contacts',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: elderMode ? 18 : 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
