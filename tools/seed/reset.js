// npm run reset -- --yes
// Deletes everything the seed script created: seeded members' comments, the
// tasks on their issues, their issues, their profiles and their logins.
// Your own hand-made accounts and their issues are left alone.
// It deletes data permanently, so it refuses to run without --yes.
import { readFile } from 'node:fs/promises';
import { collection, deleteDoc, doc, getDocs, query, where } from 'firebase/firestore';
import { deleteUser } from 'firebase/auth';
import { closeAll, commitInBatches, session } from './lib/firebase.js';
import { seedEmails } from './lib/people.js';

if (!process.argv.includes('--yes')) {
  console.error('This permanently deletes all seeded data and logins. Run: npm run reset -- --yes');
  process.exit(1);
}

const { members } = JSON.parse(await readFile(new URL('./out/generated.json', import.meta.url), 'utf8'));
const emails = seedEmails(members);

const sessions = [];
for (const email of emails) {
  try {
    sessions.push(await session(email, process.env.SEED_PASSWORD, { create: false }));
  } catch {
    console.log(`  (no login for ${email}, skipping)`);
  }
}

const ids = async (db, name, field, value) => (await getDocs(query(collection(db, name), where(field, '==', value)))).docs.map((d) => d.id);

try {
  // Comments first, then tasks (the issue owner may delete tasks only while the issue exists), then issues.
  for (const s of sessions) {
    for (const name of ['comments', 'issueComments']) {
      const mine = await ids(s.db, name, 'authorId', s.uid);
      await commitInBatches(s.db, mine.map((id) => (b) => b.delete(doc(s.db, name, id))), 9);
    }
  }
  for (const s of sessions) {
    const issueIds = await ids(s.db, 'issues', 'ownerId', s.uid);
    for (const issueId of issueIds) {
      const taskIds = await ids(s.db, 'tasks', 'issueId', issueId);
      await commitInBatches(s.db, taskIds.map((id) => (b) => b.delete(doc(s.db, 'tasks', id))), 9);
    }
    await commitInBatches(s.db, issueIds.map((id) => (b) => b.delete(doc(s.db, 'issues', id))), 100);
  }
  for (const s of sessions) {
    await deleteDoc(doc(s.db, 'members', s.uid));
    await deleteUser(s.user);
  }
  console.log(`✓ Removed seed data and ${sessions.length} seeded logins.`);
} catch (err) {
  console.error(`✗ ${err.message}`);
  process.exitCode = 1;
} finally {
  await closeAll();
}
