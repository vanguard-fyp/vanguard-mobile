import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Step 3 of registration: blood group selector + mobility assistance toggle
/// + a privacy note. Colours resolve from the active [ColorScheme].
class RegisterStepSafety extends StatelessWidget {
  const RegisterStepSafety({
    super.key,
    required this.bloodGroups,
    required this.selectedBloodGroup,
    required this.onBloodGroupChanged,
    required this.requiresMobilityAssistance,
    required this.onMobilityChanged,
  });

  final List<String> bloodGroups;
  final String selectedBloodGroup;
  final ValueChanged<String> onBloodGroupChanged;
  final bool requiresMobilityAssistance;
  final ValueChanged<bool> onMobilityChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('step3'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(context, 'Blood Group'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: bloodGroups.map((bg) {
            final selected = bg == selectedBloodGroup;
            return GestureDetector(
              onTap: () => onBloodGroupChanged(bg),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? theme.primary
                      : theme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected
                        ? theme.primary
                        : theme.outlineVariant.withValues(alpha: 0.4),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Text(
                  bg,
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? theme.onPrimary : theme.onSurface,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 26),
        _label(context, 'Mobility & Accessibility'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: requiresMobilityAssistance
                ? theme.primary.withValues(alpha: 0.08)
                : theme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: requiresMobilityAssistance
                  ? theme.primary.withValues(alpha: 0.4)
                  : theme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.accessible_outlined,
                size: 22,
                color: requiresMobilityAssistance
                    ? theme.primary
                    : theme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Requires Mobility Assistance',
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.onSurface,
                      ),
                    ),
                    Text(
                      'Wheelchair, crutches, vision or hearing impairment',
                      style: GoogleFonts.nunito(
                        fontSize: 11,
                        color: theme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: requiresMobilityAssistance,
                onChanged: onMobilityChanged,
                activeThumbColor: theme.primary,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: theme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your health info is stored locally on your device and only shared with rescue teams during declared emergencies.',
                  style: GoogleFonts.nunito(
                    fontSize: 11,
                    color: theme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _label(BuildContext context, String text) => Text(
    text,
    style: GoogleFonts.outfit(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );
}
