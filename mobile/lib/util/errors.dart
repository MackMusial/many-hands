// Port of src/lib/errors.js: turns Firebase error codes into plain sentences.
// firebase_auth re-exports FirebaseException from firebase_core.
import 'package:firebase_auth/firebase_auth.dart';

/// Errors the app raises itself (not Firebase).
class AppException implements Exception {
  const AppException(this.code);
  final String code;

  @override
  String toString() => 'AppException($code)';
}

const _messages = {
  // Firebase Auth (the Flutter SDK drops the web's "auth/" prefix).
  'email-already-in-use': 'That email already has an account. Each email can only be used once.',
  'invalid-email': "That doesn't look like an email address.",
  'weak-password': 'That password is too weak. Use at least 8 characters.',
  'wrong-password': "That email and password don't match. Check them and try again.",
  'invalid-credential': "That email and password don't match. Check them and try again.",
  'user-not-found': "That email and password don't match. Check them and try again.",
  'too-many-requests': 'Too many tries. Wait a few minutes, then try again.',
  'network-request-failed': "Can't reach the server. Check your connection and try again.",
  'user-token-expired': 'You need to log in again.',
  // Cloud Firestore.
  'permission-denied': "You don't have permission to do that.",
  'unavailable': "Can't reach the server. Check your connection and try again.",
  // The app's own.
  'offline': "Can't reach the server. Check your connection and try again.",
  'already-taken': 'Someone else just took this task.',
};

String friendlyError(Object error) {
  final code = switch (error) {
    AppException e => e.code,
    FirebaseException e => e.code, // FirebaseAuthException is a FirebaseException too.
    _ => null,
  };
  return _messages[code] ?? 'Something went wrong. Please try again.';
}

bool isAuthError(Object error, String code) => error is FirebaseAuthException && error.code == code;
