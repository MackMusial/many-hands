// Port of src/pages/Members.jsx: the member directory with search.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../navigation.dart';
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../ui/theme.dart';
import '../util/filter.dart';
import '../util/phone.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final uid = context.read<AuthState>().uid;
    final query = _search.text.trim();
    final shown = filterMembers(data.members, query);
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);

    return Scaffold(
      appBar: AppBar(title: const Text('Members')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        Text('${plural(data.members.length, 'person', 'people')} pitching in with $communityName.', style: muted),
        AppTextField(
          controller: _search,
          label: 'Search by name, email or phone',
          voice: VoiceMode.search,
          prefixIcon: Icons.search,
          capitalization: TextCapitalization.none,
          suffix: query.isEmpty ? null : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close), onPressed: _search.clear),
        ),
        if (query.isNotEmpty) Text('Showing ${shown.length} of ${data.members.length}', style: muted),
        if (shown.isEmpty && query.isNotEmpty)
          EmptyNote('No members match "$query". Try part of a name, an email, or a phone number.')
        else
          for (final m in shown)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: MemberAvatar(id: m.id, name: m.name, size: 44),
                title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${m.email}\n${displayPhone(m.phone)}'),
                isThreeLine: true,
                trailing: m.id == uid ? const Tag('You', tone: Tone.accent) : const Icon(Icons.chevron_right),
                onTap: () => openMember(context, m.id),
              ),
            ),
      ]),
    );
  }
}
