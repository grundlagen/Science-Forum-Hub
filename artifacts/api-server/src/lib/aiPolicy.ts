/** Sending paper content to AI is always opt-in at the deployment level. */
export function aiAnalysisEnabled(env: NodeJS.ProcessEnv = process.env): boolean {
  return env.SCIVET_ENABLE_AI === "true";
}

export function runAutomatedAiAnalysis(
  task: () => Promise<void>,
  env: NodeJS.ProcessEnv = process.env,
): void {
  if (aiAnalysisEnabled(env)) void task();
}
