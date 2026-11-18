// Calls the Gemini REST API with plain fetch (no SDK), and asks for JSON that
// matches a schema ("structured output"), so the reply can be parsed reliably.
// Phase 5's Cloud Function uses this same approach.

const API = 'https://generativelanguage.googleapis.com/v1beta';

export function geminiSettings() {
  const key = process.env.GEMINI_API_KEY?.trim();
  const model = process.env.GEMINI_MODEL?.trim() || 'gemini-3.5-flash-lite';
  if (!key) throw new Error('GEMINI_API_KEY is missing. Copy .env.example to .env and add your key.');
  return { key, model };
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/**
 * Sends one prompt and returns the parsed JSON reply.
 * Retries with growing waits on rate limits (429), server hiccups (5xx) and
 * replies that aren't valid JSON, since a free-tier key hits limits easily.
 */
export async function generateJson(prompt, schema, { temperature = 1, attempts = 5 } = {}) {
  const { key, model } = geminiSettings();
  let lastError;
  for (let attempt = 1; attempt <= attempts; attempt++) {
    try {
      const res = await fetch(`${API}/models/${model}:generateContent`, {
        method: 'POST',
        // The key goes in a header, not the URL, so it never shows up in logs.
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
        body: JSON.stringify({
          contents: [{ role: 'user', parts: [{ text: prompt }] }],
          generationConfig: { responseMimeType: 'application/json', responseSchema: schema, temperature },
        }),
      });
      if (!res.ok) {
        const detail = (await res.text()).slice(0, 300);
        const err = new Error(`Gemini HTTP ${res.status}: ${detail}`);
        err.retry = res.status === 429 || res.status >= 500;
        throw err;
      }
      const body = await res.json();
      const text = body.candidates?.[0]?.content?.parts?.map((p) => p.text ?? '').join('') ?? '';
      try {
        return JSON.parse(text);
      } catch {
        const err = new Error(`Gemini returned text that isn't JSON (finishReason: ${body.candidates?.[0]?.finishReason})`);
        err.retry = true;
        throw err;
      }
    } catch (err) {
      lastError = err;
      const retryable = err.retry || err.name === 'TypeError'; // TypeError = network failure
      if (!retryable || attempt === attempts) break;
      const wait = 2000 * 2 ** (attempt - 1);
      console.warn(`  ${err.message.split('\n')[0]} — retrying in ${wait / 1000}s`);
      await sleep(wait);
    }
  }
  throw lastError;
}

/** Lists the models this key can call generateContent on. */
export async function listModels() {
  const { key } = geminiSettings();
  const res = await fetch(`${API}/models?pageSize=200`, { headers: { 'x-goog-api-key': key } });
  if (!res.ok) throw new Error(`Gemini HTTP ${res.status}: ${(await res.text()).slice(0, 300)}`);
  const body = await res.json();
  return (body.models || [])
    .filter((m) => m.supportedGenerationMethods?.includes('generateContent'))
    .map((m) => m.name.replace(/^models\//, ''));
}
