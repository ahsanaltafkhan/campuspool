import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/config/app_config.dart';
import '../firebase_options.dart';

class AuthService {
  AuthService(this._auth);
  final FirebaseAuth _auth;

  Stream<User?> userChanges() => _auth.userChanges();
  User? get currentUser => _auth.currentUser;

  Future<User> signUp({required String email, required String password}) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
    // The account exists now; a failed send must not look like a failed
    // sign-up. The verify screen offers "Resend email".
    try {
      await _sendVerification(cred.user!);
    } catch (e) {
      debugPrint('verification email not sent: $e');
    }
    return cred.user!;
  }

  Future<User> signIn({required String email, required String password}) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
    return cred.user!;
  }

  Future<void> sendEmailVerification() async {
    final u = _auth.currentUser;
    if (u != null) await _sendVerification(u);
  }

  // Emails requested through the Android SDK carry the Android API key, which
  // Firebase strips from links ("apiKey=" empty), so its hosted action page
  // fails. Requesting them with the web (browser) key keeps the key in the
  // link. Falls back to the SDK if the REST call fails.
  static final Uri _oobUri = Uri.https(
    'identitytoolkit.googleapis.com',
    '/v1/accounts:sendOobCode',
    {'key': DefaultFirebaseOptions.web.apiKey},
  );

  Future<bool> _sendOob(Map<String, String> body) async {
    try {
      final res = await http
          .post(_oobUri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(body))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) return true;
      debugPrint('sendOobCode ${res.statusCode}: ${res.body}');
    } catch (e) {
      debugPrint('sendOobCode failed: $e');
    }
    return false;
  }

  Future<void> _sendVerification(User user) async {
    final idToken = await user.getIdToken();
    final ok = idToken != null &&
        await _sendOob({'requestType': 'VERIFY_EMAIL', 'idToken': idToken});
    if (!ok) await user.sendEmailVerification();
  }

  /// Reloads the user and force-refreshes the ID token so the
  /// `email_verified` claim seen by security rules is up to date.
  Future<bool> refreshEmailVerified() async {
    final u = _auth.currentUser;
    if (u == null) return false;
    await u.reload();
    final fresh = _auth.currentUser;
    if (fresh?.emailVerified ?? false) {
      await fresh!.getIdToken(true);
      return true;
    }
    return false;
  }

  Future<void> resetPassword(String email) async {
    final e = email.trim().toLowerCase();
    final ok = await _sendOob({'requestType': 'PASSWORD_RESET', 'email': e});
    if (!ok) await _auth.sendPasswordResetEmail(email: e);
  }

  /// Permanently deletes the account and its data on the server (the client
  /// alone may not erase ID photos). Throws [AccountDeletionException] with a
  /// message for the user if it can't.
  Future<void> deleteAccount(String password) async {
    final u = _auth.currentUser!;
    await u.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: u.email!, password: password));
    final token = await u.getIdToken(true);
    final http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('${AppConfig.supabaseUrl}/functions/v1/push'),
            headers: {
              'Authorization': 'Bearer $token',
              'apikey': AppConfig.supabaseAnonKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'action': 'deleteAccount'}),
          )
          .timeout(const Duration(seconds: 90));
    } catch (_) {
      throw const AccountDeletionException(
          'Couldn\'t reach the server. Check your connection and try again.');
    }
    if (res.statusCode != 200) {
      debugPrint('deleteAccount ${res.statusCode}: ${res.body}');
      String? message;
      try {
        message = (jsonDecode(res.body) as Map)['userMessage'] as String?;
      } catch (_) {/* not JSON */}
      throw AccountDeletionException(
          message ?? 'Your account couldn\'t be deleted right now. Please try again later.');
    }
    await _auth.signOut();
  }

  Future<void> signOut() => _auth.signOut();
}

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.message);
  final String message;
  @override
  String toString() => message;
}

String authErrorMessage(Object e) {
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-email' => 'That email address looks invalid.',
      'user-disabled' => 'This account has been disabled.',
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        'Email or password is incorrect.',
      'email-already-in-use' => 'An account already exists for this email.',
      'weak-password' => 'Use at least 8 characters with letters and numbers.',
      'too-many-requests' => 'Too many attempts. Please wait a moment.',
      'network-request-failed' => 'Network problem — check your connection.',
      _ => e.message ?? 'Authentication failed (${e.code}).',
    };
  }
  return e.toString();
}
