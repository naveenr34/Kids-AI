import { createHash } from 'node:crypto';
import { askProvider, Msg, ProviderId, QuotaExceeded } from './providers';
import {
  Age, Lang, isRememberable, looksUnsafe, normalize, privateInfo, privateReply, systemPrompt, unsafeReply,
} from './safety';

/** Where shared answers and daily usage are kept (Firestore in production, a Map in tests). */
export interface Store {
  getAnswer(id: string): Promise<{ answer: string; created: number } | undefined>;
  putAnswer(id: string, data: { question: string; answer: string; lang: Lang; age: Age; created: number }): Promise<void>;
  /** Adds one to today's count for this user and returns the new count. */
  countToday(uid: string): Promise<number>;
}

export interface AskInput { question: string; history?: Msg[]; lang?: Lang; age?: Age }
export interface AskResult { text: string; worry: boolean; fromMemory: boolean; blocked: boolean; provider?: ProviderId }
export class AllExhausted extends Error {}
export class DailyLimit extends Error {}

export const DAILY_LIMIT = 150; // questions per child account per day
const MAX_AGE_MS = 90 * 24 * 3600 * 1000;

export const answerId = (q: string, lang: Lang, age: Age) =>
  createHash('sha256').update(`${lang}|${age}|${normalize(q)}`).digest('hex').slice(0, 40);

export async function ask(
  uid: string,
  input: AskInput,
  store: Store,
  keys: Partial<Record<ProviderId, string>>,
  order: ProviderId[] = ['gemini', 'claude', 'openai'],
  doFetch?: typeof fetch,
): Promise<AskResult> {
  const lang: Lang = input.lang ?? 'en';
  const age: Age = input.age ?? 'young';
  const question = String(input.question ?? '').slice(0, 500).trim();
  if (!question) throw new Error('empty question');
  if (privateInfo.test(question)) return { text: privateReply(lang), worry: false, fromMemory: false, blocked: true };

  // Shared memory: one child's answered question is free for every other child.
  const id = answerId(question, lang, age);
  if (isRememberable(question)) {
    const saved = await store.getAnswer(id);
    if (saved && Date.now() - saved.created < MAX_AGE_MS) {
      return { text: saved.answer, worry: false, fromMemory: true, blocked: false };
    }
  }

  if ((await store.countToday(uid)) > DAILY_LIMIT) throw new DailyLimit();

  const history: Msg[] = [...(input.history ?? []).slice(-9), { fromChild: true, text: question }]
    .map((m) => ({ fromChild: !!m.fromChild, text: String(m.text).slice(0, 1000) }));
  while (history.length && !history[0].fromChild) history.shift();
  const system = systemPrompt(age, lang);

  for (const p of order) {
    const key = keys[p];
    if (!key) continue;
    try {
      let text = await askProvider(p, key, system, history, doFetch);
      const worry = text.startsWith('[WORRY]');
      text = text.replace('[WORRY]', '').trim();
      if (looksUnsafe(text)) return { text: unsafeReply(lang), worry, fromMemory: false, blocked: true, provider: p };
      if (!worry && isRememberable(question)) {
        await store.putAnswer(id, { question, answer: text, lang, age, created: Date.now() });
      }
      return { text, worry, fromMemory: false, blocked: false, provider: p };
    } catch (e) {
      if (!(e instanceof QuotaExceeded)) throw e;
    }
  }
  throw new AllExhausted();
}
