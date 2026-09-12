import 'package:flutter/material.dart';

class StatsCard extends StatelessWidget {
  final String title;
  final String value;
  final Color? color;
  final IconData? icon;
  final String? trend;
  final double? isPositive;

  const StatsCard({
    super.key,
    required this.title,
    required this.value,
    this.color,
    this.icon,
    this.trend,
    this.isPositive,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardColor = color ?? theme.colorScheme.primary;

    return Card(
      color: theme.colorScheme.surface,
      margin: const EdgeInsets.all(0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: [
              cardColor.withValues(alpha: 0.1),
              cardColor.withValues(alpha: 0.05),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                  ),
                  if (icon != null)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: cardColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, size: 20, color: cardColor),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                value,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: cardColor,
                ),
              ),
              if (trend != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (isPositive != null)
                      Icon(
                        isPositive! > 0
                            ? Icons.arrow_upward
                            : isPositive! < 0
                            ? Icons.arrow_downward
                            : Icons.numbers,
                        size: 16,
                        color: isPositive! > 0
                            ? Colors.green
                            : isPositive! < 0
                            ? Colors.red
                            : Colors.grey,
                      ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        trend ?? '',
                        style: TextStyle(
                          fontSize: 12,
                          color: isPositive! > 0
                              ? Colors.green
                              : isPositive! < 0
                              ? Colors.red
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.6,
                                ),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
