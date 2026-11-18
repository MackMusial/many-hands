// Port of src/lib/auth.jsx. Answers one question for the whole app:
// "which screen should this person see?" (see [status]).
//
// It listens to four things:
//   1. Firebase Auth: is anyone signed in?
//   2. bans/{uid}:    has an admin removed them?
//   3. admins/{uid}:  are they an admin?
//   4. members/{uid}: do they have a profile yet?
// ChangeNotifier + notifyListeners() is Flutter's simplest way to tell widgets
// "something changed, rebuild" (like setState in a React context provider).
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models.dart';
import '../services/api.dart' as api;

enum GateStatus { loading, signedOut, removed, needsProfile, ready }

class AuthState extends ChangeNotifier {
  AuthState() {
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onUser);
  }

  final _db = FirebaseFirestore.instance;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<Object?>? _banSub, _adminSub, _memberSub;

  bool _userKnown = false;
  User? user;
  bool? _banned; // null = still checking
  bool _memberKnown = false;
  Member? member;
  bool isAdmin = false;
  bool _signingUp = false;

  String get uid => user!.uid;

  GateStatus get status {
    if (!_userKnown) return GateStatus.loading;
    if (user == null) return GateStatus.signedOut;
    if (_banned == null) return GateStatus.loading;
    if (_banned!) return GateStatus.removed;
    if (!_memberKnown) return GateStatus.loading;
    if (member == null) return GateStatus.needsProfile;
    return GateStatus.ready;
  }

  void _onUser(User? u) {
    _banSub?.cancel();
    _adminSub?.cancel();
    _stopMember();
    user = u;
    _userKnown = true;
    _banned = null;
    isAdmin = false;
    if (u != null) {
      _banSub = _db.doc('bans/${u.uid}').snapshots().listen(
        (snap) {
          _banned = snap.exists;
          // The rules refuse a removed person's reads, and a refused listener stops
          // for good, so the profile listener must restart after a ban is lifted.
          if (_banned!) {
            _stopMember();
          } else if (_memberSub == null) {
            _listenToMember(u.uid);
          }
          notifyListeners();
        },
        onError: (Object e) {
          debugPrint('ban check failed: $e');
          _banned = false;
          if (_memberSub == null) _listenToMember(u.uid);
          notifyListeners();
        },
      );
      _adminSub = _db.doc('admins/${u.uid}').snapshots().listen(
        (snap) {
          isAdmin = snap.exists;
          notifyListeners();
        },
        // A removed person can't read this, and that's fine: they aren't an admin.
        onError: (Object _) => isAdmin = false,
      );
    }
    notifyListeners();
  }

  void _listenToMember(String uid) {
    _memberSub = _db.doc('members/$uid').snapshots(includeMetadataChanges: true).listen(
      (snap) {
        // A missing doc in the offline cache proves nothing, so wait for the server.
        // During sign-up the doc is about to be written, so wait for that too.
        if (!snap.exists && (snap.metadata.isFromCache || _signingUp)) return;
        member = snap.exists ? Member.fromDoc(snap) : null;
        _memberKnown = true;
        notifyListeners();
      },
      onError: (Object e) => debugPrint('profile listener failed: $e'),
    );
  }

  void _stopMember() {
    _memberSub?.cancel();
    _memberSub = null;
    member = null;
    _memberKnown = false;
  }

  // ---- Actions the screens call ----

  Future<void> logIn(String email, String password) =>
      FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);

  Future<void> signUp({required String name, required String phone, required String email, required String password}) async {
    _signingUp = true;
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: password);
      // The rules require the profile email to equal the login email exactly.
      await api.saveNewMember(cred.user!.uid, name: name, phone: phone, email: cred.user!.email!);
    } finally {
      _signingUp = false;
    }
  }

  /// Safety net: the login exists but the profile didn't get saved at sign-up.
  Future<void> finishProfile({required String name, required String phone}) =>
      api.saveNewMember(uid, name: name, phone: phone, email: user!.email!);

  Future<void> resetPassword(String email) => FirebaseAuth.instance.sendPasswordResetEmail(email: email);

  Future<void> logOut() => FirebaseAuth.instance.signOut();

  @override
  void dispose() {
    _authSub?.cancel();
    _banSub?.cancel();
    _adminSub?.cancel();
    _memberSub?.cancel();
    super.dispose();
  }
}
