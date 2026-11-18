// npm run seed — fills your Firestore with realistic, AI-written test data.
//
//   1. Gemini writes member names and issues/tasks/comments (cached in out/generated.json,
//      so a re-run doesn't spend API calls; pass --regenerate for fresh text).
//   2. Each seeded member gets a real login (email + SEED_PASSWORD) and a profile.
//   3. lib/plan.js decides owners, assignees, statuses and dates (guaranteeing the minimums).
//   4. Everything is written AS the member who owns/created/wrote it, through
//      firestore.rules. No admin key is needed, and the rules get stress-tested too.
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { collection, doc, getDoc, getDocs, serverTimestamp } from 'firebase/firestore';
import { generateJson } from './lib/gemini.js';
import { closeAll, commitInBatches, session } from './lib/firebase.js';
import { seedEmails, seedPhone } from './lib/people.js';
import { buildPlan, makeRng } from './lib/plan.js';

const COMMUNITY = 'Eastside Community Food Bank, a volunteer-run food bank in Saginaw, Michigan';
const OUT_DIR = new URL('./out/', import.meta.url);
const CACHE = new URL('./out/generated.json', import.meta.url);

const settings = {
  password: process.env.SEED_PASSWORD ?? '',
  domain: process.env.SEED_EMAIL_DOMAIN?.trim() || 'manyhands-demo.test',
  members: Number(process.env.SEED_MEMBERS || 24),
  issues: Number(process.env.SEED_ISSUES || 64),
  regenerate: process.argv.includes('--regenerate'),
};

// One topic per Gemini call keeps issues varied instead of 64 food drives.
const TOPICS = [
  'weekly pantry distribution days and client services',
  'food sourcing: grocery rescue, farm gleaning, and community food drives',
  'seasonal campaigns: Thanksgiving baskets, winter coat drive, holiday meals, back-to-school',
  'volunteers: recruiting, training, scheduling, and appreciation',
  'facilities, warehouse safety, equipment, and the delivery van',
  'fundraising, small grants, and partnerships with local businesses and churches',
  'outreach: mobile pantry stops, senior home delivery, schools, multilingual signage',
  'operations: inventory tracking, food-safety certification, website and social media',
];
const PER_CALL = 8;

const S = { str: { type: 'STRING' } };
const memberSchema = {
  type: 'OBJECT',
  properties: { members: { type: 'ARRAY', items: { type: 'OBJECT', properties: { name: S.str }, required: ['name'] } } },
  required: ['members'],
};
const issueSchema = {
  type: 'OBJECT',
  properties: {
    issues: {
      type: 'ARRAY',
      items: {
        type: 'OBJECT',
        properties: {
          title: S.str,
          description: S.str,
          tasks: {
            type: 'ARRAY',
            minItems: 5,
            maxItems: 6,
            items: {
              type: 'OBJECT',
              properties: { title: S.str, description: S.str, comment: S.str },
              required: ['title', 'description', 'comment'],
            },
          },
          discussion: { type: 'ARRAY', maxItems: 3, items: S.str },
        },
        required: ['title', 'description', 'tasks', 'discussion'],
      },
    },
  },
  required: ['issues'],
};

// Trim and cap text to what firestore.rules accepts.
const clean = (value, max) => String(value ?? '').replace(/\s+/g, ' ').trim().slice(0, max);

async function generateMembers() {
  const { members } = await generateJson(
    `Invent ${settings.members + 6} volunteers for ${COMMUNITY}. Give each a realistic first and last name, ` +
      'reflecting a diverse Midwestern city (varied ages, backgrounds and cultures). Do not use famous or real public people.',
    memberSchema,
  );
  const seen = new Set();
  return members
    .map((m) => clean(m.name, 60))
    .filter((name) => name.split(' ').length >= 2 && !seen.has(name.toLowerCase()) && seen.add(name.toLowerCase()))
    .slice(0, settings.members);
}

async function generateIssues() {
  const issues = [];
  const titles = new Set();
  for (let call = 0; issues.length < settings.issues && call < Math.ceil(settings.issues / PER_CALL) + 3; call++) {
    const topic = TOPICS[call % TOPICS.length];
    const want = Math.min(PER_CALL, settings.issues - issues.length);
    console.log(`  Gemini: ${want} issues about ${topic}…`);
    const { issues: batch } = await generateJson(
      `You are writing realistic test data for "Many Hands", a volunteer coordination app used by ${COMMUNITY}.\n` +
        `Write ${want} distinct issues (projects or problems the group is working on) about: ${topic}.\n` +
        'For each issue:\n' +
        '- title: short and specific, max 70 characters, no trailing period.\n' +
        '- description: 1 to 3 plain sentences with concrete details (quantities, places, days).\n' +
        '- tasks: 5 or 6 concrete volunteer tasks. Each title starts with a verb, max 70 characters. ' +
        'Each description is 1 or 2 sentences. "comment" is a short, casual note a volunteer might leave on that task, ' +
        'or an empty string for about half the tasks.\n' +
        '- discussion: 1 to 3 short, friendly comments members might post about the issue as a whole.\n' +
        'Invent all names of businesses, churches and places; never use real organizations. Use plain text only.\n' +
        `Do not repeat any of these existing titles: ${[...titles].join('; ') || '(none yet)'}.`,
      issueSchema,
    );
    for (const raw of batch ?? []) {
      const title = clean(raw.title, 120).replace(/[.]$/, '');
      if (!title || titles.has(title.toLowerCase())) continue;
      const tasks = (raw.tasks ?? [])
        .map((t) => ({ title: clean(t.title, 120), description: clean(t.description, 600), comment: clean(t.comment, 400) }))
        .filter((t) => t.title);
      if (tasks.length < 3) continue;
      titles.add(title.toLowerCase());
      issues.push({
        title,
        description: clean(raw.description, 1000),
        tasks,
        discussion: (raw.discussion ?? []).map((c) => clean(c, 400)).filter(Boolean),
      });
    }
  }
  return issues.slice(0, settings.issues);
}

