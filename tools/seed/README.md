# Seed tools: AI-generated test data

Fills the Firestore database with realistic test data written by Gemini, then checks the assignment minimums.

| Command | What it does |
| --- | --- |
| `npm run check` | Confirms the Gemini key works and lists the models it can use |
| `npm run seed` | Generates the data and writes it to Firestore |
| `npm run verify` | Counts members, issues and tasks, and checks every member has 10+ tasks across 5+ issues |
| `npm run reset -- --yes` | Deletes the seeded data and logins (asks for `--yes` because it can't be undone) |

## Setup

```bash
cd tools/seed
npm install
cp .env.example .env   # then fill in GEMINI_API_KEY and SEED_PASSWORD
npm run check
```

`.env` is ignored by git. The Gemini key never goes into the mobile app.

## How it works

1. **The AI writes the words.** Gemini writes member names, then issues in batches of 8 (one topic per batch: pantry days, food drives, volunteers, and so on). Each issue comes with 5–6 tasks and some comments. The API is asked for JSON matching a schema, so the reply parses reliably. The result is cached in `out/generated.json`.
2. **Code decides the structure.** [`lib/plan.js`](lib/plan.js) picks owners, assignees, statuses and due dates. Tasks go to whoever holds the fewest so far, with a penalty for already being on that issue. That spreads each member across many issues, and the minimums are checked *before* anything is written.
3. **Everything goes through the security rules.** Each seeded member is a real login (`first.last@manyhands-demo.test` with `SEED_PASSWORD`). The script signs in as each one and writes only what that person could write in the app: their own profile, their own issues and comments, and tasks they create. No admin key is needed, and the run also tests `firestore.rules` under load.
4. **Batches stay small.** The rules allow at most 20 `exists()`/`get()` lookups per batched write, so tasks are written 6 per batch.

Every account in the `members` collection gets tasks, including accounts you created by hand, so `verify` passes for them too. People who sign up after seeding start with no tasks.
