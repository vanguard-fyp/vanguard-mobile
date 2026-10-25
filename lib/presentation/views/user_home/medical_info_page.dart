import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/data/model/user/medical_info.dart';
import 'package:vanguard_mobile/data/service/user/medical_info_store.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

/// A local medical profile responders can read in an emergency.
///
/// Defaults to a read-only Medical ID (navy ID card + one white details
/// list). "Edit medical profile" switches to the form.
class MedicalInfoPage extends StatefulWidget {
  const MedicalInfoPage({super.key});

  @override
  State<MedicalInfoPage> createState() => _MedicalInfoPageState();
}

class _MedicalInfoPageState extends State<MedicalInfoPage> {
  final _name = TextEditingController();
  final _allergies = TextEditingController();
  final _conditions = TextEditingController();
  final _medications = TextEditingController();
  final _note = TextEditingController();
  String _bloodType = '';
  bool _loading = true;
  bool _saving = false;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = await MedicalInfoStore.load();
    if (!mounted) return;
    setState(() {
      _name.text = info.fullName;
      _allergies.text = info.allergies;
      _conditions.text = info.conditions;
      _medications.text = info.medications;
      _note.text = info.emergencyNote;
      _bloodType = info.bloodType;
      _loading = false;
      // If all fields are completely empty, open in edit mode automatically
      if (info.fullName.isEmpty &&
          info.bloodType.isEmpty &&
          info.allergies.isEmpty) {
        _isEditing = true;
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final info = MedicalInfo(
      fullName: _name.text.trim(),
      bloodType: _bloodType,
      allergies: _allergies.text.trim(),
      conditions: _conditions.text.trim(),
      medications: _medications.text.trim(),
      emergencyNote: _note.text.trim(),
    );
    await MedicalInfoStore.save(info);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _isEditing = false;
    });
    showCustomSnackbar(
      context,
      'Medical information updated.',
      isError: false,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _allergies.dispose();
    _conditions.dispose();
    _medications.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.chevron_left, color: palette.ink),
          onPressed: () => context.pop(),
        ),
        title: Text(
          _isEditing ? 'Edit medical profile' : 'Medical ID',
          style: TextStyle(
            color: palette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _isEditing
          ? _buildEditMode(palette)
          : _buildViewMode(palette),
    );
  }

  Widget _buildViewMode(HomePalette palette) {
    String orNone(TextEditingController c, [String none = 'None listed']) =>
        c.text.trim().isNotEmpty ? c.text.trim() : none;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        // Navy ID card: who this is and their blood type at a glance.
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: palette.hero,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: AppColors.urgencyRed,
                  shape: BoxShape.circle,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.bloodtype_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    Text(
                      _bloodType.isNotEmpty ? _bloodType : '—',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name.text.isNotEmpty ? _name.text : 'Your Medical ID',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Saved on this phone for paramedics and responders.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.78),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // One white list for the details.
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              _ReadOnlyRow(
                palette: palette,
                icon: Icons.warning_amber_rounded,
                label: 'Allergies',
                value: orNone(_allergies),
              ),
              _divider(palette),
              _ReadOnlyRow(
                palette: palette,
                icon: Icons.healing_rounded,
                label: 'Medical conditions',
                value: orNone(_conditions),
              ),
              _divider(palette),
              _ReadOnlyRow(
                palette: palette,
                icon: Icons.medication_rounded,
                label: 'Current medications',
                value: orNone(_medications),
              ),
              _divider(palette),
              _ReadOnlyRow(
                palette: palette,
                icon: Icons.notes_rounded,
                label: 'Note for responders',
                value: orNone(_note, 'No note added'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        FilledButton.icon(
          onPressed: () {
            HapticFeedback.selectionClick();
            setState(() => _isEditing = true);
          },
          icon: const Icon(Icons.edit_rounded, size: 20),
          label: const Text(
            'Edit medical profile',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: palette.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ],
    );
  }

  Widget _divider(HomePalette palette) =>
      Divider(height: 1, indent: 66, endIndent: 16, color: palette.border);

  Widget _buildEditMode(HomePalette palette) {
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              children: [
                Text(
                  'Saved only on this phone. Keep it short and clear: a '
                  'responder may read it in a hurry.',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: palette.inkSoft,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                // _Field(
                //   palette: palette,
                //   label: 'Full name',
                //   controller: _name,
                //   hint: 'e.g. Olivia Smith',
                // ),
                // const SizedBox(height: 16),
                _BloodTypeField(
                  palette: palette,
                  value: _bloodType,
                  onChanged: (v) => setState(() => _bloodType = v ?? ''),
                ),
                const SizedBox(height: 16),
                _Field(
                  palette: palette,
                  label: 'Allergies',
                  controller: _allergies,
                  hint: 'e.g. Penicillin, peanuts, bee stings',
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                _Field(
                  palette: palette,
                  label: 'Medical conditions',
                  controller: _conditions,
                  hint: 'e.g. Asthma, diabetes, hypertension',
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                _Field(
                  palette: palette,
                  label: 'Current medications',
                  controller: _medications,
                  hint: 'e.g. Insulin, inhaler, blood pressure meds',
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                _Field(
                  palette: palette,
                  label: 'Note for responders',
                  controller: _note,
                  hint: 'Anything a paramedic should know straight away',
                  maxLines: 3,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _isEditing = false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.discIcon,
                      side: BorderSide(color: palette.discIcon),
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded),
                    label: const Text(
                      'Save',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyRow extends StatelessWidget {
  const _ReadOnlyRow({
    required this.palette,
    required this.icon,
    required this.label,
    required this.value,
  });

  final HomePalette palette;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.disc,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: palette.discIcon, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.palette,
    required this.label,
    required this.controller,
    required this.hint,
    this.maxLines = 1,
  });

  final HomePalette palette;
  final String label;
  final TextEditingController controller;
  final String hint;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final rounded = BorderRadius.circular(14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          maxLines: maxLines,
          style: TextStyle(color: palette.ink),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: palette.inkSoft.withValues(alpha: 0.8)),
            filled: true,
            fillColor: palette.surface,
            border: OutlineInputBorder(
              borderRadius: rounded,
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: rounded,
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: rounded,
              borderSide: BorderSide(color: palette.discIcon, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _BloodTypeField extends StatelessWidget {
  const _BloodTypeField({
    required this.palette,
    required this.value,
    required this.onChanged,
  });

  final HomePalette palette;
  final String value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Blood type',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: MedicalInfo.bloodTypes.map((t) {
            final selected = t == value;
            return ChoiceChip(
              label: Text(t),
              selected: selected,
              onSelected: (_) => onChanged(selected ? '' : t),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : palette.ink,
              ),
              backgroundColor: palette.surface,
              selectedColor: palette.primary,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              showCheckmark: false,
            );
          }).toList(),
        ),
      ],
    );
  }
}
