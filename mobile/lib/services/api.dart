// Port of src/lib/api.js: every write the app makes, in one place.
// Each map below has exactly the fields firestore.rules allows, so if you change
// a field here you must change the rules too (and vice versa).
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models.dart';
import '../util/errors.dart';

FirebaseFirestore get _db => FirebaseFirestore.instance;

/// Offline, Firestore applies a write locally right away but the Future only
/// finishes once the server confirms it, which could leave a button spinning
/// forever. After 20 s we tell the person instead. (The web app checks
/// navigator.onLine for the same reason.)
Future<T> _send<T>(Future<T> write) =>
    write.timeout(const Duration(seconds: 20), onTimeout: () => throw const AppException('offline'));

// ---- Members ----

Future<void> saveNewMember(String uid, {required String name, required String email, required String phone}) =>
    _send(_db.collection('members').doc(uid).set({
      'name': name,
      'email': email,
      'phone': phone,
      // The rules check createdAt == request.time, so only the server may fill it in.
      'createdAt': FieldValue.serverTimestamp(),
    }));

Future<void> updateMember(String uid, {required String name, required String phone}) =>
    _send(_db.collection('members').doc(uid).update({'name': name, 'phone': phone}));

// ---- Issues ----

Future<String> createIssue(
  String uid, {
  required String title,
  required String description,
  required String status,
  String? dueDate,
}) async {
  final ref = await _send(_db.collection('issues').add({
    'title': title,
    'description': description,
    'status': status,
    'dueDate': dueDate,
    'ownerId': uid,
    'createdAt': FieldValue.serverTimestamp(),
  }));
  return ref.id;
}

/// Only title, description, status and dueDate may change (rule: isContentEdit).
Future<void> updateIssue(String id, {required String title, required String description, required String status, String? dueDate}) =>
    _send(_db.collection('issues').doc(id).update({
      'title': title,
      'description': description,
      'status': status,
      'dueDate': dueDate,
    }));

/// Deletes an issue and all of its tasks in one atomic batch: either everything
/// is deleted or nothing is. Allowed for the issue's owner and for admins.
Future<void> deleteIssueWithTasks(String issueId, Iterable<String> taskIds) {
  final batch = _db.batch();
  for (final id in taskIds) {
    batch.delete(_db.collection('tasks').doc(id));
  }
  batch.delete(_db.collection('issues').doc(issueId));
  return _send(batch.commit());
}

// ---- Tasks ----

Future<String> createTask(
  String uid, {
  required String issueId,
  required String title,
  required String description,
  required String status,
  String? assigneeId,
  String? dueDate,
}) async {
  final ref = await _send(_db.collection('tasks').add({
    'issueId': issueId,
    'title': title,
    'description': description,
    'status': status,
    'assigneeId': assigneeId,
    'dueDate': dueDate,
    'createdBy': uid,
    'createdAt': FieldValue.serverTimestamp(),
  }));
  return ref.id;
}

Future<void> updateTask(String id, Map<String, Object?> patch) => _send(_db.collection('tasks').doc(id).update(patch));

/// Claim an unassigned task. The rules only allow it while assigneeId is still
/// null, so if two people tap at once, the second one is refused by the server.
Future<void> takeTask(String id, String uid) async {
  try {
    await _send(_db.collection('tasks').doc(id).update({'assigneeId': uid}));
  } on FirebaseException catch (e) {
    if (e.code == 'permission-denied') throw const AppException('already-taken');
    rethrow;
  }
}

Future<void> deleteTask(String id) => _send(_db.collection('tasks').doc(id).delete());

// ---- Comments (on a task, or on an issue as a whole) ----

/// The two comment collections have the same shape; only the parent field differs.
enum CommentKind {
  task('comments', 'taskId'),
  issue('issueComments', 'issueId');

  const CommentKind(this.collection, this.parentField);
  final String collection;
  final String parentField;
}

Future<void> addComment(CommentKind kind, String parentId, String uid, String text) =>
    _send(_db.collection(kind.collection).add({
      kind.parentField: parentId,
      'authorId': uid,
      'text': text,
      'createdAt': FieldValue.serverTimestamp(),
    }));

Future<void> updateComment(CommentKind kind, String id, String text) =>
    _send(_db.collection(kind.collection).doc(id).update({'text': text}));

Future<void> deleteComment(CommentKind kind, String id) => _send(_db.collection(kind.collection).doc(id).delete());

// ---- Admin ----

/// Removes a member: records the ban (with a copy of their profile), frees the
/// tasks they held, and deletes their profile, all in one batch.
Future<void> kickMember(String adminUid, Member member, Iterable<String> heldTaskIds) {
  final batch = _db.batch();
  batch.set(_db.collection('bans').doc(member.id), {
    'name': member.name,
    'email': member.email,
    'phone': member.phone,
    'memberCreatedAt': member.createdAt,
    'bannedBy': adminUid,
    'createdAt': FieldValue.serverTimestamp(),
  });
  for (final id in heldTaskIds) {
    batch.update(_db.collection('tasks').doc(id), {'assigneeId': null});
  }
  batch.delete(_db.collection('members').doc(member.id));
  return _send(batch.commit());
}

/// Lets a removed person back in and restores their profile exactly as it was.
Future<void> unbanMember(Ban ban) {
  final batch = _db.batch();
  batch.delete(_db.collection('bans').doc(ban.id));
  if (ban.phone.isNotEmpty) {
    batch.set(_db.collection('members').doc(ban.id), {
      'name': ban.name,
      'email': ban.email,
      'phone': ban.phone,
      'createdAt': ban.memberCreatedAt,
    });
  }
  return _send(batch.commit());
}
