// Signs in as a member using the normal Firebase JS SDK (the same SDK and the
// same firestore.rules the app is bound by). Each member gets their own
// Firebase "app instance", so the script can be signed in as many people at once.
import { deleteApp, initializeApp } from 'firebase/app';
import { createUserWithEmailAndPassword, getAuth, signInWithEmailAndPassword } from 'firebase/auth';
import { getFirestore, writeBatch } from 'firebase/firestore';
import { firebaseConfig } from './firebase-config.js';

const apps = [];

/**
 * Returns { uid, email, db } for the member, creating the login if needed.
 * create: false only signs in (used by verify and reset).
 */
export async function session(email, password, { create = true } = {}) {
  const app = initializeApp(firebaseConfig, `as-${email}`);
  apps.push(app);
  const auth = getAuth(app);
  let cred;
  try {
    cred = await signInWithEmailAndPassword(auth, email, password);
  } catch (err) {
    const missing = err.code === 'auth/user-not-found' || err.code === 'auth/invalid-credential';
    if (!create || !missing) throw err;
    cred = await createUserWithEmailAndPassword(auth, email, password);
  }
  return { uid: cred.user.uid, email: cred.user.email, user: cred.user, db: getFirestore(app) };
}

/** Lets the Node process exit: open Firestore connections would keep it alive. */
export async function closeAll() {
  await Promise.all(apps.splice(0).map((app) => deleteApp(app)));
}

/**
 * Writes many documents in batches. A batch is atomic (all or nothing) and is
 * one network round trip, which is far faster than one write at a time.
 * Firestore allows up to 500 writes per batch.
 * ops: array of (batch) => void
 */
export async function commitInBatches(db, ops, size = 400) {
  for (let i = 0; i < ops.length; i += size) {
    const batch = writeBatch(db);
    for (const op of ops.slice(i, i + size)) op(batch);
    await batch.commit();
  }
}
