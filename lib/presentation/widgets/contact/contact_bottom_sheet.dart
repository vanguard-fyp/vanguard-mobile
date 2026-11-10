import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/core/utils/phone_formatter.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';

class AddEditContactSheet extends StatefulWidget {
  final EmergencyContact? contact;
  const AddEditContactSheet({super.key, this.contact});

  static void show(BuildContext context, {EmergencyContact? contact}) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (_) => AddEditContactSheet(contact: contact),
    );
  }

  @override
  State<AddEditContactSheet> createState() => _AddEditContactSheetState();
}

class _AddEditContactSheetState extends State<AddEditContactSheet>
    with SingleTickerProviderStateMixin {
  late TextEditingController nameController;
  late TextEditingController phoneController;
  late AnimationController _animationController;
  // Match the relationship values used during registration so contacts created
  // via the register flow and via this sheet are consistent.
  String relationship = 'Emergency Contact';
  bool _isValid = false;
  bool _phoneTouched = false;

  /// Same rule and wording as registration, the profile page and the web.
  String? get _phoneError {
    if (!_phoneTouched) return null;
    final v = phoneController.text.trim();
    if (v.isEmpty) return 'Phone number is required';
    if (!isValidMalaysianPhone(v)) return 'Enter a valid Malaysian number';
    return null;
  }

  final _nameFocusNode = FocusNode();
  final _phoneFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.contact?.name ?? '');
    // Show a stored number (e.g. 0123456789) in the same style as typing.
    phoneController = TextEditingController(
      text: formatMalaysianPhone(widget.contact?.phoneNumber ?? ''),
    );
    // Show the phone error once the user leaves the field.
    _phoneFocusNode.addListener(() {
      if (!_phoneFocusNode.hasFocus && phoneController.text.isNotEmpty) {
        setState(() => _phoneTouched = true);
      }
    });
    relationship = widget.contact?.relationship ?? 'Emergency Contact';

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _animationController.forward();

    nameController.addListener(_validateForm);
    phoneController.addListener(_validateForm);

    _validateForm();
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    _nameFocusNode.dispose();
    _phoneFocusNode.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _validateForm() {
    setState(() {
      _isValid =
          nameController.text.trim().isNotEmpty &&
          isValidMalaysianPhone(phoneController.text.trim());
      // A complete, valid number clears the error straight away.
      if (_isValid) _phoneTouched = false;
    });
  }

  void _save() {
    if (!_isValid) {
      setState(() => _phoneTouched = true);
      return;
    }

    HapticFeedback.mediumImpact();

    final notifier = context.read<EmergencyContactsCubit>();
    // Capture messenger and elderMode BEFORE pop() disposes the sheet context.
    final messenger = ScaffoldMessenger.of(context);
    final elderMode = context.read<HomeCubit>().state.elderMode;

    final contact = EmergencyContact(
      id: widget.contact?.id ?? DateTime.now().toString(),
      name: nameController.text.trim(),
      phoneNumber: formatMalaysianPhone(phoneController.text.trim()),
      relationship: relationship,
    );

    if (widget.contact == null) {
      notifier.addContact(contact);
    } else {
      notifier.updateContact(contact);
    }

    context.pop();

    // Use pre-captured messenger — the sheet's BuildContext is invalid after pop().
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 12),
            Text(
              widget.contact == null
                  ? 'Contact added successfully'
                  : 'Contact updated successfully',
              style: TextStyle(fontSize: elderMode ? 16 : 14),
            ),
          ],
        ),
        backgroundColor: Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>(
      (cubit) => cubit.state.elderMode,
    );

    return FadeTransition(
      opacity: _animationController,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: EdgeInsets.only(
          left: elderMode ? 24 : 20,
          right: elderMode ? 24 : 20,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDragHandle(context),
            _buildHeader(context, elderMode),
            SizedBox(height: elderMode ? 28 : 24),
            _buildForm(context, elderMode),
            SizedBox(height: elderMode ? 24 : 20),
            _buildSaveButton(context, elderMode),
          ],
        ),
      ),
    );
  }

  Widget _buildDragHandle(BuildContext context) {
    return Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurfaceVariant
            .withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool elderMode) {
    final isEditing = widget.contact != null;

    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(elderMode ? 14 : 12),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
          ),
          child: Icon(
            isEditing ? Icons.edit : Icons.person_add,
            color: isEditing
                ? Colors.blue.shade700
                : Theme.of(context).colorScheme.primary,
            size: elderMode ? 28 : 24,
          ),
        ),
        SizedBox(width: elderMode ? 16 : 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEditing ? 'Edit Contact' : 'Add New Contact',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: elderMode ? 24 : 20,
                ),
              ),
              Text(
                isEditing
                    ? 'Update contact information'
                    : 'Add someone you trust',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.6),
                  fontSize: elderMode ? 14 : 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildForm(BuildContext context, bool elderMode) {
    return Column(
      children: [
        _buildTextField(
          context: context,
          controller: nameController,
          focusNode: _nameFocusNode,
          label: 'Full Name',
          hint: 'Enter contact name',
          icon: Icons.person_outline,
          elderMode: elderMode,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _phoneFocusNode.requestFocus(),
        ),
        SizedBox(height: elderMode ? 18 : 16),
        _buildTextField(
          context: context,
          controller: phoneController,
          focusNode: _phoneFocusNode,
          label: 'Phone Number',
          hint: '+60-12-345 6789',
          icon: Icons.phone_outlined,
          elderMode: elderMode,
          keyboardType: TextInputType.phone,
          inputFormatters: [MalaysianPhoneFormatter()],
          textInputAction: TextInputAction.done,
          errorText: _phoneError,
          onSubmitted: (_) => _save(),
        ),
        SizedBox(height: elderMode ? 18 : 16),
        _buildRelationshipDropdown(context, elderMode),
      ],
    );
  }

  Widget _buildTextField({
    required BuildContext context,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String label,
    required String hint,
    required IconData icon,
    required bool elderMode,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    TextInputAction? textInputAction,
    Function(String)? onSubmitted,
    String? errorText,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      style: TextStyle(fontSize: elderMode ? 18 : 16),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
        errorStyle: TextStyle(fontSize: elderMode ? 14 : 12),
        labelStyle: TextStyle(fontSize: elderMode ? 16 : 14),
        hintStyle: TextStyle(fontSize: elderMode ? 16 : 14),
        prefixIcon: Container(
          margin: EdgeInsets.only(right: elderMode ? 16 : 12),
          child: Icon(icon, size: elderMode ? 26 : 24),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.primary,
            width: 2,
          ),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.5),
        contentPadding: EdgeInsets.symmetric(
          horizontal: elderMode ? 20 : 16,
          vertical: elderMode ? 20 : 16,
        ),
      ),
    );
  }

  Widget _buildRelationshipDropdown(BuildContext context, bool elderMode) {
    final relationships = [
      {'value': 'Emergency Contact', 'icon': Icons.emergency_outlined},
      {'value': 'Parent', 'icon': Icons.elderly},
      {'value': 'Spouse', 'icon': Icons.favorite},
      {'value': 'Sibling', 'icon': Icons.people},
      {'value': 'Child', 'icon': Icons.child_care_outlined},
      {'value': 'Friend', 'icon': Icons.person},
      {'value': 'Neighbour', 'icon': Icons.home_work},
      {'value': 'Other', 'icon': Icons.person_outline},
    ];

    return DropdownButtonFormField<String>(
      initialValue: relationship,
      isExpanded: true,
      style: TextStyle(
        fontSize: elderMode ? 18 : 16,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      icon: Icon(Icons.keyboard_arrow_down, size: elderMode ? 28 : 24),
      decoration: InputDecoration(
        labelText: 'Relationship',
        labelStyle: TextStyle(fontSize: elderMode ? 16 : 14),
        prefixIcon: Container(
          margin: EdgeInsets.only(right: elderMode ? 16 : 12),
          child: Icon(Icons.people_outline, size: elderMode ? 26 : 24),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.primary,
            width: 2,
          ),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.5),
        contentPadding: EdgeInsets.symmetric(
          horizontal: elderMode ? 20 : 16,
          vertical: elderMode ? 20 : 16,
        ),
      ),
      items: relationships.map((rel) {
        return DropdownMenuItem<String>(
          value: rel['value'] as String,
          child: Row(
            children: [
              Icon(
                rel['icon'] as IconData,
                size: elderMode ? 22 : 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              SizedBox(width: elderMode ? 12 : 10),
              Flexible(
                child: Text(
                  rel['value'] as String,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: (value) {
        HapticFeedback.selectionClick();
        setState(() => relationship = value!);
      },
    );
  }

  Widget _buildSaveButton(BuildContext context, bool elderMode) {
    final isEditing = widget.contact != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: FilledButton(
        onPressed: _isValid ? _save : null,
        style: FilledButton.styleFrom(
          minimumSize: Size(double.infinity, elderMode ? 60 : 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(elderMode ? 16 : 14),
          ),
          disabledBackgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest,
          disabledForegroundColor: Theme.of(context).colorScheme.onSurface
              .withValues(alpha: 0.38),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isEditing ? Icons.check : Icons.add,
              size: elderMode ? 24 : 22,
            ),
            SizedBox(width: elderMode ? 12 : 8),
            Text(
              isEditing ? 'Save Changes' : 'Add Contact',
              style: TextStyle(
                fontSize: elderMode ? 18 : 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
