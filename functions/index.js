// Firebase Cloud Functions for Many Hands.
//
// aiSearch: answers natural-language questions about issues, tasks and members.
//   App --(callable, with the member's Firebase ID token)--> aiSearch --(secret key)--> Gemini
// The Gemini key lives in Google Secret Manager and is only given to this
// function at runtime, so it never ships inside the app.
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { logger, setGlobalOptions } from 'firebase-functions/v2';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { defineSecret } from 'firebase-functions/params';
import { generateJson } from './gemini.js';
import { buildIndex, buildPlanPrompt, isoDay, planSchema, runPlan } from './search.js';

initializeApp(); // On Google's servers this needs no key file: the function runs as the project's service account.
const db = getFirestore();

// Set once with: firebase functions:secrets:set GEMINI_API_KEY
const GEMINI_API_KEY = defineSecret('GEMINI_API_KEY');
const MODEL = 'gemini-3.5-flash-lite';
const SEARCHES_PER_HOUR = 30;
const TIME_ZONE = 'America/Detroit'; // so "today" and "overdue" match what members see in Michigan

// maxInstances caps how far it can scale, which also caps the bill if someone abuses it.
setGlobalOptions({ region: 'us-central1', maxInstances: 5 });

// Warm instances reuse this for 30 s, so a burst of searches doesn't re-read
// ~400 documents every time. Firestore bills per document read.
let cache = { at: 0, data: null };
async function loadData() {
  if (cache.data && Date.now() - cache.at < 30_000) return cache.data;
  const [members, issues, tasks] = await Promise.all(
    ['members', 'issues', 'tasks'].map(async (name) => (await db.collection(name).get()).docs.map((d) => ({ id: d.id, ...d.data() }))),
  );
  // Only what search needs: no emails or phone numbers are ever sent to Gemini.
  const data = {
    members: members.map(({ id, name }) => ({ id, name })).sort((a, b) => a.name.localeCompare(b.name)),
    issues: issues.map(({ id, title, description, status, dueDate, ownerId }) => ({ id, title, description, status, dueDate, ownerId })),
    // Task text stays on the server: only issue titles and member names go to Gemini.
    tasks: tasks.map(({ id, issueId, title, description, status, assigneeId, dueDate }) => ({ id, issueId, title, description, status, assigneeId, dueDate })),
  };
  cache = { at: Date.now(), data };
  return data;
}

// Per-member limit, stored in aiSearchUsage/{uid}. firestore.rules blocks the
// app from touching that collection; the Admin SDK here bypasses the rules.
async function useOneSearch(uid) {
  const ref = db.doc(`aiSearchUsage/${uid}`);
  const hour = new Date().toISOString().slice(0, 13); // e.g. "2026-11-18T21"
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const count = snap.exists && snap.get('hour') === hour ? snap.get('count') : 0;
    if (count >= SEARCHES_PER_HOUR) {
      throw new HttpsError('resource-exhausted', `You've used AI search ${SEARCHES_PER_HOUR} times this hour. Try again a bit later.`);
    }
    tx.set(ref, { hour, count: count + 1 });
  });
}

export const aiSearch = onCall({ secrets: [GEMINI_API_KEY], timeoutSeconds: 60, memory: '512MiB' }, async (request) => {
  // 1. Who's asking? onCall has already verified the Firebase ID token for us.
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Log in to use AI search.');

  // 2. Check the input, just like firestore.rules checks writes.
  const question = typeof request.data?.query === 'string' ? request.data.query.trim() : '';
  if (question.length < 3 || question.length > 300) {
    throw new HttpsError('invalid-argument', 'Ask a question between 3 and 300 characters long.');
  }

  // 3. Same membership rules as the app: removed people and people without a profile can't search.
  const [ban, me] = await Promise.all([db.doc(`bans/${uid}`).get(), db.doc(`members/${uid}`).get()]);
  if (ban.exists || !me.exists) throw new HttpsError('permission-denied', 'Only community members can use AI search.');

  await useOneSearch(uid);

  // 4. Gemini turns the question into a search plan (it sees issue titles and member names only).
  const now = new Date(new Date().toLocaleString('en-US', { timeZone: TIME_ZONE }));
  const index = buildIndex({ ...(await loadData()), meId: uid, today: isoDay(now) });
  let plan;
  try {
    plan = await generateJson({
      // trim(): pasting the secret on Windows can store a trailing "\r\n", and a
      // line break inside an HTTP header makes every request fail.
      key: GEMINI_API_KEY.value().trim(),
      model: MODEL,
      prompt: buildPlanPrompt({ question, index, weekday: now.toLocaleDateString('en-US', { weekday: 'long' }) }),
      schema: planSchema,
    });
  } catch (err) {
    // The reason goes in the message text so `firebase functions:log` shows it.
    // (Google's error text never contains the key: it's sent in a header, not echoed back.)
    logger.error(`Gemini call failed: ${err.name}: ${err.message}`);
    throw new HttpsError('unavailable', 'AI search is busy right now. Try again in a moment.');
  }

  // 5. Plain code runs the plan on the real data and writes the answer from the actual results.
  //    The app turns the returned IDs into live, tappable cards.
  const result = runPlan(plan, index, question);
  logger.info('aiSearch', { uid, question, plan, tasks: result.taskIds.length, issues: result.issueIds.length });
  return result;
});
