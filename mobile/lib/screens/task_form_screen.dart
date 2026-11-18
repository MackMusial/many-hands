// Port of src/pages/TaskForm.jsx: create a task on an issue, or edit one you hold.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../navigation.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/member_picker.dart';
import 'unsaved_changes.dart';

class TaskFormScreen extends StatefulWidget {
  const TaskFormScreen({super.key, required this.issueId, this.task});
  final String issueId;

  /// Null for a new task.
  final Task? task;

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.task?.title);
  late final _description = TextEditingController(text: widget.task?.description);
  late String _status = widget.task?.status ?? 'todo';
  late String? _assigneeId = widget.task?.assigneeId;
  late String? _dueDate = widget.task?.dueDate;
  late final Map<String, Object?> _initial = _values;
  bool _saved = false;

  bool get _isEdit => widget.task != null;

  Map<String, Object?> get _values => {
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'assigneeId': _assigneeId,
        'dueDate': _dueDate,
        // An unassigned task can't be underway.
        'status': _assigneeId == null ? 'todo' : _status,
      };

  @override
  void initState() {
    super.initState();
    _initial;
    for (final c in [_title, _description]) {
      c.addListener(() => setState(() {}));
    }
  }

  Future<void> _chooseAssignee() async {
    final choice = await pickMember(context, currentId: _assigneeId);
    if (choice == null) return;
    setState(() => _assigneeId = choice == unassignedChoice ? null : choice);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final uid = context.read<AuthState>().uid;
    final v = _values;
    if (_isEdit) {
      await api.updateTask(widget.task!.id, v);
      _saved = true;
      if (mounted) Navigator.pop(context);
    } else {
      final id = await api.createTask(
        uid,
        issueId: widget.issueId,
        title: v['title'] as String,
        description: v['description'] as String,
        status: v['status'] as String,
        assigneeId: _assigneeId,
        dueDate: _dueDate,
      );
      _saved = true;
      if (mounted) replaceWithTask(context, id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final theme = Theme.of(context);

    // Only the person holding a task may edit it (rules: assigneeId == uid).
    if (_isEdit && widget.task!.assigneeId != auth.uid) {
      final holder = widget.task!.assigneeId;
      return Scaffold(
        appBar: AppBar(title: const Text('Edit task')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: LockNote(holder == null
              ? 'Take this task first, then you can edit it.'
              : 'Only ${firstName(data.nameOf(holder))} can edit this task.'),
        ),
      );
    }

    final unassigned = _assigneeId == null;
    final holder = unassigned ? null : (_assigneeId == auth.uid ? 'you' : firstName(data.nameOf(_assigneeId)));

    return UnsavedChangesGuard(
      dirty: !_saved && hasUnsavedChanges(_initial, _values),
      child: Scaffold(
        appBar: AppBar(title: Text(_isEdit ? 'Edit task' : 'New task')),
        body: Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(_isEdit ? "It's assigned to you, so it's yours to change." : 'Add something the group needs done.'),
            if (!_isEdit)
              Text('On: ${data.issueById[widget.issueId]?.title ?? ''}',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            AppTextField(
              controller: _title,
              label: 'Title',
              hint: 'e.g. Bring 2 folding tables',
              maxLength: 120,
              validator: (v) => requiredText(v, 'a title'),
              textInputAction: TextInputAction.next,
            ),
            AppTextField(
              controller: _description,
              label: 'Description',
              hint: 'What does this involve? Where?',
              maxLength: 2000,
              minLines: 3,
              maxLines: 8,
            ),
            DueDateField(value: _dueDate, onChanged: (d) => setState(() => _dueDate = d)),
            const SizedBox(height: 8),
            Text('Assign to', style: theme.textTheme.labelLarge),
            Card(
              child: ListTile(
                leading: unassigned
                    ? const CircleAvatar(child: Text('?'))
                    : MemberAvatar(id: _assigneeId!, name: data.nameOf(_assigneeId)),
                title: Text(unassigned
                    ? 'Leave unassigned'
                    : '${data.nameOf(_assigneeId)}${_assigneeId == auth.uid ? ' (you)' : ''}'),
                subtitle: Text(unassigned ? 'Anyone can take it' : workloadLabel(data.activeTaskCount(_assigneeId!))),
                trailing: const Text('Change'),
                onTap: _chooseAssignee,
              ),
            ),
            if (!unassigned) ...[
              const SizedBox(height: 8),
              Text('Status', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: [for (final e in taskStatusLabels.entries) ButtonSegment(value: e.key, label: Text(e.value))],
                selected: {_status},
                onSelectionChanged: (s) => setState(() => _status = s.first),
              ),
            ],
            const SizedBox(height: 12),
            LockNote(unassigned
                ? 'You can create a task for anyone. Whoever takes this one can then edit it, change its status, or delete it.'
                : "Once it's saved, only $holder can edit it, change its status, or delete it."),
            const SizedBox(height: 16),
            AsyncButton(label: _isEdit ? 'Save changes' : 'Create task', busyLabel: 'Saving…', onPressed: _save, expand: true),
          ]),
        ),
      ),
    );
  }
}
