#!/usr/bin/env bash
# Tests in containers, isolated from any development instance.
# See doc/Tests.md.
#
#   ./test.sh unit         Ruby unit tests (no database needed)
#   ./test.sh e2e          start test stack, run Playwright, stop stack
#   ./test.sh e2e-run      run Playwright against an already running stack (./test.sh up)
#   ./test.sh all          tailwind.css check + unit + e2e
#   ./test.sh up | down    start / stop (and wipe) the test stack
#   ./test.sh logs [svc]   follow logs of the test stack
#
# Environment:
#   KEEP=1                 leave the test stack running after e2e
#   E2E_ARGS="…"           arguments for `playwright test` (default: the desktop,
#                          mobile and smoke projects; UI tour: --project=screens)
#   UPDATE_KNOWN_PAGE_ERRORS=1  rewrite test/e2e/tests/known-page-errors.json
#   E2E_BASE_URL, SMOKE_ACCOUNTS, LOGIN_CODE
#                          exploratory page report against another instance,
#                          see doc/Tests.md ("Erkundungslauf")
#   TOUR_MODES=light,dark, TOUR_OUT=<name>
#                          UI tour also in dark mode / into its own folder
#                          (doc/Tests.md, "UI-Tour")

set -euo pipefail
cd "$(dirname "$0")"

export DASHBOARD_ENV=env.test.rb
BASE_URL=http://localhost:8125
PLAYWRIGHT_IMAGE=mcr.microsoft.com/playwright:v1.55.1-noble
MAILPIT_URL=http://localhost:8126
STACK_SERVICES=(nginx ruby neo4j timetable mailpit nextcloud imap)

compose() { ./config.rb "$@"; }

prepare_input() {
    # example data with a school year around today (mounted as /data)
    ruby test/prepare_example_data.rb src/example-data .test-stack/input
    # a git repo, like the real data repo (uploads on /datenpflege commit to it)
    git -C .test-stack/input init -q
    git -C .test-stack/input add -A
    git -C .test-stack/input -c user.name=Test -c user.email=test@test.invalid commit -q -m 'Beispieldaten'
}

prepare() {
    # The nginx image COPYs docker/nginx/default.conf, which only exists after
    # the normal ./config.rb ran once. The test stack mounts its own config
    # over it, so any file will do for the build.
    if [ ! -f docker/nginx/default.conf ]; then
        compose config --quiet >/dev/null
        cp docker/nginx/default.test.conf docker/nginx/default.conf
    fi
    compose build "${STACK_SERVICES[@]}"
}

wait_for() {
    local what=$1 cmd=$2 timeout=${3:-300} waited=0
    printf 'Waiting for %s ' "$what"
    until eval "$cmd" >/dev/null 2>&1; do
        sleep 2; waited=$((waited + 2)); printf '.'
        if [ "$waited" -ge "$timeout" ]; then
            echo " timed out after ${timeout}s"; return 1
        fi
    done
    echo " ok (${waited}s)"
}

ensure_sso_keys() {
    # Logged-in pages need /internal/sso-keys – throwaway keys for tests only.
    compose run --rm --no-deps -T --entrypoint "ruby test/create_sso_keys.rb" ruby
    [ -f .test-stack/internal/sso-keys/sso_private.pem ] || { echo "SSO keys missing"; return 1; }
}

ensure_werkstatt_example() {
    # /api/werkstatt serves /internal/werkstatt.html – a stand-in for the tests
    compose run --rm --no-deps -T --entrypoint "ruby test/create_werkstatt_example.rb" ruby
}

ensure_lernapp_example() {
    # repositories the publishing tests make and the dashboard fetches
    # (LERNAPPS_GIT_REWRITE in src/ruby/test/credentials.rb)
    mkdir -p .test-stack/internal/lernapp-remotes
    # the app hosts (*.apps.localhost) serve internal/lernapps/live/<id> –
    # a demo app for test/e2e/tests/lernapps-hosting.spec.ts
    rm -rf .test-stack/internal/lernapps/live/demo-app
    mkdir -p .test-stack/internal/lernapps/live
    cp -r test/lernapps/demo-app .test-stack/internal/lernapps/live/demo-app
    # the example apps (test/lernapps/beispiel-stufe-*, published as the
    # repositories lernapp-beispiel-stufe-*), as the platform delivers them:
    # without README.md, AGENTS.md and lernapp-tests/; one more copy under an
    # id nobody registered, which runs as on another server
    for app in test/lernapps/beispiel-stufe-*/; do
        id=$(basename "$app")
        for target in "$id" "lokal-${id#beispiel-}"; do
            rm -rf ".test-stack/internal/lernapps/live/$target"
            cp -r "$app" ".test-stack/internal/lernapps/live/$target"
            rm -rf ".test-stack/internal/lernapps/live/$target/README.md" \
                   ".test-stack/internal/lernapps/live/$target/AGENTS.md" \
                   ".test-stack/internal/lernapps/live/$target/lernapp-tests"
        done
    done
    # the level 2 example once more as a repository that serves a folder
    # ("dir": "app", lernapp.json above it): lernapp-1.js finds the manifest
    # locally there too
    rm -rf .test-stack/internal/lernapps/live/lokal-ordner
    mkdir -p .test-stack/internal/lernapps/live/lokal-ordner/app
    cp -r test/lernapps/beispiel-stufe-2/index.html test/lernapps/beispiel-stufe-2/_lernapp \
        .test-stack/internal/lernapps/live/lokal-ordner/app/
    sed 's/"dir": "\."/"dir": "app"/' test/lernapps/beispiel-stufe-2/lernapp.json \
        > .test-stack/internal/lernapps/live/lokal-ordner/lernapp.json
}

