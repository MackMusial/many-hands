// Port of src/lib/health.js: how well-covered an issue is, from its tasks.
import '../models.dart';
import 'dates.dart';

class Health {
  const Health({required this.label, required this.total, required this.assigned});

  /// 'Covered', 'Thin', 'At risk' or 'Orphaned'.
  final String label;
  final int total;
  final int assigned;
  int get unassigned => total - assigned;
}

Health issueHealth(List<Task> tasks) {
  final total = tasks.length;
  final unassigned = tasks.where((t) => t.assigneeId == null).length;
  final String label;
  if (total == 0) {
    label = 'Orphaned';
  } else if (unassigned == 0) {
    label = 'Covered';
  } else if (unassigned > total / 2) {
    label = 'At risk';
  } else {
    label = 'Thin';
  }
  return Health(label: label, total: total, assigned: total - unassigned);
}

String healthSentence(Health h) {
  if (h.label == 'Orphaned') return 'No tasks yet. Add the first one.';
  if (h.label == 'Covered') return 'Every task has someone.';
  final left = '${h.unassigned} still ${h.unassigned == 1 ? 'needs' : 'need'} a person.';
  if (h.label == 'At risk') return 'Most tasks need someone. $left';
  return '${h.unassigned * 2 == h.total ? 'Half the' : 'Most'} tasks have someone. $left';
}

class TaskGroups {
  TaskGroups(this.unclaimed, this.todo, this.doing, this.done);
  final List<Task> unclaimed;
  final List<Task> todo;
  final List<Task> doing;
  final List<Task> done;
}

/// Unclaimed wins over status: a task nobody holds still needs someone.
TaskGroups groupTasks(List<Task> tasks) {
  List<Task> pick(bool Function(Task) test) => sortedByDue(tasks.where(test), (t) => t.dueDate);
  return TaskGroups(
    pick((t) => t.assigneeId == null),
    pick((t) => t.assigneeId != null && t.status == 'todo'),
    pick((t) => t.assigneeId != null && t.status == 'doing'),
    pick((t) => t.assigneeId != null && t.status == 'done'),
  );
}
