// One place for "open screen X". Each pushes a full-screen page with a back
// arrow on top of the current one: the simplest navigation Flutter offers.
import 'package:flutter/material.dart';

import 'models.dart';
import 'screens/ask_screen.dart';
import 'screens/issue_detail_screen.dart';
import 'screens/issue_form_screen.dart';
import 'screens/member_profile_screen.dart';
import 'screens/task_form_screen.dart';
import 'screens/task_screen.dart';

/// Lets main.dart pop back to the first screen when someone logs out.
final navigatorKey = GlobalKey<NavigatorState>();

Future<T?> _push<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

/// AI search. [question] asks right away (used by the Home search box).
void openAsk(BuildContext context, {String? question}) => _push(context, AskScreen(initialQuestion: question));

void openIssue(BuildContext context, String issueId) => _push(context, IssueDetailScreen(issueId: issueId));

void openTask(BuildContext context, String taskId) => _push(context, TaskScreen(taskId: taskId));

void openMember(BuildContext context, String memberId) => _push(context, MemberProfileScreen(memberId: memberId));

/// New issue when [issue] is null, otherwise edit it.
void openIssueForm(BuildContext context, {Issue? issue}) => _push(context, IssueFormScreen(issue: issue));

/// After creating something, swap the form for the new item's page, so Back
/// goes to where you started instead of back into the form.
void replaceWithIssue(BuildContext context, String issueId) =>
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => IssueDetailScreen(issueId: issueId)));

void replaceWithTask(BuildContext context, String taskId) =>
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TaskScreen(taskId: taskId)));

/// New task on [issueId] when [task] is null, otherwise edit it.
void openTaskForm(BuildContext context, {required String issueId, Task? task}) =>
    _push(context, TaskFormScreen(issueId: issueId, task: task));