stack_up() {
    stack_down
    prepare_input
    prepare
    ensure_sso_keys
    ensure_werkstatt_example
    ensure_lernapp_example
    compose up -d "${STACK_SERVICES[@]}"
    wait_for "dashboard" "curl -fsS $BASE_URL/api/ping"
    wait_for "timetable service" "compose exec -T ruby curl -fsS http://timetable:8080/api/update/all"
    wait_for "mailpit" "curl -fsS $MAILPIT_URL/api/v1/info"
    wait_for "nextcloud stand-in" "curl -fsS http://localhost:8127/_requests"
    wait_for "imap stand-in" "curl -fsS http://localhost:8128/_log"
    seed
}

seed() {
    # test accounts for the login tests (two-factor, OTP), see test/e2e/seed.cypher
    compose exec -T neo4j cypher-shell -a bolt://localhost:7687 --format plain < test/e2e/seed.cypher
}

stack_down() {
    compose down --remove-orphans >/dev/null 2>&1 || true
    if [ -d .test-stack ]; then
        rm -rf .test-stack
    fi
}

run_unit() {
    # the example apps carry a copy of the interface (lernapp-1.js) – the current one
    for copy in test/lernapps/beispiel-stufe-*/_lernapp/lernapp-1.js; do
        if ! cmp -s "$copy" src/static/lernapps/lernapp-1.js; then
            echo "$copy differs from src/static/lernapps/lernapp-1.js (copy it over)" >&2
            return 1
        fi
    done
    # the guide shows the app hosts' rules for apps' own tests – the current ones
    local rule
    while IFS= read -r rule; do
        if ! grep -qF -- "$rule" doc/Lern-Apps.md; then
            echo "doc/Lern-Apps.md lacks a rule of config.rb (lernapps_csp, lernapps_permissions): $rule" >&2
            return 1
        fi
    done < <(sed -n -e '/^    lernapps_csp = \[/,/^    \]/s/^ *"\(.*\)",$/\1/p' -e "s/^ *lernapps_permissions = '\(.*\)'$/\1/p" config.rb \
        | sed 's/#{lernapps_dashboard}/https:\/\/<dashboard>/')
    [ -d .test-stack/input ] || prepare_input
    compose build ruby
    compose run --rm --no-deps -T --entrypoint "ruby test/run_unit.rb" ruby
}

run_playwright() {
    # made here, or docker makes it for the mount (as root) when the stack is
    # down, and the next »up« can't remove .test-stack
    mkdir -p .test-stack/internal/lernapp-remotes
    docker run --rm --network host --ipc host \
        --user "$(id -u):$(id -g)" -e HOME=/tmp -e npm_config_cache=/tmp/.npm \
        -e BASE_URL="${E2E_BASE_URL:-$BASE_URL}" -e MAILPIT_URL="$MAILPIT_URL" -e CI=1 -e TZ=Europe/Berlin \
        -e SMOKE_ACCOUNTS -e LOGIN_CODE -e SAVE_PAGES_DIR -e TOUR_MODES -e TOUR_OUT \
        -e STATIC_DIR=/static -e UPDATE_KNOWN_PAGE_ERRORS="${UPDATE_KNOWN_PAGE_ERRORS:-0}" \
        -v "$PWD/test/e2e:/e2e" -v "$PWD/src/static:/static:ro" \
        -v "$PWD/src/mail-account-bot:/mail-account-bot:ro" \
        -v "$PWD/.test-stack/internal/lernapp-remotes:/remotes" -v "$PWD/test/lernapps:/lernapps:ro" -w /e2e \
        "$PLAYWRIGHT_IMAGE" \
        bash -c "npm ci --no-audit --no-fund --loglevel=error && npx playwright test ${E2E_ARGS:---project=desktop --project=mobile --project=smoke}"
}

run_e2e() {
    stack_up
    local status=0
    run_playwright || status=$?
    if [ "${KEEP:-0}" = "1" ]; then
        echo "Test stack still running on $BASE_URL (./test.sh down to stop)"
    else
        stack_down
    fi
    return $status
}

check_tailwind() {
    # the committed CSS must come from the tracked pages (tailwind.config.js)
    if command -v npx >/dev/null; then
        ./tailwind.sh check
    else
        echo "npx not found – tailwind.css not checked"
    fi
}

case "${1:-}" in
    unit) run_unit ;;
    e2e)  run_e2e ;;
    e2e-run) run_playwright ;;
    all)  check_tailwind && run_unit && run_e2e ;;
    up)   stack_up; echo "Test stack running on $BASE_URL" ;;
    down) stack_down ;;
    logs) shift; compose logs -f "$@" ;;
    *)    sed -n '2,15p' "$0"; exit 1 ;;
esac
