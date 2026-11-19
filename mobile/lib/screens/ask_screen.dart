// AI search (Phase 5): ask about issues, tasks and members in plain English,
// typed or spoken. The answer comes from the aiSearch Cloud Function; the
// matching records are shown as the app's normal live cards, so they're
// tappable and always current (e.g. after you take a task).
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation.dart';
import '../services/ai_search.dart';
import '../state/data_store.dart';
import '../util/errors.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

const _examples = [
  'Unfinished tasks for the food drive',
  "What's overdue?",
  'My tasks due this week',
  'Tasks nobody has taken for the coat drive',
  'Who has time to help?',
  'Which active issues are about volunteers?',
];

class AskScreen extends StatefulWidget {
  const AskScreen({super.key, this.initialQuestion});
  final String? initialQuestion;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _question = TextEditingController();
  bool _busy = false;
  String? _asked; // the question the current result answers
  AiSearchResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuestion;
    if (q != null && q.trim().isNotEmpty) {
      _question.text = q;
      WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
    }
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _ask([String? text]) async {
    if (text != null) _question.text = text;
    final q = _question.text.trim();
    if (q.length < 3 || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await aiSearch(q);
      if (!mounted) return;
      setState(() {
        _result = result;
        _asked = q;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final theme = Theme.of(context);
    final result = _result;
    // Look the IDs up in the live data; skip anything deleted since the answer came back.
    final tasks = [for (final id in result?.taskIds ?? const <String>[]) ?data.taskById[id]];
    final issues = [for (final id in result?.issueIds ?? const <String>[]) ?data.issueById[id]];
    final people = [for (final id in result?.memberIds ?? const <String>[]) ?data.memberById[id]];

    return Scaffold(
      appBar: AppBar(title: const Text('Ask Many Hands')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        Text('Ask about issues, tasks or people in plain English. Type, or tap the mic and speak.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        AppTextField(
          controller: _question,
          label: 'Your question',
          hint: 'e.g. unfinished tasks for the food drive',
          prefixIcon: Icons.auto_awesome,
          maxLength: 300,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _ask(),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _ask,
          icon: const Icon(Icons.search),
          label: Text(_busy ? 'Searching…' : 'Ask'),
        ),
        const SizedBox(height: 16),

        if (_busy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text('Searching ${plural(data.issues.length, 'issue')} and ${plural(data.tasks.length, 'task')}…', textAlign: TextAlign.center),
        ] else if (_error != null)
          EmptyNote(_error!, action: TextButton(onPressed: _ask, child: const Text('Try again')))
        else if (result == null) ...[
          Text('Try one of these', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in _examples) ActionChip(label: Text(e), onPressed: () => _ask(e)),
          ]),
        ] else ...[
          // The answer, clearly labeled as AI-generated.
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.auto_awesome, size: 18, color: theme.colorScheme.onPrimaryContainer),
                  const SizedBox(width: 6),
                  Expanded(child: Text('"$_asked"', style: theme.textTheme.labelLarge, maxLines: 2, overflow: TextOverflow.ellipsis)),
                ]),
                const SizedBox(height: 8),
                Text(result.answer, style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
                const SizedBox(height: 8),
                Text('AI search can misunderstand a question. Check the details below.',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
              ]),
            ),
          ),
          if (tasks.isNotEmpty) ...[
            SectionHeader('Tasks', subtitle: plural(tasks.length, 'match', 'matches')),
            for (final t in tasks) t.assigneeId == null ? OpenTaskCard(task: t, issueTitle: data.issueById[t.issueId]?.title) : TaskCard(task: t),
          ],
          if (issues.isNotEmpty) ...[
            SectionHeader('Issues', subtitle: plural(issues.length, 'match', 'matches')),
            for (final i in issues) IssueCard(issue: i),
          ],
          if (people.isNotEmpty) ...[
            SectionHeader('People', subtitle: plural(people.length, 'match', 'matches')),
            for (final m in people)
              Card(
                child: ListTile(
                  leading: MemberAvatar(id: m.id, name: m.name),
                  title: Text(m.name),
                  subtitle: Text(workloadLabel(data.activeTaskCount(m.id))),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openMember(context, m.id),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Text('Ask something else', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in _examples.where((e) => e != _asked)) ActionChip(label: Text(e), onPressed: () => _ask(e)),
          ]),
        ],
      ]),
    );
  }
}
