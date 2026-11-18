// Turns the AI-written text into a complete data plan: owners, assignees,
// statuses, due dates and comment authors.
//
// Division of labor: the AI writes the *words* (realistic titles, descriptions,
// comments); this code decides the *structure*. That way the assignment's
// minimums (10+ tasks per member, across 5+ issues) are guaranteed by an
// algorithm and checked before anything is written, instead of hoping an AI
// counted correctly.

// ---- Small seeded random generator ----
// Same seed => same plan, which makes runs reproducible and bugs repeatable.
export function makeRng(seed = 12) {
  let a = seed >>> 0;
  const next = () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const int = (min, max) => min + Math.floor(next() * (max - min + 1));
  const pick = (list) => list[Math.floor(next() * list.length)];
  const chance = (p) => next() < p;
  const shuffle = (list) => {
    const copy = [...list];
    for (let i = copy.length - 1; i > 0; i--) {
      const j = Math.floor(next() * (i + 1));
      [copy[i], copy[j]] = [copy[j], copy[i]];
    }
    return copy;
  };
  const weighted = (options) => {
    let r = next() * options.reduce((sum, [, w]) => sum + w, 0);
    for (const [value, w] of options) if ((r -= w) < 0) return value;
    return options.at(-1)[0];
  };
  return { next, int, pick, chance, shuffle, weighted };
}

// ---- Dates: 'YYYY-MM-DD' local calendar days, like the app ----
const pad = (n) => String(n).padStart(2, '0');
export const isoDay = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const addDays = (base, n) => new Date(base.getFullYear(), base.getMonth(), base.getDate() + n);
const parseDay = (iso) => {
  const [y, m, d] = iso.split('-').map(Number);
  return new Date(y, m - 1, d);
};

// Firestore-style random document IDs (20 letters/digits), so tasks can point
// at their issue before either is written.
const ID_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
export function autoId() {
  const bytes = crypto.getRandomValues(new Uint8Array(20));
  return [...bytes].map((b) => ID_CHARS[b % ID_CHARS.length]).join('');
}

/**
 * content:     { issues: [{ title, description, tasks: [{ title, description, comment }], discussion: [text] }] }
 * seedUids:    uids of seeded members (they can author things; we know their passwords)
 * allMemberIds: every member in Firestore (seeded + real accounts); all of them get tasks
 */
export function buildPlan({ content, seedUids, allMemberIds, today = new Date(), rng = makeRng() }) {
  const TASKS_EACH = 11; // aim one above the minimum of 10, for slack

  // 1. Issues: owner, status mix, due date.
  const owners = rng.shuffle(seedUids);
  const statusPool = rng.shuffle(
    content.issues.map((_, i) => {
      const share = i / content.issues.length;
      return share < 0.55 ? 'open' : share < 0.85 ? 'in_progress' : 'resolved';
    }),
  );
  const issues = content.issues.map((src, i) => {
    const status = statusPool[i];
    let dueDate = null;
    if (rng.chance(0.85)) {
      const offset = status === 'resolved' ? rng.int(-45, -2) : status === 'in_progress' ? rng.int(-6, 30) : rng.int(3, 70);
      dueDate = isoDay(addDays(today, offset));
    }
    return {
      id: autoId(),
      ownerId: owners[i % owners.length],
      title: src.title,
      description: src.description,
      status,
      dueDate,
      discussion: src.discussion,
    };
  });

  // 2. Tasks, still without assignees.
  const tasks = [];
  content.issues.forEach((src, i) => {
    const issue = issues[i];
    for (const t of src.tasks) {
      tasks.push({
        id: autoId(),
        issueId: issue.id,
        issue,
        title: t.title,
        description: t.description,
        comment: t.comment,
        // Mostly created by the issue owner, sometimes by another member.
        createdBy: rng.chance(0.7) ? issue.ownerId : rng.pick(seedUids),
        assigneeId: null,
      });
    }
  });

  const needed = allMemberIds.length * 10;
  if (tasks.length < needed) {
    throw new Error(`Only ${tasks.length} tasks for ${allMemberIds.length} members; need at least ${needed}. Raise SEED_ISSUES.`);
  }

  // 3. Leave some tasks unclaimed (realistic "needs someone" list), but only
  //    on unresolved issues, and never so many that the minimums are at risk.
  const target = allMemberIds.length * TASKS_EACH;
  const spare = Math.max(0, tasks.length - target);
  const maxUnclaimed = Math.min(spare, Math.floor(tasks.length * 0.15));
  const unclaimedIds = new Set(
    rng.shuffle(tasks.filter((t) => t.issue.status !== 'resolved')).slice(0, maxUnclaimed).map((t) => t.id),
  );

  // 4. Assign the rest. Greedy balancing: each task goes to the member with the
  //    fewest tasks, with a penalty for already being on that issue, which
  //    spreads everyone across many different issues.
  const count = new Map(allMemberIds.map((id) => [id, 0]));
  const issuesOf = new Map(allMemberIds.map((id) => [id, new Set()]));
  for (const task of rng.shuffle(tasks)) {
    if (unclaimedIds.has(task.id)) continue;
    const score = (id) => count.get(id) + (issuesOf.get(id).has(task.issueId) ? 3 : 0) + rng.next() * 0.5;
    const best = allMemberIds.reduce((a, b) => (score(b) < score(a) ? b : a));
    task.assigneeId = best;
    count.set(best, count.get(best) + 1);
    issuesOf.get(best).add(task.issueId);
  }

  // 5. Status and due date for each task, consistent with its issue.
  for (const task of tasks) {
    const issue = task.issue;
    if (!task.assigneeId) task.status = 'todo';
    else if (issue.status === 'resolved') task.status = 'done';
    else if (issue.status === 'in_progress') task.status = rng.weighted([['done', 35], ['doing', 35], ['todo', 30]]);
    else task.status = rng.weighted([['todo', 60], ['doing', 30], ['done', 10]]);

    task.dueDate = null;
    if (rng.chance(0.75)) {
      if (issue.dueDate) {
        // On or before the issue's own due date.
        const issueDue = parseDay(issue.dueDate);
        task.dueDate = isoDay(addDays(issueDue, -rng.int(0, 14)));
      } else {
        task.dueDate = isoDay(addDays(today, rng.int(-10, 45)));
      }
    }
  }

  // 6. Comments. Authors must be seeded members: the script writes as the author.
  const seedSet = new Set(seedUids);
  const taskComments = tasks
    .filter((t) => t.comment)
    .map((t) => ({
      id: autoId(),
      taskId: t.id,
      authorId: seedSet.has(t.assigneeId) ? t.assigneeId : t.issue.ownerId,
      text: t.comment,
    }));
  const issueComments = issues.flatMap((issue) =>
    issue.discussion.map((text) => ({ id: autoId(), issueId: issue.id, authorId: rng.pick(seedUids), text })),
  );

  // 7. Check the minimums before writing anything.
  const problems = allMemberIds.filter((id) => count.get(id) < 10 || issuesOf.get(id).size < 5);
  if (problems.length) throw new Error(`Plan misses the minimums for ${problems.length} member(s). Raise SEED_ISSUES.`);

  return { issues, tasks, taskComments, issueComments };
}
