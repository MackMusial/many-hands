// Port of src/pages/IssueDetail.jsx: the issue, its health, its tasks grouped by
// status, and the discussion.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../navigation.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../ui/theme.dart';
import '../util/health.dart';
import '../widgets/cards.dart';
import '../widgets/comments.dart';
import '../widgets/common.dart';

class IssueDetailScreen extends StatelessWidget {
  const IssueDetailScreen({super.key, required this.issueId});
  final String issueId;

  Future<void> _delete(BuildContext context, Issue issue, List<Task> tasks) async {
    final ok = await confirmDialog(
      context,
      title: tasks.isEmpty ? 'Delete this issue for everyone?' : 'Delete this issue and its ${plural(tasks.length, 'task')} for everyone?',
    );
    if (!ok || !context.mounted) return;
    try {
      await api.deleteIssueWithTasks(issue.id, tasks.map((t) => t.id));
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final auth = context.watch<AuthState>();
    final issue = data.issueById[issueId];
    if (issue == null) {
      return const GoneScreen(title: 'This issue is gone.', message: 'It may have been deleted by its owner.');
    }
    final theme = Theme.of(context);
    final tasks = data.tasksFor(issue.id);
    final health = issueHealth(tasks);
    final groups = groupTasks(tasks);
    final isOwner = issue.ownerId == auth.uid;
    final canDelete = isOwner || auth.isAdmin;
    final ownerName = isOwner ? 'you' : data.nameOf(issue.ownerId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Issue'),
        actions: [
          IconButton(tooltip: 'Edit issue', icon: const Icon(Icons.edit_outlined), onPressed: () => openIssueForm(context, issue: issue)),
          if (canDelete)
            IconButton(
              tooltip: 'Delete issue',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(context, issue, tasks),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openTaskForm(context, issueId: issue.id),
        icon: const Icon(Icons.add_task),
        label: const Text('Add a task'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
        Text(issue.title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        if (issue.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(issue.description)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          StatusTag(issue.status),
          DueTag(dueDate: issue.dueDate, status: issue.status),
          ActionChip(
            avatar: MemberAvatar(id: issue.ownerId, name: data.nameOf(issue.ownerId), size: 24),
            label: Text('Owner: $ownerName'),
            onPressed: () => openMember(context, issue.ownerId),
          ),
        ]),
        if (auth.isAdmin && !isOwner)
          const Padding(padding: EdgeInsets.only(top: 8), child: LockNote('You can delete this as an admin.')),
        const SizedBox(height: 16),
        _HealthCard(health: health),
        SectionHeader('Who\'s on what', subtitle: "Take a task and it's yours. After that, only you can change it."),
        _Group(title: 'Unclaimed', chip: 'Unclaimed', tasks: groups.unclaimed, open: true, empty: 'Nothing here. Every task has someone.'),
        _Group(title: 'To do', chip: 'Thin', tasks: groups.todo, empty: 'Nobody is waiting to start.'),
        _Group(title: 'Doing', chip: 'Covered', tasks: groups.doing, empty: 'Nothing underway yet.'),
        _Group(title: 'Done', chip: 'Covered', tasks: groups.done, empty: 'Nothing finished yet.'),
        CommentsSection(kind: api.CommentKind.issue, parentId: issue.id),
      ]),
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.health});
  final Health health;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = switch (health.label) {
      'Covered' => Tone.covered,
      'Thin' => Tone.thin,
      'At risk' => Tone.risk,
      _ => Tone.orphan,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          SizedBox(
            width: 84,
            height: 84,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(
                value: health.total == 0 ? 0 : health.assigned / health.total,
                strokeWidth: 8,
                color: toneColors(context, tone).fg,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
              Center(
                child: Text('${health.assigned}/${health.total}',
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              HealthTag(health.label),
              const SizedBox(height: 6),
              Text(healthSentence(health), style: theme.textTheme.titleMedium),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.chip, required this.tasks, required this.empty, this.open = false});
  final String title;
  final String chip;
  final List<Task> tasks;
  final String empty;
  final bool open;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('$title  ', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            Text('${tasks.length}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const Spacer(),
            HealthTag(chip),
          ]),
          const SizedBox(height: 4),
          if (tasks.isEmpty)
            EmptyNote(empty)
          else
            for (final t in tasks) open ? OpenTaskCard(task: t) : TaskCard(task: t, showIssue: false),
        ]),
      );
}
