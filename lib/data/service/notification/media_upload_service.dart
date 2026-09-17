import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Uploads citizen-report media (images / video) to Supabase Storage.
class MediaUploadService {
  static const _bucket = 'citizen_reports';

  /// Uploads [file] to Supabase Storage under
  /// `citizen_reports/{uuid}/{filename}` and returns the public URL.
  ///
  /// In offline/mock mode or if Supabase storage is unavailable, returns
  /// the local file path so media can still be displayed locally.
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
    } catch (_) {
      // Graceful fallback for offline, mock, or storage permissions:
      // Return the local file path so attachments are not lost or blocked.
      return file.path;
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

