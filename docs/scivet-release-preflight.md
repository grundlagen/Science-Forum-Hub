# SciVet release preflight

GitHub CI installs the locked workspace dependencies, checks types, runs the API's AI policy tests, and builds the workspace with explicit production frontend settings. This does not deploy anything.

Run `bash scripts/scivet-production-smoke.sh` from a dependency-installed Linux checkout before promotion. It requires ordinary-user Linux user/network namespaces, iproute2, Node.js, Python 3, curl, and PostgreSQL 16 binaries (set `PG_BIN` if installed outside `/usr/lib/postgresql/16/bin`). It fails without attempting the test if isolation is unavailable. The script starts its own temporary, synthetic PostgreSQL in a private loopback-only network namespace, overrides any caller database or auth configuration, builds the browser and API production artifacts, checks public fixture reads and anonymous write rejection, and shuts the processes down. Successful runs remove the temporary database; failed runs retain only their disposable fixture and logs for debugging.

Before real release, verify Clerk sign-in and signed-in moderation/account workflows in a separate staging tenant, document the intended public community-review stages, and review production database migration and backup separately. Never test with production records or credentials. New AI analysis remains opt-in; see [AI analysis](ai-analysis-deployment.md).
