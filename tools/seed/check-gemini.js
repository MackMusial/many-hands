// npm run check — confirms the Gemini key works before seeding.
// 1. Lists the models the key can use.  2. Makes one tiny structured-JSON call.
import { generateJson, geminiSettings, listModels } from './lib/gemini.js';

try {
  const { model } = geminiSettings();
  const models = await listModels();
  console.log(`Your key can use ${models.length} models. Flash models:`);
  for (const m of models.filter((name) => name.includes('flash'))) console.log(`  ${m}`);
  if (!models.includes(model)) {
    console.error(`\n✗ GEMINI_MODEL=${model} is not in that list. Pick one of the names above and put it in .env.`);
    process.exit(1);
  }
  const reply = await generateJson(
    'Name one volunteer task at a community food bank.',
    { type: 'OBJECT', properties: { task: { type: 'STRING' } }, required: ['task'] },
  );
  console.log(`\n✓ ${model} answered: ${JSON.stringify(reply)}`);
} catch (err) {
  console.error(`✗ ${err.message}`);
  process.exit(1);
}
