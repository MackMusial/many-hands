// npm run try-search -- "unfinished tasks for the food drive"
// Runs the Cloud Function's exact search logic (functions/search.js) on your
// real Firestore data, locally, using the key in .env. Use it to check answer
// quality before deploying, without Blaze, the emulator or a deploy.
// Add --plan to also print the search plan Gemini produced.
import { readFile } from 'node:fs/promises';
import { collection, getDocs } from 'firebase/firestore';
import { generateJson } from '../../functions/gemini.js';
import { buildIndex, buildPlanPrompt, isoDay, planSchema, runPlan } from '../../functions/search.js';
import { closeAll, session } from './lib/firebase.js';
import { seedEmails } from './lib/people.js';

const showPlan = process.argv.includes('--plan');
const args = process.argv.slice(2).filter((a) => a !== '--plan');
const questions = args.length
  ? args
  : [
      'unfinished tasks for the food drive',
      "what's overdue?",
      'who has the most unfinished tasks?',
      'tasks nobody has taken for the coat drive',
      'my tasks due this week',
      'which active issues are about volunteers?',
      'who has time to help?',
      "what's the weather tomorrow?",
    ];

try {
  const { members: names } = JSON.parse(await readFile(new URL('./out/generated.json', import.meta.url), 'utf8'));
  const me = await session(seedEmails(names)[0], process.env.SEED_PASSWORD, { create: false });
  const read = async (name) => (await getDocs(collection(me.db, name))).docs.map((d) => ({ id: d.id, ...d.data() }));
  const [members, issues, tasks] = await Promise.all(['members', 'issues', 'tasks'].map(read));
  members.sort((a, b) => a.name.localeCompare(b.name));
  const byId = new Map([...members, ...issues, ...tasks].map((x) => [x.id, x]));

  const now = new Date();
  const index = buildIndex({ members, issues, tasks, meId: me.uid, today: isoDay(now) });
  const weekday = now.toLocaleDateString('en-US', { weekday: 'long' });
  console.log(`Asking as ${byId.get(me.uid)?.name}. Plan prompt ≈ ${Math.round(buildPlanPrompt({ question: '', index, weekday }).length / 4)} tokens.\n`);

  for (const question of questions) {
    const started = Date.now();
    const plan = await generateJson({
      key: process.env.GEMINI_API_KEY,
      model: process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite',
      prompt: buildPlanPrompt({ question, index, weekday }),
      schema: planSchema,
    });
    const r = runPlan(plan, index, question);
    console.log(`Q: ${question}   (${((Date.now() - started) / 1000).toFixed(1)}s)`);
    if (showPlan) console.log(`   plan: ${JSON.stringify(plan)}`);
    console.log(`A: ${r.answer}`);
    for (const id of r.taskIds.slice(0, 5)) {
      const t = byId.get(id);
      console.log(`   task   ${t.title} [${t.status}, ${t.assigneeId ? byId.get(t.assigneeId)?.name : 'unclaimed'}${t.dueDate ? `, due ${t.dueDate}` : ''}] — ${byId.get(t.issueId)?.title}`);
    }
    if (r.taskIds.length > 5) console.log(`   … ${r.taskIds.length - 5} more tasks`);
    for (const id of r.issueIds.slice(0, 5)) console.log(`   issue  ${byId.get(id).title} [${byId.get(id).status}]`);
    for (const id of r.memberIds.slice(0, 3)) console.log(`   person ${byId.get(id).name}`);
    console.log();
  }
} catch (err) {
  console.error(`✗ ${err.message}`);
  process.exitCode = 1;
} finally {
  await closeAll();
}
