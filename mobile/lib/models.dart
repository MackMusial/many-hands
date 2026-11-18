// Plain Dart classes for each Firestore document type (see the README's data model).
// fromDoc() reads a document defensively: a missing field becomes a safe default
// instead of crashing the app, since any client could have written older shapes.
import 'package:cloud_firestore/cloud_firestore.dart';

typedef Doc = DocumentSnapshot<Map<String, dynamic>>;

/// serverTimestamp() is null in the local copy until the server confirms the write.
/// Treat "pending" as "now", like the web app does.
DateTime _createdOf(Map<String, dynamic> d) => (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();

String _str(Object? v) => v is String ? v : '';
String? _optStr(Object? v) => v is String && v.isNotEmpty ? v : null;

class Member {
  Member({required this.id, required this.name, required this.email, required this.phone, this.createdAt});

  factory Member.fromDoc(Doc doc) {
    final d = doc.data() ?? {};
    return Member(
      id: doc.id,
      name: _str(d['name']),
      email: _str(d['email']),
      phone: _str(d['phone']),
      createdAt: d['createdAt'] as Timestamp?,
    );
  }

  final String id;
  final String name;
  final String email;
  final String phone;

  /// Kept as the raw Timestamp: a ban must copy it exactly (see firestore.rules).
  final Timestamp? createdAt;
}

class Issue {
  Issue({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.ownerId,
    required this.created,
    this.dueDate,
  });

  factory Issue.fromDoc(Doc doc) {
    final d = doc.data() ?? {};
    return Issue(
      id: doc.id,
      title: _str(d['title']),
      description: _str(d['description']),
      status: _str(d['status']).isEmpty ? 'open' : d['status'] as String,
      ownerId: _str(d['ownerId']),
      dueDate: _optStr(d['dueDate']),
      created: _createdOf(d),
    );
  }

  final String id;
  final String title;
  final String description;

  /// 'open', 'in_progress' or 'resolved'.
  final String status;
  final String ownerId;

  /// 'YYYY-MM-DD' or null.
  final String? dueDate;
  final DateTime created;
}

class Task {
  Task({
    required this.id,
    required this.issueId,
    required this.title,
    required this.description,
    required this.status,
    required this.createdBy,
    required this.created,
    this.assigneeId,
    this.dueDate,
  });

  factory Task.fromDoc(Doc doc) {
    final d = doc.data() ?? {};
    return Task(
      id: doc.id,
      issueId: _str(d['issueId']),
      title: _str(d['title']),
      description: _str(d['description']),
      status: _str(d['status']).isEmpty ? 'todo' : d['status'] as String,
      assigneeId: _optStr(d['assigneeId']),
      dueDate: _optStr(d['dueDate']),
      createdBy: _str(d['createdBy']),
      created: _createdOf(d),
    );
  }

  final String id;
  final String issueId;
  final String title;
  final String description;

  /// 'todo', 'doing' or 'done'.
  final String status;

  /// The member holding this task, or null when it's unclaimed.
  final String? assigneeId;
  final String? dueDate;
  final String createdBy;
  final DateTime created;
}

class Comment {
  Comment({required this.id, required this.authorId, required this.text, this.created});

  factory Comment.fromDoc(Doc doc) {
    final d = doc.data() ?? {};
    return Comment(
      id: doc.id,
      authorId: _str(d['authorId']),
      text: _str(d['text']),
      created: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  final String id;
  final String authorId;
  final String text;

  /// Null while the server hasn't confirmed it yet ("Just now").
  final DateTime? created;
}

/// A removed member. Keeps a copy of their profile so an admin can let them back in.
class Ban {
  Ban({required this.id, required this.name, required this.email, required this.phone, this.memberCreatedAt, this.created});

  factory Ban.fromDoc(Doc doc) {
    final d = doc.data() ?? {};
    return Ban(
      id: doc.id,
      name: _str(d['name']),
      email: _str(d['email']),
      phone: _str(d['phone']),
      memberCreatedAt: d['memberCreatedAt'] as Timestamp?,
      created: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  final String id;
  final String name;
  final String email;
  final String phone;
  final Timestamp? memberCreatedAt;
  final DateTime? created;
}
