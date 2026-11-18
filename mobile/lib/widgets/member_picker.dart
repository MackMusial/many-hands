// A searchable bottom sheet for choosing who a task is assigned to.
// With 20+ members, a scrollable, searchable list is easier than a dropdown.
// It shows each person's workload so tasks get spread fairly.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../util/filter.dart';
import 'common.dart';
import 'fields.dart';

/// Value returned when "Leave unassigned" is chosen.
const unassignedChoice = '';

/// Resolves to a member id, [unassignedChoice], or null if the sheet was dismissed.
Future<String?> pickMember(BuildContext context, {String? currentId}) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MemberPickerSheet(currentId: currentId),
    );

class _MemberPickerSheet extends StatefulWidget {
  const _MemberPickerSheet({this.currentId});
  final String? currentId;

  @override
  State<_MemberPickerSheet> createState() => _MemberPickerSheetState();
}

class _MemberPickerSheetState extends State<_MemberPickerSheet> {
  // A controller (instead of onChanged) so typed and spoken searches both re-filter.
  final _searchBox = TextEditingController();
  String get _search => _searchBox.text;

  @override
  void initState() {
    super.initState();
    _searchBox.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchBox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final uid = context.read<AuthState>().uid;
    // You first, then everyone else alphabetically.
    final people = filterMembers(data.members, _search)..sort((a, b) => (b.id == uid ? 1 : 0) - (a.id == uid ? 1 : 0));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: AppTextField(
            controller: _searchBox,
            label: 'Search members',
            prefixIcon: Icons.search,
            voice: VoiceMode.search,
            capitalization: TextCapitalization.words,
          ),
        ),
        Expanded(
          child: ListView(controller: scroll, children: [
            if (_search.isEmpty)
              ListTile(
                leading: const CircleAvatar(child: Text('?')),
                title: const Text('Leave unassigned'),
                subtitle: const Text('Anyone can take it'),
                trailing: widget.currentId == null ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, unassignedChoice),
              ),
            for (final m in people)
              ListTile(
                leading: MemberAvatar(id: m.id, name: m.name),
                title: Text(m.id == uid ? '${m.name} (you)' : m.name),
                subtitle: Text(workloadLabel(data.activeTaskCount(m.id))),
                trailing: widget.currentId == m.id ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, m.id),
              ),
          ]),
        ),
      ]),
    );
  }
}
