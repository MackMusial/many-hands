// Gemini REST call with structured JSON output (same approach as tools/seed).
// The key is passed in by the caller, which reads it from Secret Manager.

const API = 'https://generativelanguage.googleapis.com/v1beta';
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export async function generateJson({ key, model, prompt, schema, temperature = 0.2, attempts = 3 }) {
  let lastError;
  for (let attempt = 1; attempt <= attempts; attempt++) {
    try {
      const res = await fetch(`${API}/models/${model}:generateContent`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
        body: JSON.stringify({
          contents: [{ role: 'user', parts: [{ text: prompt }] }],
          generationConfig: { responseMimeType: 'application/json', responseSchema: schema, temperature },
        }),
      });
      if (!res.ok) {
        // Never pass Google's error body to the app: log a short version only.
        const err = new Error(`Gemini HTTP ${res.status}: ${(await res.text()).slice(0, 200)}`);
        err.retry = res.status === 429 || res.status >= 500;
        throw err;
      }
      const body = await res.json();
      const text = body.candidates?.[0]?.content?.parts?.map((p) => p.text ?? '').join('') ?? '';
      return JSON.parse(text);
    } catch (err) {
      lastError = err;
      const retryable = err.retry || err instanceof SyntaxError || err.name === 'TypeError';
      if (!retryable || attempt === attempts) break;
      await sleep(1000 * attempt);
    }
  }
  throw lastError;
}
