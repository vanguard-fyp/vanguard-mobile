import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';

class EditProfileState {
  final AppUser? user;
  final AppUser? originalUser;
  final bool isLoading;
  final bool hasUnsavedChanges;
  final String? error;
  final File? imageFile;
  final Uint8List? imageBytes;

  const EditProfileState({
    this.user,
    this.originalUser,
    this.isLoading = true,
    this.hasUnsavedChanges = false,
    this.error,
    this.imageFile,
    this.imageBytes,
  });

  EditProfileState copyWith({
    AppUser? user,
    AppUser? originalUser,
    bool? isLoading,
    bool? hasUnsavedChanges,
    String? error,
    File? imageFile,
    Uint8List? imageBytes,
  }) {
    return EditProfileState(
      user: user ?? this.user,
      originalUser: originalUser ?? this.originalUser,
      isLoading: isLoading ?? this.isLoading,
      hasUnsavedChanges: hasUnsavedChanges ?? this.hasUnsavedChanges,
      error: error,
      imageFile: imageFile,
      imageBytes: imageBytes,
    );
  }
}
