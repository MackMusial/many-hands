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

// Errors our own Cloud Function throws on purpose (HttpsError in functions/index.js)
// already carry a friendly message written for members, so show it as-is.
const _functionCodesWithFriendlyMessages = {'unauthenticated', 'invalid-argument', 'permission-denied', 'resource-exhausted', 'unavailable'};

String friendlyError(Object error) {
  if (error is FirebaseException && error.plugin == 'firebase_functions') {
    if (_functionCodesWithFriendlyMessages.contains(error.code) && (error.message ?? '').isNotEmpty) return error.message!;
    if (error.code == 'not-found') return "AI search isn't set up yet (the Cloud Function isn't deployed).";
    if (error.code == 'deadline-exceeded') return 'AI search took too long. Try a shorter question.';
    return 'AI search hit a problem. Try again in a moment.';
  }
  final code = switch (error) {
    AppException e => e.code,
    FirebaseException e => e.code, // FirebaseAuthException is a FirebaseException too.
    _ => null,
  };
  return _messages[code] ?? 'Something went wrong. Please try again.';
}

bool isAuthError(Object error, String code) => error is FirebaseAuthException && error.code == code;
