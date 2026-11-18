// How seeded members' logins are derived from their AI-generated names.
// seed, verify and reset all use this, so they always agree on the emails.

export const seedDomain = () => process.env.SEED_EMAIL_DOMAIN?.trim() || 'manyhands-demo.test';

/** "María José López" -> ["maria.lopez@…", …], numbering duplicates (jo.kim2). */
export function seedEmails(names, domain = seedDomain()) {
  const used = new Set();
  return names.map((name) => {
    const ascii = name.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z\s-]/g, '');
    const words = ascii.split(/\s+/).filter(Boolean);
    let local = `${words[0]}.${words.at(-1)}`;
    for (let n = 2; used.has(local); n++) local = `${words[0]}.${words.at(-1)}${n}`;
    used.add(local);
    return `${local}@${domain}`;
  });
}

/** 555-0100 through 555-0199 are reserved for fiction, so these never reach a real person. */
export const seedPhone = (i) => `(989) 555-01${String(i).padStart(2, '0')}`;
