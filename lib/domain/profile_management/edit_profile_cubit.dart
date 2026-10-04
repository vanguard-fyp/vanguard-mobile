import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_data_mode.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/data/service/auth/auth_service.dart';
import 'package:vanguard_mobile/domain/profile_management/edit_profile_state.dart';

class EditProfileCubit extends Cubit<EditProfileState> {
  final AppDataMode _mode;
  final ImagePicker _picker = ImagePicker();

  /// Called after a successful save so the parent [AuthCubit] can sync the
  /// updated user without creating a circular dependency.
  final void Function(AppUser updatedUser)? onSaveSuccess;

  EditProfileCubit({
    required this._mode,
    AppUser? initialUser,
    this.onSaveSuccess,
  }) : super(
         EditProfileState(
           user: initialUser,
           originalUser: initialUser,
           isLoading: false,
           hasUnsavedChanges: false,
         ),
       );

  bool _hasChanges(AppUser updated) {
    final original = state.originalUser;
    if (original == null) return false;

    return original.displayName != updated.displayName ||
        original.phone != updated.phone ||
        state.imageFile != null ||
        state.imageBytes != null;
  }

  void updateName(String value) {
    final base = state.user ?? state.originalUser;
    if (base == null) return;

    final updated = base.copyWith(displayName: value);

    emit(
      state.copyWith(
        user: updated,
        hasUnsavedChanges: _hasChanges(updated),
        imageFile: state.imageFile,
        imageBytes: state.imageBytes,
      ),
    );
  }

  void updatePhone(String value) {
    final base = state.user ?? state.originalUser;
    if (base == null) return;

    String? formattedPhone;
    if (value.isNotEmpty) {
      final cleaned = value.replaceAll(RegExp(r'[()\s\-]'), '');

      // Convert Malaysian number to E.164 format
      if (cleaned.startsWith('0')) {
        formattedPhone = '+6$cleaned';
      } else if (cleaned.startsWith('60')) {
        formattedPhone = '+$cleaned';
      } else if (cleaned.startsWith('+60')) {
        formattedPhone = cleaned;
      } else {
        formattedPhone = '+60$cleaned';
      }
    }

    final updated = (state.user ?? base).copyWith(phone: formattedPhone);

    emit(
      state.copyWith(
        user: updated,
        hasUnsavedChanges: _hasChanges(updated),
        imageFile: state.imageFile,
        imageBytes: state.imageBytes,
      ),
    );
  }

  Future<void> pickImage() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );

    if (picked == null) return;

    if (kIsWeb) {
      final bytes = await picked.readAsBytes();
      emit(
        state.copyWith(
          imageBytes: bytes,
          imageFile: null,
          hasUnsavedChanges: true,
        ),
      );
    } else {
      emit(
        state.copyWith(
          imageFile: File(picked.path),
          imageBytes: null,
          hasUnsavedChanges: true,
        ),
      );
    }
  }

  Future<void> saveProfile() async {
    if (state.user == null) return;

    emit(
      state.copyWith(
        isLoading: true,
        imageFile: state.imageFile,
        imageBytes: state.imageBytes,
      ),
    );

    if (_mode == AppDataMode.mock) {
      // Mock mode: emit updated state immediately, no network call
      emit(
        state.copyWith(
          user: state.user,
          originalUser: state.user,
          isLoading: false,
          hasUnsavedChanges: false,
          imageFile: state.imageFile,
          imageBytes: state.imageBytes,
        ),
      );
      return;
    }

    // API mode: delegate to AuthService
    try {
      final user = state.user!;
      final authService = AuthService(Supabase.instance.client);

      final updatedUser = await authService.updateProfile(
        user: user,
        displayName: user.displayName,
        phone: user.phone,
        imageFile: state.imageFile,
        imageBytes: state.imageBytes,
      );

      // Clear staged image files after a successful upload — the new
      // profileLink URL on updatedUser is now the source of truth.
      emit(
        EditProfileState(
          user: updatedUser,
          originalUser: updatedUser,
          isLoading: false,
          hasUnsavedChanges: false,
          // imageFile and imageBytes intentionally set to null — upload done.
        ),
      );
      // Notify the caller (e.g. AuthCubit) so the rest of the app sees the
      // updated name, phone, and avatar without requiring a re-login.
      onSaveSuccess?.call(updatedUser);
    } catch (e) {
      emit(
        state.copyWith(
          isLoading: false,
          error: e.toString(),
          imageFile: state.imageFile,
          imageBytes: state.imageBytes,
        ),
      );
    }
  }
}
