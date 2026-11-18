// Port of src/pages/Admin.jsx. Only reachable for admins (admins/{uid} exists),
// and the rules re-check isAdmin() on every admin write anyway.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../navigation.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../ui/theme.dart';
import '../widgets/common.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  // Only admins may list these, so they load here instead of in DataStore.
  final _admins = FirebaseFirestore.instance.collection('admins').snapshots().map((s) => s.docs.map((d) => d.id).toSet());
  final _bans = FirebaseFirestore.instance.collection('bans').snapshots().map((s) => s.docs.map(Ban.fromDoc).toList());

  Future<void> _kick(Member m, List<String> held) async {
    final ok = await confirmDialog(
      context,
      title: 'Remove ${m.name}?',
      message: "They won't be able to use the app.${held.isEmpty ? '' : ' Their ${plural(held.length, 'task goes', 'tasks go')} back to Unclaimed.'}",
      confirmLabel: 'Remove',
      cancelLabel: 'Cancel',
    );
    if (!ok || !mounted) return;
    try {
      await api.kickMember(context.read<AuthState>().uid, m, held);
      if (mounted) showMessage(context, '${m.name} was removed.');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteIssue(Issue issue, List<String> taskIds) async {
    final ok = await confirmDialog(
      context,
      title: taskIds.isEmpty ? 'Delete this issue for everyone?' : 'Delete this issue and its ${plural(taskIds.length, 'task')} for everyone?',
      message: issue.title,
    );
    if (!ok || !mounted) return;
    try {
      await api.deleteIssueWithTasks(issue.id, taskIds);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final uid = context.read<AuthState>().uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Admin')),
      body: StreamBuilder<Set<String>>(
        stream: _admins,
        builder: (context, adminSnap) {
          final adminIds = adminSnap.data ?? const <String>{};
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
            const Text('Remove members who shouldn\'t be here, and edit or delete any issue. Other admins can\'t be removed from here.'),
            SectionHeader('Members', subtitle: plural(data.members.length, 'member')),
            for (final m in data.members)
              Card(
                child: ListTile(
                  leading: MemberAvatar(id: m.id, name: m.name),
                  title: Text(m.name),
                  subtitle: Text(m.email),
                  onTap: () => openMember(context, m.id),
                  trailing: m.id == uid
                      ? const Tag('You', tone: Tone.accent)
                      : adminIds.contains(m.id)
                          ? const Tag('Admin', tone: Tone.orphan)
                          : TextButton(
                              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                              onPressed: () => _kick(m, data.tasks.where((t) => t.assigneeId == m.id).map((t) => t.id).toList()),
                              child: const Text('Remove'),
                            ),
                ),
              ),
            const SectionHeader('Removed'),
            StreamBuilder<List<Ban>>(
              stream: _bans,
              builder: (context, snap) {
                if (!snap.hasData) return const LinearProgressIndicator();
                final bans = snap.data!;
                if (bans.isEmpty) return const EmptyNote('Nobody has been removed.');
                return Column(children: [
                  for (final b in bans)
                    Card(
                      child: ListTile(
                        leading: MemberAvatar(id: b.id, name: b.name),
                        title: Text(b.name.isEmpty ? 'Unknown member' : b.name),
                        subtitle: Text('${b.email}\nRemoved ${formatWhen(b.created).toLowerCase()}'),
                        isThreeLine: true,
                        trailing: AsyncButton(
                          label: 'Let back in',
                          busyLabel: '…',
                          kind: ButtonKind.text,
                          onPressed: () => api.unbanMember(b),
                        ),
                      ),
                    ),
                ]);
              },
            ),
            SectionHeader('All issues', subtitle: plural(data.issues.length, 'issue')),
            for (final i in data.issues)
              Builder(builder: (context) {
                final taskIds = data.tasksFor(i.id).map((t) => t.id).toList();
                return Card(
                  child: ListTile(
                    title: Text(i.title),
                    subtitle: Text('By ${i.ownerId == uid ? 'you' : data.nameOf(i.ownerId)} · ${plural(taskIds.length, 'task')}'),
                    onTap: () => openIssue(context, i.id),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => openIssueForm(context, issue: i)),
                      IconButton(
                        tooltip: 'Delete',
                        icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                        onPressed: () => _deleteIssue(i, taskIds),
                      ),
                    ]),
                  ),
                );
              }),
          ]);
        },
      ),
    );
  }
}
