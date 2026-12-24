#!/usr/bin/env bash
# Run with bash tests/ephemeral.sh. No network or GitHub account required.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export tmp
sed 's|^cd /home/docker/actions-runner$|cd "$tmp"|' start.sh > "$tmp/start.sh"
curl() { echo '{"token":"stub"}'; }
jq() { cat >/dev/null; echo stub; }
export -f curl jq
cat > "$tmp/config.sh" <<'CONFIG'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$tmp/args"
CONFIG
printf '%s\n' '#!/usr/bin/env bash' 'exit "${JOB_STATUS:-0}"' > "$tmp/run.sh"
chmod +x "$tmp/config.sh" "$tmp/run.sh"

export REPO=owner/test ORG= RUNNER_LABELS=linux,x64 RUNNER_NAME='test runner' RUNNER_GROUP='CI pool'
export ACCESS_TOKEN=stub JOB_STATUS=0
unset RUNNER_EPHEMERAL
check_args() {
    bash "$tmp/start.sh" > "$tmp/log"
    printf '%s\n' "$@" > "$tmp/expected"
    diff -u "$tmp/expected" "$tmp/args"
}
repo=(--url https://github.com/owner/test --token stub --labels linux,x64 --name 'test runner')
check_args "${repo[@]}"
RUNNER_EPHEMERAL=false check_args "${repo[@]}"
RUNNER_EPHEMERAL=true check_args "${repo[@]}" --unattended --ephemeral
ORG=owner REPO= RUNNER_EPHEMERAL=true check_args --url https://github.com/owner --token stub \
    --labels linux,x64 --name 'test runner' --runnergroup 'CI pool' --unattended --ephemeral

status=0
RUNNER_EPHEMERAL=invalid bash "$tmp/start.sh" > "$tmp/log" 2>&1 || status=$?
[[ $status == 1 ]]
grep -q 'RUNNER_EPHEMERAL' "$tmp/log"
status=0
JOB_STATUS=42 RUNNER_EPHEMERAL=true bash "$tmp/start.sh" > "$tmp/log" || status=$?
[[ $status == 42 ]]
