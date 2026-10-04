import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/utils/phone_formatter.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';

/// Step 2 of registration: full name + emergency contact (name & phone).
///
/// Reuses [CustomInputField] and the shared [MalaysianPhoneFormatter]. The
/// "danger" surface colours resolve from [AppColors] rather than local
/// `Colors.red.shadeXXX` literals.
class RegisterStepIdentity extends StatelessWidget {
  const RegisterStepIdentity({
    super.key,
    required this.formKey,
    required this.fullNameController,
    required this.phoneController,
    required this.emergencyNameController,
    required this.emergencyPhoneController,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController fullNameController;
  final TextEditingController phoneController;
  final TextEditingController emergencyNameController;
  final TextEditingController emergencyPhoneController;

  static final RegExp _namePattern = RegExp(r"^[a-zA-Z\s'.@/-]+$");

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        key: const ValueKey('step2'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomInputField(
            label: 'Full Name (as per NRIC)',
            controller: fullNameController,
            obscureText: false,
            prefixIcon: Icons.person_outline,
            hintText: 'e.g. Ahmad Firdaus bin Mansor',
            textCapitalization: TextCapitalization.words,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Full name is required';
              if (!_namePattern.hasMatch(v)) {
                return 'Name should contain letters only';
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
            validator: (v) {
              if (v == null || v.isEmpty) {
                return 'Your phone number is required';
              }
              if (!isValidMalaysianPhone(v)) {
                return 'Enter a valid Malaysian phone number';
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          _EmergencyContactCard(
            nameController: emergencyNameController,
            phoneController: emergencyPhoneController,
            namePattern: _namePattern,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _EmergencyContactCard extends StatelessWidget {
  const _EmergencyContactCard({
    required this.nameController,
    required this.phoneController,
    required this.namePattern,
  });

  final TextEditingController nameController;
  final TextEditingController phoneController;
  final RegExp namePattern;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.dangerSurfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.dangerBorderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.emergency_outlined,
                size: 18,
                color: AppColors.dangerStrong,
              ),
              const SizedBox(width: 8),
              Text(
                'Emergency Contact',
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.dangerText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Rescue teams will contact this person during an emergency.',
            style: GoogleFonts.nunito(
              fontSize: 12,
              color: AppColors.dangerStrong,
            ),
          ),
          const SizedBox(height: 14),
          CustomInputField(
            label: 'Contact Name',
            controller: nameController,
            obscureText: false,
            prefixIcon: Icons.person_outline,
            hintText: 'e.g. Siti Rahmah binti Aziz',
            textCapitalization: TextCapitalization.words,
            fillColor: Colors.white.withValues(alpha: 0.85),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return 'Emergency contact name required';
              }
              if (!namePattern.hasMatch(v)) {
                return 'Name should contain letters only';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          CustomInputField(
            label: 'Contact Phone',
            controller: phoneController,
            obscureText: false,
            prefixIcon: Icons.phone_outlined,
            hintText: '+60-12-345 6789',
            keyboardType: TextInputType.phone,
            inputFormatters: [MalaysianPhoneFormatter()],
            fillColor: Colors.white.withValues(alpha: 0.85),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Phone number required';
              if (!isValidMalaysianPhone(v)) {
                return 'Enter a valid Malaysian phone number';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }
}
