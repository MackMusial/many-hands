// Port of src/pages/Issues.jsx: search, Active/Resolved/All, and the issue list.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation.dart';
import '../state/data_store.dart';
import '../util/filter.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

class IssuesScreen extends StatefulWidget {
  const IssuesScreen({super.key});

  @override
  State<IssuesScreen> createState() => _IssuesScreenState();
}

class _IssuesScreenState extends State<IssuesScreen> {
  final _search = TextEditingController();
  String _view = 'active'; // Resolved issues are hidden by default.

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {})); // Re-filter as you type.
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final issues = context.watch<DataStore>().issues;
    final shown = filterIssues(issues, view: _view, search: _search.text);
    final query = _search.text.trim();
    final filtering = _view != 'all' || query.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Issues'), actions: [
        IconButton(tooltip: 'Ask Many Hands (AI search)', icon: const Icon(Icons.auto_awesome), onPressed: () => openAsk(context)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openIssueForm(context),
        icon: const Icon(Icons.add),
        label: const Text('New issue'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
        AppTextField(
          controller: _search,
          label: 'Search issues',
          voice: VoiceMode.search,
          prefixIcon: Icons.search,
          textInputAction: TextInputAction.search,
          suffix: query.isEmpty
              ? null
              : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close), onPressed: _search.clear),
        ),
        const SizedBox(height: 4),
        SegmentedButton<String>(
          segments: [for (final e in issueViews.entries) ButtonSegment(value: e.key, label: Text(e.value))],
          selected: {_view},
          onSelectionChanged: (s) => setState(() => _view = s.first),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(filtering ? 'Showing ${shown.length} of ${issues.length}' : plural(issues.length, 'issue'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        if (shown.isEmpty)
          EmptyNote(
            issues.isEmpty
                ? 'No issues yet. Start the first one.'
                : query.isNotEmpty
                    ? 'No ${_view == 'all' ? '' : '${issueViews[_view]!.toLowerCase()} '}issues match "$query".'
                    : (_view == 'resolved' ? 'Nothing has been resolved yet.' : 'No active issues. Everything is resolved.'),
            action: filtering && issues.isNotEmpty
                ? TextButton(
                    onPressed: () => setState(() {
                      _search.clear();
                      _view = 'all';
                    }),
                    child: const Text('Show all issues'),
                  )
                : null,
          )
        else
          for (final issue in shown) IssueCard(issue: issue),
      ]),
    );
  }
}
