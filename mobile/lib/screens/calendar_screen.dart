// Port of src/pages/Calendar.jsx: a month grid of due dates, plus an agenda
// for the selected day.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../navigation.dart';
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../ui/theme.dart';
import '../util/dates.dart';
import '../widgets/common.dart';

/// One dated thing on the calendar: an issue or a task.
class _Entry {
  _Entry.issue(Issue this.issue)
      : task = null,
        title = issue.title,
        status = issue.status,
        dueDate = issue.dueDate!;
  _Entry.task(Task this.task, this.issue)
      : title = task.title,
        status = task.status,
        dueDate = task.dueDate!;

  final Issue? issue;
  final Task? task;
  final String title;
  final String status;
  final String dueDate;
  bool get isIssue => task == null;
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late String _selected = todayIso();
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _showMonth(DateTime month) {
    final today = todayIso();
    setState(() {
      _month = month;
      // Moving to another month selects today if it's in view, otherwise the 1st.
      _selected = today.startsWith(toIsoDate(month).substring(0, 7)) ? today : toIsoDate(month);
    });
  }

  Tone _tone(_Entry e) {
    if (isOverdue(e.dueDate, e.status)) return Tone.risk;
    if (e.status == 'done' || e.status == 'resolved') return Tone.todo;
    return e.isIssue ? Tone.open : Tone.covered;
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final theme = Theme.of(context);
    final today = todayIso();

    // Group every dated issue and task by day.
    final byDay = <String, List<_Entry>>{};
    var undated = 0;
    for (final i in data.issues) {
      if (i.dueDate == null) {
        undated++;
      } else {
        (byDay[i.dueDate!] ??= []).add(_Entry.issue(i));
      }
    }
    for (final t in data.tasks) {
      final issue = data.issueById[t.issueId];
      if (issue == null) continue;
      if (t.dueDate == null) {
        undated++;
      } else {
        (byDay[t.dueDate!] ??= []).add(_Entry.task(t, issue));
      }
    }

    final monthKey = toIsoDate(_month).substring(0, 7);
    final days = monthDays(_month);
    final dayEntries = byDay[_selected] ?? const <_Entry>[];
    final selectedLabel = DateFormat('EEEE, MMMM d').format(parseLocal(_selected));

    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 32), children: [
        Row(children: [
          IconButton(tooltip: 'Previous month', icon: const Icon(Icons.chevron_left), onPressed: () => _showMonth(shiftMonth(_month, -1))),
          Expanded(
            child: Text(DateFormat.yMMMM().format(_month),
                textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          ),
          IconButton(tooltip: 'Next month', icon: const Icon(Icons.chevron_right), onPressed: () => _showMonth(shiftMonth(_month, 1))),
        ]),
        Center(
          child: TextButton(
            onPressed: () => _showMonth(DateTime(DateTime.now().year, DateTime.now().month)),
            child: const Text('Today'),
          ),
        ),
        // Weekday headings, Sunday first. Jan 1 2023 was a Sunday.
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(DateFormat.E().format(DateTime(2023, 1, 1 + i)),
                  textAlign: TextAlign.center, style: theme.textTheme.labelMedium),
            ),
        ]),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.85,
          children: [
            for (final day in days)
              _DayCell(
                day: day,
                entries: byDay[day] ?? const [],
                inMonth: day.startsWith(monthKey),
                isToday: day == today,
                isSelected: day == _selected,
                toneOf: _tone,
                onTap: () => setState(() => _selected = day),
              ),
          ],
        ),
        SectionHeader(_selected == today ? 'Today, $selectedLabel' : selectedLabel,
            subtitle: '${plural(dayEntries.length, 'thing')} due'),
        if (dayEntries.isEmpty)
          EmptyNote('Nothing is due ${_selected == today ? 'today' : 'this day'}.')
        else
          for (final e in dayEntries) _AgendaRow(entry: e),
        if (undated > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              '${plural(undated, 'issue or task has', 'issues and tasks have')} no due date, so ${undated == 1 ? "it isn't" : "they aren't"} on the calendar.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
      ]),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.entries,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.toneOf,
    required this.onTap,
  });

  final String day;
  final List<_Entry> entries;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final Tone Function(_Entry) toneOf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final date = parseLocal(day);
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${DateFormat('EEEE, MMMM d').format(date)}${entries.isEmpty ? '' : ', ${entries.length} due'}',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSelected ? scheme.primary : null,
            borderRadius: BorderRadius.circular(12),
            border: isToday && !isSelected ? Border.all(color: scheme.primary, width: 2) : null,
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(
              '${date.day}',
              style: TextStyle(
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                color: isSelected ? scheme.onPrimary : (inMonth ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.35)),
              ),
            ),
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final e in entries.take(3))
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? scheme.onPrimary : toneColors(context, toneOf(e)).fg,
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.entry});
  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final uid = context.read<AuthState>().uid;
    String who(String id) => id == uid ? 'you' : data.nameOf(id);
    final task = entry.task;
    final detail = task == null
        ? 'Owner: ${who(entry.issue!.ownerId)}'
        : 'Part of ${entry.issue!.title} · ${task.assigneeId == null ? 'No one yet' : 'Assigned to ${who(task.assigneeId!)}'}';
    return Card(
      child: InkWell(
        onTap: () => task == null ? openIssue(context, entry.issue!.id) : openTask(context, task.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              Tag(entry.isIssue ? 'Issue' : 'Task', tone: entry.isIssue ? Tone.open : Tone.todo),
              StatusTag(entry.status),
              if (isOverdue(entry.dueDate, entry.status)) const Tag('Overdue', tone: Tone.risk),
            ]),
            const SizedBox(height: 6),
            Text(entry.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            Text(detail, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}
