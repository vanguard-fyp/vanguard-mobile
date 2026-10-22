import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/core/utils/phone_formatter.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';

/// Names may hold letters, spaces and the punctuation used in Malaysian names
/// ("bin", "a/l", "d/o", apostrophes, dots).
final RegExp registerNamePattern = RegExp(r"^[a-zA-Z\s'.@/-]+$");

/// Step "About you": full name + the user's own phone number.
class RegisterStepIdentity extends StatelessWidget {
  const RegisterStepIdentity({
    super.key,
    required this.formKey,
    required this.fullNameController,
    required this.phoneController,
    this.autovalidateMode = AutovalidateMode.disabled,
    this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController fullNameController;
  final TextEditingController phoneController;
  final AutovalidateMode autovalidateMode;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      autovalidateMode: autovalidateMode,
      child: AutofillGroup(
        child: Column(
          key: const ValueKey('step-identity'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CustomInputField(
              label: 'Full Name (as per NRIC)',
              controller: fullNameController,
              obscureText: false,
              prefixIcon: Icons.person_outline,
              hintText: 'e.g. Ahmad Firdaus bin Mansor',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Full name is required';
                }
                if (!registerNamePattern.hasMatch(v)) {
                  return 'Use letters only';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            CustomInputField(
              label: 'Your Phone Number',
              controller: phoneController,
              obscureText: false,
              prefixIcon: Icons.phone_iphone_outlined,
              hintText: '+60-12-345 6789',
              keyboardType: TextInputType.phone,
              inputFormatters: [MalaysianPhoneFormatter()],
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.telephoneNumber],
              onFieldSubmitted: (_) => onSubmit?.call(),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Phone number is required';
                if (!isValidMalaysianPhone(v)) {
                  return 'Enter a valid Malaysian number';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            const RegisterNote(
              icon: Icons.verified_user_outlined,
              text: 'Rescue teams use your name and number to reach and identify you.',
            ),
          ],
        ),
      ),
    );
  }
}

/// Step "Emergency contact": who rescue teams call on the user's behalf.
class RegisterStepEmergency extends StatelessWidget {
  const RegisterStepEmergency({
    super.key,
    required this.formKey,
    required this.nameController,
    required this.phoneController,
    required this.relationship,
    required this.onRelationshipChanged,
    this.autovalidateMode = AutovalidateMode.disabled,
    this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final TextEditingController phoneController;

  /// Selected relationship, or null when the user skips it (optional).
  final String? relationship;
  final ValueChanged<String?> onRelationshipChanged;
  final AutovalidateMode autovalidateMode;
  final VoidCallback? onSubmit;

  static const relationships = [
    'Parent',
    'Spouse',
    'Sibling',
    'Child',
    'Friend',
    'Other',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    return Form(
      key: formKey,
      autovalidateMode: autovalidateMode,
      child: Column(
        key: const ValueKey('step-emergency'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomInputField(
            label: 'Contact Name',
            controller: nameController,
            obscureText: false,
            prefixIcon: Icons.person_outline,
            hintText: 'e.g. Siti Rahmah binti Aziz',
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return 'Contact name is required';
              }
              if (!registerNamePattern.hasMatch(v)) {
                return 'Use letters only';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          CustomInputField(
            label: 'Contact Phone',
            controller: phoneController,
            obscureText: false,
            prefixIcon: Icons.phone_outlined,
            hintText: '+60-12-345 6789',
            keyboardType: TextInputType.phone,
            inputFormatters: [MalaysianPhoneFormatter()],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => onSubmit?.call(),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Phone number is required';
              if (!isValidMalaysianPhone(v)) {
                return 'Enter a valid Malaysian number';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),
          Text(
            'Relationship (optional)',
            style: GoogleFonts.outfit(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: theme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in relationships)
                ChoiceChip(
                  label: Text(r),
                  selected: relationship == r,
                  showCheckmark: false,
                  onSelected: (sel) => onRelationshipChanged(sel ? r : null),
                ),
            ],
          ),
          const SizedBox(height: 20),
          const RegisterNote(
            icon: Icons.contact_phone_outlined,
            text: 'Saved to your Personal SOS Contacts. You can change it later in your profile.',
          ),
        ],
      ),
    );
  }
}

/// A quiet one-line explanation under a step's fields.
class RegisterNote extends StatelessWidget {
  const RegisterNote({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: theme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.nunito(
                fontSize: 12.5,
                height: 1.45,
                color: theme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
