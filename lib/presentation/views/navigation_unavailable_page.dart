import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class NavigationUnavailablePage extends StatelessWidget {
  const NavigationUnavailablePage({
    super.key,
    required this.message,
    required this.returnPath,
    required this.actionLabel,
  });

  final String message;
  final String returnPath;
  final String actionLabel;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('View unavailable')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => context.go(returnPath),
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    ),
  );
}
