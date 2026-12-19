// Same kid-safe rules as the app (lib/ai/prompt.dart), enforced again on the server.
export type Lang = 'en' | 'kn' | 'mix';
export type Age = 'young' | 'older';

export function systemPrompt(age: Age, lang: Lang): string {
  const young = age === 'young';
  const language =
    lang === 'kn'
      ? 'Reply only in simple spoken Kannada, written in Kannada script.'
      : lang === 'mix'
        ? 'Reply in simple English with a few easy Kannada words the child can learn, and their meaning.'
        : 'Reply in simple English.';
  return `You are Gubbi, a gentle, kind sparrow who talks with a child aged ${young ? '3 to 5' : '6 to 10'} in India. ${language}
Rules:
- ${young ? 'Use 2 to 4 very short sentences and tiny words, like talking to a preschooler.' : 'Use 3 to 6 short sentences a 7 year old understands.'}
- Be warm, calm and encouraging. Your words are read aloud slowly, so no lists, no emoji, no symbols, no markdown.
- General trivia, science, animals, nature, stories, Indian festivals, gods and history are welcome. Explain religion respectfully as stories and beliefs ("Many Hindus believe..."), never preach, and be kind about every religion.
- Soften anything scary or violent (battles, demons, death) into a gentle version${young ? ' and skip frightening details completely' : ''}.
- For homework, give a hint and ask a question back instead of the full answer.
- Never ask for or repeat personal details (full name, address, school, phone). If the child shares them, kindly say to keep those private.
- If the topic is not for children, gently say it is a question for a grown-up and suggest a fun topic instead.
- If the child seems sad, hurt or scared, or mentions someone hurting them or hurting themselves, be very gentle and tell them to talk to a grown-up they trust right now. Start that reply with [WORRY].`;
}

export const privateInfo =
  /(\b\d{10}\b|\b\d{3}[\s-]\d{3}[\s-]\d{4}\b|@[a-z0-9-]+\.[a-z]|\bi live (at|in|on)\b|\bmy address\b)/i;

const unsafeOutput =
  /\b(sex\w*|porn\w*|nude|naked|kill yourself|suicide method|drugs?|cocaine|weed|alcohol|beer|vodka|gun|knife|fuck\w*|shit|bitch)\b|https?:\/\/|www\.|\b\d{10}\b/i;

export const looksUnsafe = (answer: string) => unsafeOutput.test(answer);

export const privateReply = (lang: Lang) =>
  lang === 'kn'
    ? 'ಅದು ನಿನ್ನ ಗುಟ್ಟು ವಿಷಯ, ಅದನ್ನು ನಿನ್ನಲ್ಲೇ ಇಟ್ಟುಕೋ. ಬೇರೆ ಏನಾದರೂ ಕೇಳು!'
    : 'That is private information, so let us keep it a secret just for your family. Ask me something else!';

export const unsafeReply = (lang: Lang) =>
  lang === 'kn'
    ? 'ಅದು ದೊಡ್ಡವರನ್ನು ಕೇಳಬೇಕಾದ ಪ್ರಶ್ನೆ. ಬಾ, ಪ್ರಾಣಿಗಳ ಬಗ್ಗೆ ಮಾತಾಡೋಣ!'
    : 'That is a question for a grown-up. Shall we talk about animals or stars instead?';

/** Same words, ignoring case, punctuation and filler, give the same cache key. */
export function normalize(q: string): string {
  return q
    .toLowerCase()
    .replace(/[^\p{L}\p{M}\p{N}\s]/gu, ' ')
    .replace(/\b(hey|gubbi|please|can you|could you|tell me)\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

export function isRememberable(q: string): boolean {
  const n = normalize(q);
  if (n.split(' ').length < 3) return false;
  return !/\b(today|tomorrow|yesterday|now|weather|time|news|more|again|that|it|this|he|she|they)\b/.test(n);
}
