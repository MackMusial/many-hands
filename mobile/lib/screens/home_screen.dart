// Port of src/pages/Home.jsx: greeting, your tasks, tasks that need someone, active issues.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../navigation.dart';
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../util/dates.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onSeeAllIssues});
  final VoidCallback onSeeAllIssues;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // With hundreds of tasks, show a handful first so the screen stays scannable.
  static const _preview = 5;
  bool _allOpen = false;
  bool _allMine = false;

  String _timeOfDay(DateTime now) => now.hour < 12 ? 'morning' : (now.hour < 18 ? 'afternoon' : 'evening');

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final theme = Theme.of(context);
    final now = DateTime.now();
    final part = _timeOfDay(now);

    final active = sortedByDue(data.issues.where((i) => i.status != 'resolved'), (i) => i.dueDate);
    final open = sortedByDue(
        data.tasks.where((t) => t.status == 'todo' && t.assigneeId == null && data.hasIssue(t)), (t) => t.dueDate);
    final mine = sortedByDue(
        data.tasks.where((t) => t.assigneeId == auth.uid && t.status != 'done' && data.hasIssue(t)), (t) => t.dueDate);
    final overdue = mine.where((t) => isOverdue(t.dueDate, t.status)).length;

    return Scaffold(
      appBar: AppBar(title: const Text(communityName), actions: [
        IconButton(tooltip: 'Ask Many Hands (AI search)', icon: const Icon(Icons.auto_awesome), onPressed: () => openAsk(context)),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        Text('${DateFormat.EEEE().format(now)} $part'.toUpperCase(),
            style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, letterSpacing: 1)),
        const SizedBox(height: 4),
        Text('Good $part, ${firstName(auth.member!.name)}.',
            style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(open.isEmpty
            ? "Glad you're here. Every open task has someone right now."
            : "Glad you're here. ${plural(open.length, 'task is', 'tasks are')} still looking for someone."),
        const SizedBox(height: 16),
        // A big, obvious way into AI search: it looks like a search box, so people know to tap it.
        Card(
          color: theme.colorScheme.primaryContainer,
          child: InkWell(
            onTap: () => openAsk(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                Icon(Icons.auto_awesome, color: theme.colorScheme.onPrimaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Ask Many Hands', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    Text('"What\'s overdue?" · "Who has time to help?"', style: TextStyle(color: theme.colorScheme.onPrimaryContainer)),
                  ]),
                ),
                Icon(Icons.mic_none, color: theme.colorScheme.onPrimaryContainer),
              ]),
            ),
          ),
        ),

        if (mine.isNotEmpty) ...[
          SectionHeader(
            'Your tasks',
            subtitle: '${mine.length} on your plate${overdue > 0 ? ', $overdue overdue' : ''}. Soonest due first.',
          ),
          for (final t in _allMine ? mine : mine.take(_preview)) TaskCard(task: t, showHolder: false),
          if (mine.length > _preview)
            TextButton(
              onPressed: () => setState(() => _allMine = !_allMine),
              child: Text(_allMine ? 'Show fewer' : 'Show all ${mine.length} of your tasks'),
            ),
        ],

        SectionHeader(
          'Tasks that need someone',
          subtitle: "Take one and it's assigned to you.",
          leading: const HealthTag('Unclaimed'),
        ),
        if (open.isEmpty)
          const EmptyNote('Nothing is waiting for someone right now.')
        else ...[
          for (final t in _allOpen ? open : open.take(_preview))
            OpenTaskCard(task: t, issueTitle: data.issueById[t.issueId]?.title),
          if (open.length > _preview)
            TextButton(
              onPressed: () => setState(() => _allOpen = !_allOpen),
              child: Text(_allOpen ? 'Show fewer' : 'Show all ${open.length} open tasks'),
            ),
        ],

        SectionHeader(
          "What we're working on",
          subtitle: plural(active.length, 'active issue'),
          trailing: TextButton(onPressed: widget.onSeeAllIssues, child: const Text('All issues')),
        ),
        if (active.isEmpty)
          const EmptyNote('No active issues. Start one from the Issues tab.')
        else
          for (final i in active.take(_preview)) IssueCard(issue: i),
        if (active.length > _preview)
          TextButton(onPressed: widget.onSeeAllIssues, child: Text('See all ${active.length} active issues')),
      ]),
    );
  }
}
