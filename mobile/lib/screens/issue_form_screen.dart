// Port of src/pages/IssueForm.jsx: create or edit an issue.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../navigation.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'unsaved_changes.dart';

class IssueFormScreen extends StatefulWidget {
  const IssueFormScreen({super.key, this.issue});

  /// Null for a new issue.
  final Issue? issue;

  @override
  State<IssueFormScreen> createState() => _IssueFormScreenState();
}

class _IssueFormScreenState extends State<IssueFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.issue?.title);
  late final _description = TextEditingController(text: widget.issue?.description);
  late String _status = widget.issue?.status ?? 'open';
  late String? _dueDate = widget.issue?.dueDate;
  late final Map<String, Object?> _initial = _values;
  bool _saved = false;

  bool get _isEdit => widget.issue != null;

  Map<String, Object?> get _values => {
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'status': _status,
        'dueDate': _dueDate,
      };

  @override
  void initState() {
    super.initState();
    _initial; // Snapshot the starting values now, before any typing.
    for (final c in [_title, _description]) {
      c.addListener(() => setState(() {}));
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final uid = context.read<AuthState>().uid;
    final v = _values;
    if (_isEdit) {
      await api.updateIssue(widget.issue!.id,
          title: v['title'] as String, description: v['description'] as String, status: _status, dueDate: _dueDate);
      _saved = true;
      if (mounted) Navigator.pop(context);
    } else {
      final id = await api.createIssue(uid,
          title: v['title'] as String, description: v['description'] as String, status: _status, dueDate: _dueDate);
      _saved = true;
      if (mounted) replaceWithIssue(context, id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final issue = widget.issue;
    final isOwner = issue == null || issue.ownerId == auth.uid;
    final ownerName = isOwner ? '${auth.member!.name} (you)' : data.nameOf(issue.ownerId);

    return UnsavedChangesGuard(
      dirty: !_saved && hasUnsavedChanges(_initial, _values),
      child: Scaffold(
        appBar: AppBar(title: Text(_isEdit ? 'Edit issue' : 'New issue')),
        body: Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(
              !_isEdit
                  ? 'Start something the group can pitch in on.'
                  : (isOwner ? "You started this one, so it's yours to change." : '${firstName(ownerName)} started this one. Anyone can edit it.'),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _title,
              label: 'Title',
              hint: 'e.g. Spring Coat Drive',
              maxLength: 120,
              validator: (v) => requiredText(v, 'a title'),
              textInputAction: TextInputAction.next,
            ),
            AppTextField(
              controller: _description,
              label: 'Description',
              hint: "What's this about? Where?",
              maxLength: 2000,
              minLines: 3,
              maxLines: 8,
            ),
            DueDateField(value: _dueDate, onChanged: (d) => setState(() => _dueDate = d)),
            const SizedBox(height: 8),
            Text('Status', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: [for (final e in issueStatusLabels.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {_status},
              onSelectionChanged: (s) => setState(() => _status = s.first),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: MemberAvatar(id: issue?.ownerId ?? auth.uid, name: isOwner ? auth.member!.name : ownerName),
              title: Text('Owner: $ownerName'),
              subtitle: const Text('Everyone can read and edit this issue and add tasks to it. Only the owner can delete it.'),
            ),
            const SizedBox(height: 16),
            AsyncButton(label: _isEdit ? 'Save changes' : 'Create issue', busyLabel: 'Saving…', onPressed: _save, expand: true),
          ]),
        ),
      ),
    );
  }
}
