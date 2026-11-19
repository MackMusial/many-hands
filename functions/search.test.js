// npm test (in functions/) — checks the part of AI search that must be exact:
// running a search plan. Gemini isn't called here; plans are written by hand.
import assert from 'node:assert/strict';
import test from 'node:test';
import { buildIndex, dateRanges, runPlan } from './search.js';

const today = '2026-11-18'; // a Wednesday
const members = [
  { id: 'ana', name: 'Ana Lopez' },
  { id: 'ben', name: 'Ben Kim' },
];
const issues = [
  { id: 'food', title: 'Neighborhood food drive', status: 'open', description: '' },
  { id: 'coat', title: 'Winter coat drive', status: 'in_progress', description: '' },
];
const tasks = [
  { id: 't1', issueId: 'food', title: 'Collect cans', status: 'todo', assigneeId: 'ana', dueDate: '2026-11-17' }, // overdue
  { id: 't2', issueId: 'food', title: 'Print flyers', status: 'doing', assigneeId: null, dueDate: '2026-11-20' }, // this week
  { id: 't3', issueId: 'food', title: 'Thank donors', status: 'done', assigneeId: 'ben', dueDate: '2026-11-10' },
  { id: 't4', issueId: 'coat', title: 'Sort coats', status: 'todo', assigneeId: 'ben', dueDate: '2026-11-26' }, // next week
  { id: 't5', issueId: 'gone', title: 'Orphan task', status: 'todo', assigneeId: 'ana', dueDate: null },
];
const index = buildIndex({ members, issues, tasks, meId: 'ana', today });
const base = { target: 'tasks', issues: [], keywords: [], assignees: [], unclaimed: 'any', statuses: [], issueStatuses: [], due: 'any', sort: 'due', topic: '' };
const plan = (overrides) => ({ ...base, ...overrides });

test('week ranges run Sunday to Saturday', () => {
  assert.deepEqual(dateRanges(today), {
    today,
    weekStart: '2026-11-15',
    weekEnd: '2026-11-21',
    nextWeekStart: '2026-11-22',
    nextWeekEnd: '2026-11-28',
    soonEnd: '2026-11-25',
  });
});

test('unfinished tasks for one issue, with overdue and unclaimed counts', () => {
  const r = runPlan(plan({ issues: ['I1'], statuses: ['todo', 'doing'], topic: 'food drive' }), index);
  assert.deepEqual(r.taskIds, ['t1', 't2']); // soonest due first; the done task is excluded
  assert.equal(r.answer, 'There are 2 unfinished tasks for "food drive". 1 is overdue and 1 still needs someone.');
});

test('"my" tasks use the person asking, and tasks of deleted issues never appear', () => {
  const r = runPlan(plan({ assignees: ['M1'] }), index);
  assert.deepEqual(r.taskIds, ['t1']);
  assert.match(r.answer, /^You have 1 task\./);
});

test('this week vs next week', () => {
  // t1 (Tue the 17th, already overdue) is still "this week": weeks run Sunday to Saturday.
  assert.deepEqual(runPlan(plan({ due: 'this_week' }), index).taskIds, ['t1', 't2']);
  assert.deepEqual(runPlan(plan({ due: 'next_week' }), index).taskIds, ['t4']);
});

test('overdue never includes done tasks or tasks due today', () => {
  const r = runPlan(plan({ due: 'overdue', statuses: ['todo', 'doing'] }), index);
  assert.deepEqual(r.taskIds, ['t1']);
  assert.equal(r.answer, 'There is 1 overdue task.');
});

test('members ranked by unfinished workload', () => {
  const r = runPlan(plan({ target: 'members', sort: 'most_tasks' }), index);
  assert.deepEqual(r.memberIds, ['ana', 'ben']);
  assert.match(r.answer, /^Ana Lopez holds the most unfinished tasks \(1\)/);
});

test('unknown aliases from the model are ignored, and a missed topic says so', () => {
  const r = runPlan(plan({ issues: ['I99'], topic: 'bake sale' }), index);
  assert.deepEqual(r.taskIds, []);
  assert.match(r.answer, /couldn't find any issues about bake sale/);
});

test('off-topic questions get a polite redirect', () => {
  assert.match(runPlan(plan({ target: 'none' }), index).answer, /issues, tasks and members/);
});

test('a person filter needs the question to mention them', () => {
  const mine = plan({ assignees: ['M1'] }); // the model claims "my" tasks
  // The question never says "my", so the person filter is dropped: all 4 live tasks remain.
  assert.equal(runPlan(mine, index, 'unfinished tasks for the food drive').taskIds.length, 4);
  assert.deepEqual(runPlan(mine, index, 'my unfinished tasks').taskIds, ['t1']);
  const bens = plan({ assignees: ['M2'] });
  assert.deepEqual(runPlan(bens, index, "what are Ben's tasks?").taskIds, ['t3', 't4']); // soonest due first
  assert.equal(runPlan(bens, index, 'tasks for the coat drive').taskIds.length, 4); // Ben not named: filter dropped
});
