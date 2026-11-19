// Small building blocks used on many screens (port of src/components/ui.jsx).
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../ui/theme.dart';
import '../util/dates.dart';
import '../util/errors.dart';

const taskStatusLabels = {'todo': 'To do', 'doing': 'Doing', 'done': 'Done'};
const issueStatusLabels = {'open': 'Open', 'in_progress': 'In progress', 'resolved': 'Resolved'};

String firstName(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  return words.isEmpty ? name : words.first;
}

/// Member Workload Indicator: "(1 active task)" or "(3 active tasks)".
String workloadLabel(int count) => '($count active ${count == 1 ? 'task' : 'tasks'})';

String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

/// "Today, 3:05 PM", "Yesterday, 9:12 AM" or "Nov 3, 4:40 PM".
String formatWhen(DateTime? date) {
  if (date == null) return 'Just now';
  final time = DateFormat.jm().format(date);
  final now = DateTime.now();
  final days = daysBetween(DateTime(date.year, date.month, date.day), DateTime(now.year, now.month, now.day));
  if (days == 0) return 'Today, $time';
  if (days == 1) return 'Yesterday, $time';
  return '${DateFormat.MMMd().format(date)}, $time';
}

// ---------------------------------------------------------------------------
// Tags (the web app's "badges")
// ---------------------------------------------------------------------------

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.tone = Tone.todo, this.icon});
  final String label;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: c.fg), const SizedBox(width: 4)],
        Text(label, style: TextStyle(color: c.fg, fontWeight: FontWeight.w600, fontSize: 12.5)),
      ]),
    );
  }
}

const _statusTone = {
  'todo': Tone.todo,
  'doing': Tone.open,
  'done': Tone.covered,
  'open': Tone.open,
  'in_progress': Tone.thin,
  'resolved': Tone.covered,
};

/// Works for task statuses and issue statuses.
class StatusTag extends StatelessWidget {
  const StatusTag(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) =>
      Tag(taskStatusLabels[status] ?? issueStatusLabels[status] ?? status, tone: _statusTone[status] ?? Tone.todo);
}

class HealthTag extends StatelessWidget {
  const HealthTag(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (label) {
      'Covered' => (Tone.covered, Icons.check_circle_outline),
      'Thin' => (Tone.thin, Icons.contrast),
      'At risk' => (Tone.risk, Icons.warning_amber_rounded),
      'Orphaned' => (Tone.orphan, Icons.remove_circle_outline),
      _ => (Tone.open, Icons.radio_button_unchecked), // Unclaimed
    };
    return Tag(label, tone: tone, icon: icon);
  }
}

/// "Due Tomorrow" or "Overdue · Mon, Nov 3". Shows nothing when there is no date.
class DueTag extends StatelessWidget {
  const DueTag({super.key, required this.dueDate, required this.status});
  final String? dueDate;
  final String status;

  @override
  Widget build(BuildContext context) {
    final due = dueDate;
    if (due == null) return const SizedBox.shrink();
    final when = formatDue(due);
    return isOverdue(due, status)
        ? Tag('Overdue · $when', tone: Tone.risk, icon: Icons.schedule)
        : Tag('Due $when', icon: Icons.event);
  }
}

// ---------------------------------------------------------------------------
// People
// ---------------------------------------------------------------------------

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.id, required this.name, this.size = 40});
  final String id;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final c = avatarColors(context, id);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: c.bg,
      child: Text(initials.isEmpty ? '?' : initials,
          style: TextStyle(color: c.fg, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
  }
}

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});
  final double size;

  // Same image as the home-screen icon, so the app looks like one thing everywhere.
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size / 3.2),
        child: Image.asset('assets/icon/icon.png', width: size, height: size, semanticLabel: 'Many Hands logo'),
      );
}

// ---------------------------------------------------------------------------
// Text helpers
// ---------------------------------------------------------------------------

class LockNote extends StatelessWidget {
  const LockNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.lock_outline, size: 16, color: color)),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: TextStyle(color: color))),
    ]);
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.subtitle, this.trailing, this.leading});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (leading != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: leading),
            Text(title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            if (subtitle != null)
              Text(subtitle!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
        ),
        ?trailing,
      ]),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: [
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        ?action,
      ]),
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

/// Shown when the thing a screen was opened for has been deleted meanwhile.
class GoneScreen extends StatelessWidget {
  const GoneScreen({super.key, required this.title, required this.message});
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(message),
          ]),
        ),
      );
}

// ---------------------------------------------------------------------------
// Feedback: errors, confirmations, prompts
// ---------------------------------------------------------------------------

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

void showError(BuildContext context, Object error) {
  debugPrint('action failed: $error');
  showMessage(context, friendlyError(error));
}

/// A yes/no dialog. Resolves to true only if the person confirms.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Delete',
  String cancelLabel = 'Keep it',
  bool destructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(cancelLabel)),
          FilledButton(
            style: destructive ? FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError) : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// A button that runs an async action, disables itself while it runs, and
/// shows a friendly error if the action fails. Every write button uses this.
enum ButtonKind { filled, tonal, outlined, text }

class AsyncButton extends StatefulWidget {
  const AsyncButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busyLabel,
    this.kind = ButtonKind.filled,
    this.icon,
    this.destructive = false,
    this.expand = false,
  });

  final String label;
  final String? busyLabel;
  final Future<void> Function()? onPressed;
  final ButtonKind kind;
  final IconData? icon;
  final bool destructive;
  final bool expand;

  @override
  State<AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<AsyncButton> {
  bool _busy = false;

  Future<void> _press() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _busy || widget.onPressed == null ? null : _press;
    final label = Text(_busy ? (widget.busyLabel ?? 'One moment…') : widget.label);
    final icon = widget.icon == null ? null : Icon(widget.icon);
    final error = Theme.of(context).colorScheme.error;
    final Widget button = switch (widget.kind) {
      ButtonKind.filled => icon == null
          ? FilledButton(onPressed: onPressed, child: label)
          : FilledButton.icon(onPressed: onPressed, icon: icon, label: label),
      ButtonKind.tonal => icon == null
          ? FilledButton.tonal(onPressed: onPressed, child: label)
          : FilledButton.tonalIcon(onPressed: onPressed, icon: icon, label: label),
      ButtonKind.outlined => icon == null
          ? OutlinedButton(
              onPressed: onPressed,
              style: widget.destructive ? OutlinedButton.styleFrom(foregroundColor: error) : null,
              child: label)
          : OutlinedButton.icon(
              onPressed: onPressed,
              style: widget.destructive ? OutlinedButton.styleFrom(foregroundColor: error) : null,
              icon: icon,
              label: label),
      ButtonKind.text => icon == null
          ? TextButton(
              onPressed: onPressed,
              style: widget.destructive ? TextButton.styleFrom(foregroundColor: error) : null,
              child: label)
          : TextButton.icon(
              onPressed: onPressed,
              style: widget.destructive ? TextButton.styleFrom(foregroundColor: error) : null,
              icon: icon,
              label: label),
    };
    return widget.expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
