# Optional AI analysis

SciVet starts with new AI analysis disabled. Papers can still be submitted, revised, read, and reviewed by people. Existing reports remain visible. Saving a revision does not promise that any AI job has started.

Only set `SCIVET_ENABLE_AI=true` on deployments that explicitly intend to send paper content to the configured AI provider. Configure that provider's credentials at deployment time, not in source control. The provider client is not initialized while AI is disabled. Missing or other values, including `TRUE`, leave AI off. An authenticated request to rerun AI while disabled returns HTTP 503; unauthenticated writes remain protected.

Run the policy unit tests with `pnpm --filter @workspace/api-server test`. They exercise only local synthetic callbacks. No provider credentials are needed.
