import { test } from "node:test";
import assert from "node:assert/strict";
import { aiAnalysisEnabled, runAutomatedAiAnalysis } from "../src/lib/aiPolicy";

test("absent or non-exact AI setting does not schedule any work", () => {
  for (const setting of [undefined, "", "0", "1", "false", "TRUE", " true "]) {
    const env = setting === undefined ? {} : { SCIVET_ENABLE_AI: setting };
    assert.equal(aiAnalysisEnabled(env), false);
    let queued = 0;
    runAutomatedAiAnalysis(async () => { queued++; }, env);
    assert.equal(queued, 0);
  }
});

test("explicit enable can schedule a local synthetic task", () => {
  const env = { SCIVET_ENABLE_AI: "true" };
  assert.equal(aiAnalysisEnabled(env), true);
  let queued = 0;
  runAutomatedAiAnalysis(async () => { queued++; }, env);
  assert.equal(queued, 1);
});