async function loadContent() {
  if (!settings.regenerate) {
    try {
      const cached = JSON.parse(await readFile(CACHE, 'utf8'));
      console.log(`Using cached AI text from out/generated.json (${cached.issues.length} issues). Pass --regenerate for new text.`);
      return cached;
    } catch {
      // No cache yet: generate below.
    }
  }
  console.log('Asking Gemini for test data…');
  const members = await generateMembers();
  const issues = await generateIssues();
  const content = { generatedAt: new Date().toISOString(), members, issues };
  await mkdir(OUT_DIR, { recursive: true });
  await writeFile(CACHE, JSON.stringify(content, null, 2));
  return content;
}

/** Runs fn over items with at most `limit` running at once (to stay under rate limits). */
async function pool(items, limit, fn) {
  const results = [];
  let next = 0;
  const workers = Array.from({ length: Math.min(limit, items.length) }, async () => {
    while (next < items.length) {
      const i = next++;
      results[i] = await fn(items[i], i);
    }
  });
  await Promise.all(workers);
  return results;
}

const groupBy = (list, key) => {
  const map = new Map();
  for (const item of list) {
    if (!map.has(item[key])) map.set(item[key], []);
    map.get(item[key]).push(item);
  }
  return map;
};

async function main() {
  if (settings.password.length < 8) throw new Error('Set SEED_PASSWORD (8+ characters) in .env first.');
  const content = await loadContent();
  if (content.issues.length < 60 || content.members.length < 20) {
    throw new Error(`Gemini produced ${content.members.length} members and ${content.issues.length} issues; need 20 and 60. Run again with --regenerate.`);
  }

  // Logins and profiles. Each member writes their own profile, as the rules require.
  console.log(`Signing in ${content.members.length} seeded members (creating logins if needed)…`);
  const emails = seedEmails(content.members, settings.domain);
  const people = content.members.map((name, i) => ({ name, email: emails[i], phone: seedPhone(i) }));
  const sessions = await pool(people, 4, async (p) => {
    const s = await session(p.email, settings.password);
    const ref = doc(s.db, 'members', s.uid);
    if (!(await getDoc(ref)).exists()) {
      await commitInBatches(s.db, [(b) => b.set(ref, { name: p.name, email: s.email, phone: p.phone, createdAt: serverTimestamp() })]);
    }
    return s;
  });
  const byUid = new Map(sessions.map((s) => [s.uid, s]));
  const seedUids = sessions.map((s) => s.uid);
  const reader = sessions[0].db;

  // Refuse to seed twice: run `npm run reset` first to start over.
  const existingIssues = await getDocs(collection(reader, 'issues'));
  if (existingIssues.docs.some((d) => byUid.has(d.data().ownerId))) {
    throw new Error('Seed data is already in Firestore. Run `npm run verify` to check it, or `npm run reset` to start over.');
  }

  // Everyone in the members collection gets tasks, including real accounts you created by hand.
  const allMemberIds = (await getDocs(collection(reader, 'members'))).docs.map((d) => d.id);
  const plan = buildPlan({ content, seedUids, allMemberIds, rng: makeRng(12) });
  console.log(
    `Plan: ${plan.issues.length} issues, ${plan.tasks.length} tasks (${plan.tasks.filter((t) => !t.assigneeId).length} unclaimed), ` +
      `${plan.taskComments.length + plan.issueComments.length} comments, across ${allMemberIds.length} members.`,
  );

  // Write in dependency order: rules check that a task's issue exists, and a comment's task/issue exists.
  // Batch sizes stay small because the rules allow at most 20 document lookups (exists/get) per batch.
  const writeAs = async (label, items, authorKey, size, toOp) => {
    const groups = [...groupBy(items, authorKey)];
    await pool(groups, 6, ([uid, mine]) => commitInBatches(byUid.get(uid).db, mine.map((item) => toOp(byUid.get(uid).db, item)), size));
    console.log(`  ✓ ${items.length} ${label}`);
  };

  console.log('Writing to Firestore as each member…');
  await writeAs('issues', plan.issues, 'ownerId', 100, (db, i) => (b) =>
    b.set(doc(db, 'issues', i.id), {
      title: i.title, description: i.description, status: i.status, dueDate: i.dueDate,
      ownerId: i.ownerId, createdAt: serverTimestamp(),
    }));
  await writeAs('tasks', plan.tasks, 'createdBy', 6, (db, t) => (b) =>
    b.set(doc(db, 'tasks', t.id), {
      issueId: t.issueId, title: t.title, description: t.description, status: t.status,
      assigneeId: t.assigneeId, dueDate: t.dueDate, createdBy: t.createdBy, createdAt: serverTimestamp(),
    }));
  await writeAs('task comments', plan.taskComments, 'authorId', 9, (db, c) => (b) =>
    b.set(doc(db, 'comments', c.id), { taskId: c.taskId, authorId: c.authorId, text: c.text, createdAt: serverTimestamp() }));
  await writeAs('issue comments', plan.issueComments, 'authorId', 9, (db, c) => (b) =>
    b.set(doc(db, 'issueComments', c.id), { issueId: c.issueId, authorId: c.authorId, text: c.text, createdAt: serverTimestamp() }));

  console.log(`\nDone. Seeded members log in with their email (e.g. ${people[0].email}) and SEED_PASSWORD.`);
  console.log('Next: npm run verify');
}

try {
  await main();
} catch (err) {
  console.error(`\n✗ ${err.message}`);
  process.exitCode = 1;
} finally {
  await closeAll();
}
