// Port of src/pages/TaskPanel.jsx: one task, what you're allowed to do with it,
// and its comments. What's shown depends on who you are:
//   - holder of the task:  change status, edit, give it back, delete
//   - owner of the issue:  reassign or delete
//   - anyone else:         take it if it's free, comment
// The Firestore rules enforce the same split, so hiding buttons is only a courtesy.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../navigation.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../widgets/cards.dart';
import '../widgets/comments.dart';
import '../widgets/common.dart';
import '../widgets/member_picker.dart';

class TaskScreen extends StatelessWidget {
  const TaskScreen({super.key, required this.taskId});
  final String taskId;

  Future<void> _run(BuildContext context, Future<void> Function() action, [String? success]) async {
    try {
      await action();
      if (success != null && context.mounted) showMessage(context, success);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, Task task) async {
    if (!await confirmDialog(context, title: 'Delete this task for everyone?')) return;
    if (!context.mounted) return;
    await _run(context, () async {
      await api.deleteTask(task.id);
      if (context.mounted) Navigator.pop(context);
    });
  }

  Future<void> _reassign(BuildContext context, Task task) async {
    final choice = await pickMember(context, currentId: task.assigneeId);
    if (choice == null || !context.mounted) return;
    // An unassigned task can't be underway, so freeing it also resets the status.
    final patch = choice == unassignedChoice ? {'assigneeId': null, 'status': 'todo'} : {'assigneeId': choice};
    await _run(context, () => api.updateTask(task.id, patch), 'Assignment updated.');
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final auth = context.watch<AuthState>();
    final task = data.taskById[taskId];
    if (task == null) return const GoneScreen(title: 'This task is gone.', message: "It's no longer on the board.");

    final theme = Theme.of(context);
    final issue = data.issueById[task.issueId];
    final mine = task.assigneeId == auth.uid;
    final issueOwner = issue?.ownerId == auth.uid;
    final holderName = data.nameOf(task.assigneeId);

    return Scaffold(
      appBar: AppBar(title: const Text('Task')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          StatusTag(task.status),
          DueTag(dueDate: task.dueDate, status: task.status),
        ]),
        const SizedBox(height: 8),
        Text(task.title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),

        // Who has it.
        if (task.assigneeId != null)
          Card(
            child: ListTile(
              leading: MemberAvatar(id: task.assigneeId!, name: holderName),
              title: Text('Assigned to ${mine ? 'you' : holderName}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openMember(context, task.assigneeId!),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text("No one yet. Take it and it's yours."),
                const SizedBox(height: 10),
                TakeButton(taskId: task.id),
              ]),
            ),
          ),

        // What it is.
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Description', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(task.description.isEmpty ? 'No description yet.' : task.description),
              const Divider(height: 24),
              InkWell(
                onTap: issue == null ? null : () => openIssue(context, issue.id),
                child: Text.rich(TextSpan(children: [
                  const TextSpan(text: 'Part of '),
                  TextSpan(
                    text: issue?.title ?? 'this issue',
                    style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: ' · created by ${data.nameOf(task.createdBy)}'),
                ])),
              ),
            ]),
          ),
        ),

        // What you can do with it.
        if (mine) ...[
          const SizedBox(height: 8),
          Text('Update status', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: [for (final e in taskStatusLabels.entries) ButtonSegment(value: e.key, label: Text(e.value))],
            selected: {task.status},
            onSelectionChanged: (s) => _run(context, () => api.updateTask(task.id, {'status': s.first})),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => openTaskForm(context, issueId: task.issueId, task: task),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit task'),
            ),
            AsyncButton(
              label: 'Give it back',
              kind: ButtonKind.outlined,
              icon: Icons.undo,
              onPressed: () => api.updateTask(task.id, {'assigneeId': null, 'status': 'todo'}),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
              onPressed: () => _delete(context, task),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
            ),
          ]),
        ] else if (issueOwner) ...[
          const SizedBox(height: 8),
          const LockNote("You own this issue, so you can reassign or delete this task."),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => _reassign(context, task),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Reassign'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
              onPressed: () => _delete(context, task),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
            ),
          ]),
        ] else if (task.assigneeId != null)
          LockNote('Only ${firstName(holderName)} can edit, update or delete this task.')
        else
          const LockNote('Whoever takes this task can edit or delete it.'),

        CommentsSection(kind: api.CommentKind.task, parentId: task.id),
      ]),
    );
  }
}
