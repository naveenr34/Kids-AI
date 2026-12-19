export type ProviderId = 'claude' | 'gemini' | 'openai';
export interface Msg { fromChild: boolean; text: string }
export class QuotaExceeded extends Error {}

type Fetch = typeof fetch;

const models: Record<ProviderId, string> = {
  claude: 'claude-haiku-5-5',
  gemini: 'gemini-flash-latest',
  openai: 'gpt-5-mini',
};

/** Calls one AI service with a server-held key. Throws QuotaExceeded on 429/402 or quota errors. */
export async function askProvider(
  p: ProviderId,
  key: string,
  system: string,
  history: Msg[],
  doFetch: Fetch = fetch,
): Promise<string> {
  let res: Response;
  if (p === 'claude') {
    res = await doFetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'x-api-key': key, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
      body: JSON.stringify({
        model: models.claude,
        max_tokens: 400,
        system,
        messages: history.map((m) => ({ role: m.fromChild ? 'user' : 'assistant', content: m.text })),
      }),
    });
  } else if (p === 'gemini') {
    res = await doFetch(`https://generativelanguage.googleapis.com/v1beta/models/${models.gemini}:generateContent`, {
      method: 'POST',
      headers: { 'x-goog-api-key': key, 'content-type': 'application/json' },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: system }] },
        contents: history.map((m) => ({ role: m.fromChild ? 'user' : 'model', parts: [{ text: m.text }] })),
        generationConfig: { maxOutputTokens: 400 },
      }),
    });
  } else {
    res = await doFetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST',
      headers: { authorization: `Bearer ${key}`, 'content-type': 'application/json' },
      body: JSON.stringify({
        model: models.openai,
        messages: [
          { role: 'system', content: system },
          ...history.map((m) => ({ role: m.fromChild ? 'user' : 'assistant', content: m.text })),
        ],
      }),
    });
  }
  if (res.status === 429 || res.status === 402) throw new QuotaExceeded(p);
  if (!res.ok) {
    const body = await res.text();
    if (/quota|insufficient|credit balance|RESOURCE_EXHAUSTED/i.test(body)) throw new QuotaExceeded(p);
    throw new Error(`${p}: HTTP ${res.status}`);
  }
  const j: any = await res.json();
  const text =
    p === 'claude'
      ? j.content.filter((b: any) => b.type === 'text').map((b: any) => b.text).join('')
      : p === 'gemini'
        ? j.candidates[0].content.parts.map((x: any) => x.text ?? '').join('')
        : j.choices[0].message.content;
  return String(text).trim();
}
