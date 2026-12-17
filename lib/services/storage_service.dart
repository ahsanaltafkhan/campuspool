import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/app_config.dart';

/// Private document storage on Supabase (free tier), keeping sensitive
/// images out of Firestore and off Firebase's Blaze-only Storage.
///
/// Authentication: Supabase "Third-Party Auth" trusts Firebase ID tokens
/// (configured in main.dart via `accessToken`). RLS policies in
/// `supabase/storage_policies.sql` only let a user touch objects under their
/// own `{firebaseUid}/` folder, and let admins read everything.
class StorageService {
  StorageService();

  bool get isConfigured => AppConfig.isSupabaseConfigured;

  StorageFileApi get _bucket =>
      Supabase.instance.client.storage.from(AppConfig.supabaseBucket);

  /// Uploads [bytes] to `{uid}/{layer}/{label}-{timestamp}.jpg` and returns
  /// the object path (store the path, never a public URL).
  Future<String> uploadVerificationImage({
    required String uid,
    required String layer,
    required String label,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) async {
    if (!isConfigured) {
      throw StateError(
          'Supabase is not configured. Add SUPABASE_URL and SUPABASE_ANON_KEY to .env '
          'and run with --dart-define-from-file=.env');
    }
    final safeLabel = label.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final path = '$uid/$layer/$safeLabel-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _bucket.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: false),
    );
    return path;
  }

  /// Short-lived signed URL (owner or admin only, enforced by RLS).
  Future<String> signedUrl(String path) =>
      _bucket.createSignedUrl(path, AppConfig.signedUrlTtlSeconds);
}
