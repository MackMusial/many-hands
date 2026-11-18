// Port of src/components/cards.jsx: the cards for issues and tasks.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../navigation.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../ui/theme.dart';
import '../util/health.dart';
import 'common.dart';

/// "Take this task": assigns an unclaimed task to the signed-in member.
class TakeButton extends StatelessWidget {
  const TakeButton({super.key, required this.taskId, this.expand = false});
  final String taskId;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().uid;
    return AsyncButton(
      label: 'Take this task',
      busyLabel: 'Taking…',
      icon: Icons.front_hand_outlined,
      kind: ButtonKind.tonal,
      expand: expand,
      onPressed: () async {
        await api.takeTask(taskId, uid);
        if (context.mounted) showMessage(context, "It's yours. Thanks for pitching in!");
      },
    );
  }
}

class IssueCard extends StatelessWidget {
  const IssueCard({super.key, required this.issue});
  final Issue issue;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final uid = context.read<AuthState>().uid;
    final theme = Theme.of(context);
    final health = issueHealth(data.tasksFor(issue.id));
    final owner = issue.ownerId == uid ? 'you' : data.nameOf(issue.ownerId);
    final barTone = switch (health.label) {
      'Covered' => Tone.covered,
      'Thin' => Tone.thin,
      'At risk' => Tone.risk,
      _ => Tone.orphan,
    };
    return Card(
      child: InkWell(
        onTap: () => openIssue(context, issue.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(issue.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('Owner: $owner · ${issueStatusLabels[issue.status]}',
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                ]),
              ),
              const SizedBox(width: 8),
              HealthTag(health.label),
            ]),
            if (issue.dueDate != null) ...[
              const SizedBox(height: 8),
              DueTag(dueDate: issue.dueDate, status: issue.status),
            ],
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: health.total == 0 ? 0 : health.assigned / health.total,
                minHeight: 6,
                color: toneColors(context, barTone).fg,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              health.total == 0
                  ? 'No tasks yet'
                  : '${health.assigned} of ${health.total} ${health.total == 1 ? 'task has' : 'tasks have'} someone',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ]),
        ),
      ),
    );
  }
}

/// An unclaimed task, with a big Take button right on the card.
class OpenTaskCard extends StatelessWidget {
  const OpenTaskCard({super.key, required this.task, this.issueTitle});
  final Task task;
  final String? issueTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: () => openTask(context, task.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (issueTitle != null)
              Text(issueTitle!, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            Text(task.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (task.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(task.description,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              ),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              const HealthTag('Unclaimed'),
              DueTag(dueDate: task.dueDate, status: task.status),
            ]),
            const SizedBox(height: 10),
            TakeButton(taskId: task.id, expand: true),
          ]),
        ),
      ),
    );
  }
}

/// A task someone holds: status, issue, due date, and who holds it.
class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.task, this.showIssue = true, this.showHolder = true});
  final Task task;
  final bool showIssue;
  final bool showHolder;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final uid = context.read<AuthState>().uid;
    final theme = Theme.of(context);
    final mine = task.assigneeId == uid;
    final holder = task.assigneeId == null ? 'No one yet' : (mine ? 'You' : data.nameOf(task.assigneeId));
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Card(
      color: mine ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35) : null,
      child: InkWell(
        onTap: () => openTask(context, task.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(task.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              StatusTag(task.status),
            ]),
            if (showIssue) Text(data.issueById[task.issueId]?.title ?? 'Issue removed', style: muted),
            if (task.dueDate != null) ...[
              const SizedBox(height: 8),
              DueTag(dueDate: task.dueDate, status: task.status),
            ],
            if (showHolder) ...[
              const SizedBox(height: 8),
              Row(children: [
                if (task.assigneeId != null) ...[
                  MemberAvatar(id: task.assigneeId!, name: data.nameOf(task.assigneeId), size: 24),
                  const SizedBox(width: 8),
                ],
                Expanded(child: Text(holder, style: muted)),
                if (mine) const Tag('Yours', tone: Tone.accent),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
