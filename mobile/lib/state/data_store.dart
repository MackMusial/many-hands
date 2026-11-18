// Port of src/lib/data.jsx. Three live listeners (members, issues, tasks) keep
// an in-memory copy of the community's shared data; every screen reads from here
// and filters locally. For a community of a few dozen people and a few hundred
// tasks, this is simpler and faster than a separate query per screen.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models.dart';

class DataStore extends ChangeNotifier {
  final _db = FirebaseFirestore.instance;
  final _subs = <StreamSubscription<Object?>>[];
  bool _active = false;

  List<Member>? _members;
  List<Issue>? _issues;
  List<Task>? _tasks;

  // Lookup tables rebuilt whenever a list changes, so screens don't search lists repeatedly.
  Map<String, Member> memberById = {};
  Map<String, Issue> issueById = {};
  Map<String, Task> taskById = {};
  Map<String, List<Task>> _tasksByIssue = {};

  /// Called by main.dart: on for a signed-in member, off otherwise. Turning it
  /// off cancels the listeners, so a signed-out phone stops reading data.
  void setActive(bool active) {
    if (active == _active) return;
    _active = active;
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
    _members = null;
    _issues = null;
    _tasks = null;
    if (active) {
      _subs.add(_db.collection('members').snapshots().listen((s) {
        final list = s.docs.map(Member.fromDoc).toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        _members = list;
        memberById = {for (final m in list) m.id: m};
        notifyListeners();
      }, onError: _onError));
      _subs.add(_db.collection('issues').snapshots().listen((s) {
        // Newest first.
        final list = s.docs.map(Issue.fromDoc).toList()..sort((a, b) => b.created.compareTo(a.created));
        _issues = list;
        issueById = {for (final i in list) i.id: i};
        notifyListeners();
      }, onError: _onError));
      _subs.add(_db.collection('tasks').snapshots().listen((s) {
        // Oldest first.
        final list = s.docs.map(Task.fromDoc).toList()..sort((a, b) => a.created.compareTo(b.created));
        _tasks = list;
        taskById = {for (final t in list) t.id: t};
        _tasksByIssue = {};
        for (final t in list) {
          (_tasksByIssue[t.issueId] ??= []).add(t);
        }
        notifyListeners();
      }, onError: _onError));
    }
    notifyListeners();
  }

  void _onError(Object e) => debugPrint('data listener failed: $e');

  bool get loading => _members == null || _issues == null || _tasks == null;
  List<Member> get members => _members ?? const [];
  List<Issue> get issues => _issues ?? const [];
  List<Task> get tasks => _tasks ?? const [];

  List<Task> tasksFor(String issueId) => _tasksByIssue[issueId] ?? const [];

  String nameOf(String? id) => memberById[id]?.name ?? 'A former member';

  /// Tasks whose issue was deleted can't be opened, so screens skip them.
  bool hasIssue(Task t) => issueById.containsKey(t.issueId);

  /// Member Workload Indicator: unfinished tasks a member holds across all issues.
  int activeTaskCount(String memberId) => tasks.where((t) => t.assigneeId == memberId && t.status != 'done').length;

  @override
  void dispose() {
    setActive(false);
    super.dispose();
  }
}
