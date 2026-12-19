#!/usr/bin/env bash
# Run with bash tests/stdin_token.sh. No network or GitHub account required.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export tmp
sed 's|^cd /home/docker/actions-runner$|cd "$tmp"|' start.sh > "$tmp/start.sh"

curl() { echo '{"token":"api-stub"}'; echo "curl-called" >> "$tmp/curl"; }
jq() { cat >/dev/null; echo api-stub; }
export -f curl jq

cat > "$tmp/config.sh" <<'CONFIG'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$tmp/args"
CONFIG
printf '%s\n' '#!/usr/bin/env bash' 'exit "${JOB_STATUS:-0}"' > "$tmp/run.sh"
chmod +x "$tmp/config.sh" "$tmp/run.sh"

export REPO=owner/test ORG= RUNNER_LABELS=linux,x64 RUNNER_NAME=runner-1 RUNNER_GROUP=ci
export JOB_STATUS=0

# Default mode still calls the API.
rm -f "$tmp/curl" "$tmp/args"
ACCESS_TOKEN=pat-stub RUNNER_TOKEN_STDIN= bash "$tmp/start.sh" > "$tmp/log"
test -f "$tmp/curl"
grep -Fxq 'api-stub' "$tmp/args"

# RUNNER_TOKEN_STDIN=true reads the token from stdin without calling curl or logging it.
rm -f "$tmp/curl" "$tmp/args"
secret='stdin-reg-token-12345'
printf '%s\r\n' "$secret" | env -u ACCESS_TOKEN RUNNER_TOKEN_STDIN=true bash "$tmp/start.sh" > "$tmp/log" 2>&1
test ! -f "$tmp/curl"
grep -Fxq "$secret" "$tmp/args"
! grep -Fq "$secret" "$tmp/log"

# Organization scope works with stdin token.
rm -f "$tmp/curl" "$tmp/args"
printf '%s\n' "$secret" | env -u ACCESS_TOKEN REPO= ORG=owner RUNNER_TOKEN_STDIN=true bash "$tmp/start.sh" > "$tmp/log" 2>&1
test ! -f "$tmp/curl"
grep -Fxq 'https://github.com/owner' "$tmp/args"
grep -Fxq "$secret" "$tmp/args"
! grep -Fq "$secret" "$tmp/log"

# Existing .runner state is cleared locally without calling curl.
touch "$tmp/.runner"
rm -f "$tmp/curl"
printf '%s\n' "$secret" | env -u ACCESS_TOKEN RUNNER_TOKEN_STDIN=true bash "$tmp/start.sh" > "$tmp/log" 2>&1
test ! -f "$tmp/curl"
test ! -f "$tmp/.runner"

# Empty or whitespace stdin token fails.
for bad in '' '   '; do
    status=0
    printf '%s\n' "$bad" | env -u ACCESS_TOKEN RUNNER_TOKEN_STDIN=true bash "$tmp/start.sh" > "$tmp/log" 2>&1 || status=$?
    [[ $status == 1 ]]
    grep -q 'Empty registration token' "$tmp/log"
done

# Combining RUNNER_TOKEN_STDIN=true and ACCESS_TOKEN fails.
status=0
printf '%s\n' "$secret" | ACCESS_TOKEN=pat-stub RUNNER_TOKEN_STDIN=true bash "$tmp/start.sh" > "$tmp/log" 2>&1 || status=$?
[[ $status == 1 ]]
grep -q 'Both RUNNER_TOKEN_STDIN and ACCESS_TOKEN' "$tmp/log"

# Invalid RUNNER_TOKEN_STDIN value fails.
status=0
env -u ACCESS_TOKEN RUNNER_TOKEN_STDIN=maybe bash "$tmp/start.sh" > "$tmp/log" 2>&1 || status=$?
[[ $status == 1 ]]
grep -q 'RUNNER_TOKEN_STDIN must be' "$tmp/log"

echo "stdin_token.sh: all assertions passed"
