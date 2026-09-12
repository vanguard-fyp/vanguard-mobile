import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';

void showSOSConfirmation(
    BuildContext context,
    
    bool elderMode,
  ) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.red, size: elderMode ? 32 : 24),
            SizedBox(width: elderMode ? 12 : 8),
            Text(
              'Emergency SOS',
              style: TextStyle(fontSize: elderMode ? 22 : 18),
            ),
          ],
        ),
        content: Text(
          'This will alert your emergency contacts with your live location.',
          style: TextStyle(fontSize: elderMode ? 18 : 14),
        ),
        actions: [
          Semantics(
            label: 'Cancel emergency SOS',
            button: true,
            child: TextButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                context.pop();
              },
              child: Text(
                'Cancel',
                style: TextStyle(fontSize: elderMode ? 18 : 14),
              ),
            ),
          ),
          Semantics(
            label: 'Activate emergency SOS',
            button: true,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                padding: EdgeInsets.symmetric(
                  horizontal: elderMode ? 24 : 16,
                  vertical: elderMode ? 14 : 10,
                ),
              ),
              onPressed: () {
                HapticFeedback.heavyImpact();
                context.pop();
                context.read<HomeCubit>().setPanicMode(true);
              },
              child: Text(
                'Activate',
                style: TextStyle(fontSize: elderMode ? 18 : 14),
              ),
            ),
          ),
        ],
      ),
    );
  }