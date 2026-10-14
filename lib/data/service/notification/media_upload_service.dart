import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Uploads citizen-report media (images / video) to Supabase Storage.
class MediaUploadService {
  static const _bucket = 'citizen_reports';

  /// Uploads [file] to Supabase Storage under
  /// `citizen_reports/{uuid}/{filename}` and returns the public URL.
  ///
  /// Throws [MediaUploadException] on failure. A device-local path must never
  /// be submitted: officers cannot open it and the AI cannot check it.
  Future<String> uploadFile(XFile file) async {
    try {
      final storage = Supabase.instance.client.storage.from(_bucket);
      final bytes = await file.readAsBytes();
      final path = '${const Uuid().v4()}/${file.name}';

      await storage.uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(upsert: false),
      );

      return storage.getPublicUrl(path);
    } catch (e) {
      throw MediaUploadException('Could not upload ${file.name}: $e');
    }
  }
}

/// Thrown when a media upload cannot be completed after all retries.
class MediaUploadException implements Exception {
  const MediaUploadException(this.message);

  final String message;

  @override
  String toString() => 'MediaUploadException: $message';
}

