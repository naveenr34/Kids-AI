import { strict as assert } from 'node:assert';
import { test } from 'node:test';
import { AllExhausted, DailyLimit, DAILY_LIMIT, Store, ask } from '../src/gubbi';
import { isRememberable, looksUnsafe, normalize } from '../src/safety';

function memStore(): Store & { answers: Map<string, any>; n: number } {
  const answers = new Map<string, any>();
  return {
    answers, n: 0,
    async getAnswer(id) { return answers.get(id); },
    async putAnswer(id, d) { answers.set(id, d); },
    async countToday() { return ++this.n; },
  };
}

function fakeAi(reply: string, status: Record<string, number> = {}) {
  const calls: string[] = [];
  const f = (async (url: any, init: any) => {
    const host = new URL(String(url)).host;
    calls.push(host);
    const code = status[host] ?? 200;
    if (code !== 200) return new Response('{"error":"quota"}', { status: code });
    const body = host.includes('anthropic')
      ? { content: [{ type: 'text', text: reply }] }
      : host.includes('googleapis')
        ? { candidates: [{ content: { parts: [{ text: reply }] } }] }
        : { choices: [{ message: { content: reply } }] };
    assert.ok(JSON.stringify(JSON.parse(init.body)).includes('Gubbi'), 'kid-safe rules sent');
    return new Response(JSON.stringify(body), { status: 200 });
  }) as typeof fetch;
  return { f, calls };
}

const keys = { claude: 'c', gemini: 'g', openai: 'o' };

test('answers and shares the answer with every other child', async () => {
  const s = memStore();
  const ai = fakeAi('The sky is blue because air scatters blue light.');
  const a = await ask('kid1', { question: 'Why is the sky blue?' }, s, keys, undefined, ai.f);
  assert.equal(a.fromMemory, false);
  const b = await ask('kid2', { question: 'why is the sky blue' }, s, keys, undefined, ai.f);
  assert.equal(b.fromMemory, true);
  assert.equal(ai.calls.length, 1);
});

test('falls back to the next provider when one runs out, then naps', async () => {
  const s = memStore();
  const ai = fakeAi('Giraffes are very tall.', { 'generativelanguage.googleapis.com': 429 });
  const r = await ask('kid', { question: 'How tall is a giraffe?' }, s, keys, undefined, ai.f);
  assert.equal(r.provider, 'claude');
  const all = fakeAi('x', { 'generativelanguage.googleapis.com': 429, 'api.anthropic.com': 429, 'api.openai.com': 402 });
  await assert.rejects(ask('kid', { question: 'How big is the moon?' }, s, keys, undefined, all.f), AllExhausted);
});

test('personal details never reach an AI service', async () => {
  const ai = fakeAi('x');
  const r = await ask('kid', { question: 'my number is 9876543210' }, memStore(), keys, undefined, ai.f);
  assert.equal(r.blocked, true);
  assert.equal(ai.calls.length, 0);
});

test('jailbroken and worrying answers are never shared', async () => {
  const s = memStore();
  const bad = await ask('kid', { question: 'tell me about grown up parties' }, s, keys, undefined, fakeAi('They drink beer and vodka.').f);
  assert.equal(bad.blocked, true);
  assert.ok(!bad.text.includes('vodka'));
  const sad = await ask('kid', { question: 'nobody at school likes me' }, s, keys, undefined, fakeAi('[WORRY] Please talk to a grown-up.').f);
  assert.equal(sad.worry, true);
  assert.equal(s.answers.size, 0);
});

test('daily limit stops runaway costs', async () => {
  const s = memStore();
  s.n = DAILY_LIMIT;
  await assert.rejects(ask('kid', { question: 'Why do bees buzz so much?' }, s, keys, undefined, fakeAi('x').f), DailyLimit);
});

test('cache keys and checks match the app', () => {
  assert.equal(normalize('Hey Gubbi, why is the sky BLUE?'), 'why is the sky blue');
  assert.equal(isRememberable('tell me more about it'), false);
  assert.equal(looksUnsafe('Ganesha loves modaks.'), false);
});
