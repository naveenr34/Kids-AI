import { initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { defineSecret } from 'firebase-functions/params';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { AllExhausted, DailyLimit, Store, ask } from './gubbi';

initializeApp();
const db = getFirestore();

// AI keys live only in Google Secret Manager, never in the app.
const ANTHROPIC = defineSecret('ANTHROPIC_API_KEY');
const GEMINI = defineSecret('GEMINI_API_KEY');
const OPENAI = defineSecret('OPENAI_API_KEY');

const store: Store = {
  async getAnswer(id) {
    const d = await db.collection('answers').doc(id).get();
    if (!d.exists) return undefined;
    await d.ref.update({ hits: FieldValue.increment(1) });
    return d.data() as { answer: string; created: number };
  },
  async putAnswer(id, data) {
    await db.collection('answers').doc(id).set({ ...data, hits: 0 });
  },
  async countToday(uid) {
    const day = new Date().toISOString().slice(0, 10);
    const ref = db.collection('usage').doc(`${uid}_${day}`);
    await ref.set({ n: FieldValue.increment(1), expires: Date.now() + 2 * 86400000 }, { merge: true });
    return ((await ref.get()).data()?.n as number) ?? 1;
  },
};

/**
 * The app calls this instead of an AI service. Requires Firebase Auth (anonymous
 * sign-in works on Fire tablets, which have no Google Play services).
 */
export const askGubbi = onCall(
  { secrets: [ANTHROPIC, GEMINI, OPENAI], region: 'asia-south1', maxInstances: 10, timeoutSeconds: 30 },
  async (req) => {
    if (!req.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
    try {
      return await ask(req.auth.uid, req.data ?? {}, store, {
        claude: ANTHROPIC.value() || undefined,
        gemini: GEMINI.value() || undefined,
        openai: OPENAI.value() || undefined,
      });
    } catch (e) {
      if (e instanceof AllExhausted) throw new HttpsError('resource-exhausted', 'Gubbi needs a nap.');
      if (e instanceof DailyLimit) throw new HttpsError('resource-exhausted', 'That is enough questions for today.');
      throw new HttpsError('internal', 'Something went wrong.');
    }
  },
);
