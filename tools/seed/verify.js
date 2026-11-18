// npm run verify — checks the assignment's minimums against what's really in Firestore:
//   20+ members, 60+ issues, 200+ tasks, and every member holding 10+ tasks across 5+ issues.
// It reads as a seeded member (any signed-in member may read everything, per the rules)
// and exits with code 1 if any check fails.
import { collection, getCountFromServer, getDocs } from 'firebase/firestore';
import { readFile } from 'node:fs/promises';
import { closeAll, session } from './lib/firebase.js';
import { seedEmails } from './lib/people.js';

const MIN = { members: 20, issues: 60, tasks: 200, tasksEach: 10, issuesEach: 5 };

async function signInAsReader() {
  // VERIFY_EMAIL lets you check with any account; otherwise use the first seeded member.
  let email = process.env.VERIFY_EMAIL;
  if (!email) {
    const { members } = JSON.parse(await readFile(new URL('./out/generated.json', import.meta.url), 'utf8'));
    email = seedEmails(members)[0];
  }
  return session(email, process.env.VERIFY_PASSWORD || process.env.SEED_PASSWORD, { create: false });
}

async function main() {
  const { db, email } = await signInAsReader();
  console.log(`Reading Firestore as ${email}\n`);

  // getCountFromServer is an aggregation query: the server counts, without downloading every document.
  const counts = {};
  for (const name of ['members', 'issues', 'tasks', 'comments', 'issueComments']) {
    counts[name] = (await getCountFromServer(collection(db, name))).data().count;
  }

  // The per-member check needs the documents themselves.
  const [members, issues, tasks] = await Promise.all(
    ['members', 'issues', 'tasks'].map(async (n) => (await getDocs(collection(db, n))).docs.map((d) => ({ id: d.id, ...d.data() }))),
  );
  const issueIds = new Set(issues.map((i) => i.id));
  const live = tasks.filter((t) => issueIds.has(t.issueId)); // tasks of deleted issues don't count

  const rows = members
    .map((m) => {
      const mine = live.filter((t) => t.assigneeId === m.id);
      const distinct = new Set(mine.map((t) => t.issueId)).size;
      return { name: m.name, tasks: mine.length, issues: distinct, ok: mine.length >= MIN.tasksEach && distinct >= MIN.issuesEach };
    })
    .sort((a, b) => a.name.localeCompare(b.name));

  const line = (label, value, min) => `${value >= min ? '✓' : '✗'} ${label.padEnd(22)} ${String(value).padStart(5)}   (minimum ${min})`;
  console.log('TOTALS');
  console.log(line('Members', counts.members, MIN.members));
  console.log(line('Issues', counts.issues, MIN.issues));
  console.log(line('Tasks', counts.tasks, MIN.tasks));
  console.log(`  Task comments            ${String(counts.comments).padStart(5)}`);
  console.log(`  Issue comments           ${String(counts.issueComments).padStart(5)}`);
  console.log(`  Unclaimed tasks          ${String(live.filter((t) => !t.assigneeId).length).padStart(5)}`);
  for (const s of ['todo', 'doing', 'done']) console.log(`  Tasks ${s.padEnd(18)} ${String(live.filter((t) => t.status === s).length).padStart(5)}`);

  console.log(`\nPER MEMBER (needs ${MIN.tasksEach}+ tasks across ${MIN.issuesEach}+ issues)`);
  console.log('   Member                         Tasks  Issues');
  for (const r of rows) console.log(`${r.ok ? '✓' : '✗'}  ${r.name.padEnd(30)} ${String(r.tasks).padStart(5)}  ${String(r.issues).padStart(6)}`);

  const failures = [
    counts.members < MIN.members,
    counts.issues < MIN.issues,
    counts.tasks < MIN.tasks,
    ...rows.map((r) => !r.ok),
  ].filter(Boolean).length;
  const tasksPer = rows.map((r) => r.tasks);
  console.log(`\nTasks per member: min ${Math.min(...tasksPer)}, max ${Math.max(...tasksPer)}`);
  console.log(failures ? `\n✗ ${failures} check(s) failed.` : '\n✓ All minimums met.');
  process.exitCode = failures ? 1 : 0;
}

try {
  await main();
} catch (err) {
  console.error(`✗ ${err.message}`);
  process.exitCode = 1;
} finally {
  await closeAll();
}
