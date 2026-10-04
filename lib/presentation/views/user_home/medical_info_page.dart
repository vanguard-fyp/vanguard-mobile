import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/data/model/user/medical_info.dart';
import 'package:vanguard_mobile/data/service/user/medical_info_store.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// A local medical profile responders can read in an emergency.
///
/// Defaults to a clean, read-only Medical ID view. Tapping "Edit Info"
/// transitions smoothly to the edit form.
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
      if (info.fullName.isEmpty && info.bloodType.isEmpty && info.allergies.isEmpty) {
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Medical information updated.')),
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
        title: const Text('Medical ID & Info'),
        leading: GestureDetector(
          child: Icon(Icons.chevron_left),
          onTap: () => context.pop(),
        ),
        elevation: 0,
        // actions: [
        //   if (!_loading && !_isEditing)
        //     TextButton.icon(
        //       onPressed: () {
        //         HapticFeedback.selectionClick();
        //         setState(() => _isEditing = true);
        //       },
        //       icon: const Icon(Icons.edit_rounded, size: 18),
        //       label: const Text('Edit'),
        //     ),
        // ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _isEditing
              ? _buildEditMode(palette)
              : _buildViewMode(palette),
    );
  }

  Widget _buildViewMode(HomePalette palette) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        // Top Medical ID Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.border),
            boxShadow: [
              BoxShadow(
                color: palette.ink.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Blood Type Beacon
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.25)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.bloodtype_rounded, color: Color(0xFFDC2626), size: 20),
                    const SizedBox(height: 2),
                    Text(
                      _bloodType.isNotEmpty ? _bloodType : '—',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFDC2626),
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
                      _name.text.isNotEmpty ? _name.text : 'Citizen Medical ID',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Stored locally on device for paramedics & first responders.',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.inkSoft,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Read-only Details
        _ReadOnlyTile(
          palette: palette,
          icon: Icons.warning_amber_rounded,
          iconColor: const Color(0xFFF59E0B),
          label: 'Allergies',
          value: _allergies.text.isNotEmpty ? _allergies.text : 'None listed',
        ),
        const SizedBox(height: 12),
        _ReadOnlyTile(
          palette: palette,
          icon: Icons.healing_rounded,
          iconColor: const Color(0xFF3B82F6),
          label: 'Medical Conditions',
          value: _conditions.text.isNotEmpty ? _conditions.text : 'None listed',
        ),
        const SizedBox(height: 12),
        _ReadOnlyTile(
          palette: palette,
          icon: Icons.medication_rounded,
          iconColor: const Color(0xFF8B5CF6),
          label: 'Current Medications',
          value: _medications.text.isNotEmpty ? _medications.text : 'None listed',
        ),
        const SizedBox(height: 12),
        _ReadOnlyTile(
          palette: palette,
          icon: Icons.notes_rounded,
          iconColor: palette.accent,
          label: 'Emergency Notes for Responders',
          value: _note.text.isNotEmpty ? _note.text : 'No emergency notes provided',
        ),
        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _isEditing = true);
            },
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('Edit Medical Profile'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: palette.border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEditMode(HomePalette palette) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.accentSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.edit_rounded, color: palette.accent, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Editing Medical Profile — Saved offline to your phone.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Field(
            palette: palette,
            label: 'Full name',
            controller: _name,
            hint: 'e.g. Olivia Smith',
          ),
          const SizedBox(height: 16),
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
            label: 'Emergency note',
            controller: _note,
            hint: 'Anything a responder or paramedic should know in crisis',
            maxLines: 3,
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _isEditing = false),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Cancel'),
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
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded),
                  label: const Text('Save Changes'),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyTile extends StatelessWidget {
  const _ReadOnlyTile({
    required this.palette,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final HomePalette palette;
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.inkSoft,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: palette.inkSoft,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          style: TextStyle(color: palette.ink),
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: palette.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: palette.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: palette.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: palette.accent, width: 1.5),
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
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: palette.inkSoft,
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
              selectedColor: palette.accent,
              side: BorderSide(color: palette.border),
              showCheckmark: false,
            );
          }).toList(),
        ),
      ],
    );
  }
}
