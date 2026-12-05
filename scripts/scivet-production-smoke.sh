#!/usr/bin/env bash
# Synthetic production smoke. Requires Linux user/network namespaces.
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
uid="$(id -u)"
gid="$(id -g)"
if [[ "$uid" == 0 ]]; then
  echo "Run the smoke check as an ordinary Linux user, not root." >&2
  exit 2
fi
pg_bin="${PG_BIN:-/usr/lib/postgresql/16/bin}"
for tool in unshare ip node curl python3; do
  command -v "$tool" >/dev/null || { echo "Required tool missing: $tool" >&2; exit 2; }
done
for tool in initdb pg_ctl createdb psql; do
  [[ -x "$pg_bin/$tool" ]] || { echo "Required PostgreSQL tool missing: $pg_bin/$tool" >&2; exit 2; }
done
for dir in lib/db artifacts/api-server artifacts/scivet; do
  [[ -d "$repo/$dir/node_modules" ]] || { echo "Install the workspace dependencies first: $dir" >&2; exit 2; }
done

# Set up loopback, then map back to the caller's non-root UID for PostgreSQL.
# No production environment variables, credentials, or network are inherited.
env -i HOME=/tmp LANG=C PATH="$PATH" unshare -Urn bash -c '
  set -e
  ip link set lo up
  exec unshare --user --map-user="$1" --map-group="$2" bash -s -- "$3" "$4"
' scivet-smoke "$uid" "$gid" "$repo" "$pg_bin" <<'ISOLATED'
set -euo pipefail
repo="$1"
pg_bin="$2"
tmp="$(mktemp -d)"
server=""
pg_started=false
cleanup() {
  local result=$?
  if [[ -n "$server" ]]; then kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; fi
  if $pg_started; then "$pg_bin/pg_ctl" -D "$tmp/pgdata" -m fast -w stop >/dev/null 2>&1 || true; fi
  if [[ $result == 0 ]]; then rm -rf -- "$tmp"; else echo "Failure logs retained in $tmp" >&2; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir "$tmp/pgsocket"
"$pg_bin/initdb" -D "$tmp/pgdata" --no-locale --username=fixture --auth=trust >"$tmp/initdb.log" 2>&1
"$pg_bin/pg_ctl" -D "$tmp/pgdata" -l "$tmp/postgres.log" -o "-h 127.0.0.1 -p 15443 -k $tmp/pgsocket" -w start
pg_started=true
"$pg_bin/createdb" -h 127.0.0.1 -p 15443 -U fixture scivet_fixture
export DATABASE_URL="postgresql://fixture@127.0.0.1:15443/scivet_fixture"
cd "$repo/lib/db"
./node_modules/.bin/drizzle-kit push --force --config=drizzle.config.ts >"$tmp/schema.log" 2>&1
"$pg_bin/psql" "$DATABASE_URL" -v ON_ERROR_STOP=1 >"$tmp/seed.log" <<'SQL'
INSERT INTO profiles (id,display_name) VALUES ('fixture-author','Synthetic contributor'),('fixture-reviewer','Synthetic reviewer');
INSERT INTO papers (author_id,title,abstract,body,fields,stage)
VALUES ('fixture-author','Synthetic survey sampling fixture',
'This artificial paper contains no real research.', 'Purely fictional fixture.', ARRAY['Archaeology'],'published');
INSERT INTO reviews (paper_id,author_id,stance,justification) VALUES (1,'fixture-reviewer','challenge','Synthetic review fixture, not a real judgement.');
SQL

export NODE_ENV=production PORT=18654 BASE_PATH=/
cd "$repo/artifacts/scivet"
./node_modules/.bin/vite build --config vite.config.ts --configLoader runner >"$tmp/frontend-build.log" 2>&1
test -s dist/public/index.html
echo "SciVet frontend production build passed."

cd "$repo/artifacts/api-server"
./node_modules/.bin/tsx --test tests/*.test.ts
node ./build.mjs >"$tmp/api-build.log" 2>&1
# Synthetic Clerk values satisfy config parsing only. No real signing or session.
export CLERK_PUBLISHABLE_KEY="pk_test_$(printf '%s' 'fixture-test.accounts.dev$' | base64 -w0)"
export CLERK_SECRET_KEY=sk_test_fixture_only_never_sent
node ./dist/index.mjs >"$tmp/api-run.log" 2>&1 &
server=$!
for i in {1..15}; do
  if curl --noproxy '*' -fsS -o /dev/null http://127.0.0.1:18654/api/healthz 2>/dev/null; then break; fi
  kill -0 "$server" 2>/dev/null || break
  sleep 1
done
python3 - <<'PY'
import json
from urllib import error, request

def probe(path, expected=200, data=None):
    raw = None if data is None else json.dumps(data).encode()
    req = request.Request("http://127.0.0.1:18654/api" + path, data=raw,
                          headers={"Content-Type": "application/json"})
    try:
        result = request.urlopen(req, timeout=4)
    except error.HTTPError as ex:
        result = ex
    with result:
        body = result.read()
        print(req.get_method(), path, result.status)
        if result.status != expected:
            raise RuntimeError(f"Unexpected status for {path}: {result.status}, wanted {expected}")
        return json.loads(body)

assert probe("/healthz") == {"status": "ok"}
assert any(row["title"] == "Synthetic survey sampling fixture" for row in probe("/feed/published"))
assert probe("/papers/1")["paper"]["title"] == "Synthetic survey sampling fixture"
assert probe("/papers/1/reviews")[0]["author"]["displayName"] == "Synthetic reviewer"
assert probe("/papers", 401, {"title": "Synthetic rejected write"}) == {"error": "Unauthorized"}
assert probe("/papers/1/reviews", 401, {"kind": "endorse"}) == {"error": "Unauthorized"}
assert probe("/papers/1/rerun-ai", 401, {}) == {"error": "Unauthorized"}
assert len(probe("/papers/1/reviews")) == 1
print("SciVet production smoke passed; no authentication bypass, model call, or write route executed.")
PY
ISOLATED
