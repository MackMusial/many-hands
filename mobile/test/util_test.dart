// Ported from the web app's tests/ folder, so both apps agree on the same rules.
// Run with: flutter test
import 'package:flutter_test/flutter_test.dart';
import 'package:many_hands/models.dart';
import 'package:many_hands/screens/unsaved_changes.dart';
import 'package:many_hands/util/dates.dart';
import 'package:many_hands/util/filter.dart';
import 'package:many_hands/util/health.dart';
import 'package:many_hands/util/phone.dart';

Task task({String? assigneeId, String status = 'todo', String? dueDate, String id = 't'}) => Task(
      id: id,
      issueId: 'i',
      title: 'T',
      description: '',
      status: status,
      assigneeId: assigneeId,
      dueDate: dueDate,
      createdBy: 'x',
      created: DateTime(2026),
    );

Issue issue(String title, {String status = 'open', String description = ''}) =>
    Issue(id: title, title: title, description: description, status: status, ownerId: 'o', created: DateTime(2026));

Member member(String name, String email, String phone) => Member(id: name, name: name, email: email, phone: phone);

void main() {
  final now = DateTime(2026, 11, 11, 23, 30); // Nov 11 2026, late evening local time

  group('dates', () {
    test('todayIso uses the local calendar day', () {
      expect(todayIso(now), '2026-11-11');
      expect(todayIso(DateTime(2026, 1, 5)), '2026-01-05');
    });

    test('formatDue names nearby days', () {
      expect(formatDue('2026-11-11', now), 'Today');
      expect(formatDue('2026-11-12', now), 'Tomorrow');
      expect(formatDue('2026-11-10', now), 'Yesterday');
    });

    test('formatDue shows the local date and adds the year only when it differs', () {
      expect(formatDue('2026-11-15', now), contains('15'));
      expect(formatDue('2026-11-15', now), isNot(contains('2026')));
      expect(formatDue('2027-01-03', now), contains('2027'));
    });

    test('isOverdue: past date and unfinished', () {
      expect(isOverdue('2026-11-10', 'todo', now), isTrue);
      expect(isOverdue('2026-11-10', 'doing', now), isTrue);
      expect(isOverdue('2026-11-10', 'open', now), isTrue);
    });

    test('isOverdue: false when finished, due today or later, or undated', () {
      expect(isOverdue('2026-11-10', 'done', now), isFalse);
      expect(isOverdue('2026-11-10', 'resolved', now), isFalse);
      expect(isOverdue('2026-11-11', 'todo', now), isFalse);
      expect(isOverdue(null, 'todo', now), isFalse);
    });

    test('sortedByDue puts dated items first, soonest first, and keeps undated order (stable)', () {
      final tasks = [
        task(id: 'a'),
        task(id: 'b', dueDate: '2026-12-01'),
        task(id: 'c'),
        task(id: 'd', dueDate: '2026-11-20'),
        task(id: 'e'),
      ];
      expect(sortedByDue(tasks, (t) => t.dueDate).map((t) => t.id), ['d', 'b', 'a', 'c', 'e']);
    });

    test('shiftMonth rolls over years', () {
      expect(shiftMonth(DateTime(2026, 12), 1), DateTime(2027, 1));
      expect(shiftMonth(DateTime(2026, 1), -1), DateTime(2025, 12));
    });

    test('monthDays covers whole Sunday-to-Saturday weeks, across daylight saving', () {
      final nov = monthDays(DateTime(2026, 11)); // Nov 1 2026 is a Sunday
      expect(nov.first, '2026-11-01');
      expect(nov.last, '2026-12-05');
      expect(nov.length % 7, 0);
      expect(monthDays(DateTime(2026, 2)).length, 28); // Feb 2026: Sunday 1st to Saturday 28th
      final march = monthDays(DateTime(2026, 3)); // spans the US daylight-saving change
      expect(march.toSet().length, march.length);
      expect(march, containsAll(['2026-03-08', '2026-03-09']));
    });
  });

  group('phone', () {
    test('formats as you type', () {
      expect(formatPhone('5'), '(5');
      expect(formatPhone('55512'), '(555) 12');
      expect(formatPhone('5551234567'), '(555) 123-4567');
    });

    test('drops a leading country code and extra digits', () {
      expect(formatPhone('1 555 123 4567'), '(555) 123-4567');
      expect(formatPhone('555123456789'), '(555) 123-4567');
    });

    test('valid only in the exact shape the rules accept', () {
      expect(isValidPhone('(555) 123-4567'), isTrue);
      expect(isValidPhone('555-123-4567'), isFalse);
      expect(isValidPhone('(555) 123-456'), isFalse);
    });

    test('tel: link uses +1 and digits', () {
      expect(phoneUri('(555) 123-4567').toString(), 'tel:+15551234567');
    });
  });

  group('health', () {
    List<Task> tasks(int assigned, int unassigned) => [
          for (var i = 0; i < assigned; i++) task(assigneeId: 'a'),
          for (var i = 0; i < unassigned; i++) task(),
        ];

    test('labels', () {
      expect(issueHealth([]).label, 'Orphaned');
      expect(issueHealth(tasks(3, 0)).label, 'Covered');
      expect(issueHealth(tasks(3, 1)).label, 'Thin');
      expect(issueHealth(tasks(2, 2)).label, 'Thin');
      expect(issueHealth(tasks(1, 2)).label, 'At risk');
      expect(issueHealth(tasks(0, 2)).label, 'At risk');
    });

    test('groups unclaimed first, then by status', () {
      final g = groupTasks([
        task(status: 'doing'), // nobody holds it, so it's Unclaimed
        task(assigneeId: 'a'),
        task(assigneeId: 'a', status: 'doing'),
        task(assigneeId: 'a', status: 'done'),
      ]);
      expect([g.unclaimed.length, g.todo.length, g.doing.length, g.done.length], [1, 1, 1, 1]);
    });

    test('sentence', () {
      expect(healthSentence(issueHealth(tasks(2, 2))), 'Half the tasks have someone. 2 still need a person.');
    });
  });

  group('filter', () {
    final issues = [
      issue('Coat drive', description: 'Collect winter coats'),
      issue('Food drive', status: 'resolved'),
      issue('Park cleanup', status: 'in_progress'),
    ];

    test('active hides resolved; resolved shows only resolved', () {
      expect(filterIssues(issues).map((i) => i.title), ['Coat drive', 'Park cleanup']);
      expect(filterIssues(issues, view: 'resolved').map((i) => i.title), ['Food drive']);
    });

    test('every word must match title or description, any case', () {
      expect(filterIssues(issues, view: 'all', search: 'WINTER coat').map((i) => i.title), ['Coat drive']);
      expect(filterIssues(issues, view: 'all', search: 'drive'), hasLength(2));
    });

    test('members match by name, email, or phone digits', () {
      final members = [
        member('Ada Lovelace', 'ada@example.com', '(555) 123-4567'),
        member('Grace Hopper', 'grace@example.com', '(555) 987-6543'),
      ];
      expect(filterMembers(members, 'grace').single.name, 'Grace Hopper');
      expect(filterMembers(members, '5551234').single.name, 'Ada Lovelace');
      expect(filterMembers(members, '555-1234').single.name, 'Ada Lovelace');
      expect(filterMembers(members, ''), hasLength(2));
    });
  });

  group('unsaved changes', () {
    test('trimmed text and null vs empty are not changes', () {
      expect(hasUnsavedChanges({'title': 'A', 'due': null}, {'title': 'A  ', 'due': ''}), isFalse);
      expect(hasUnsavedChanges({'title': 'A'}, {'title': 'B'}), isTrue);
    });
  });
}
