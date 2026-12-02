#!/usr/bin/env bash
# Drives the real recipe scripts on this macOS host (no Multipass installed).
set -u
R=/Users/austinlakescapes/.no-mistakes/worktrees/90205a2052fe/01M8S93XCTJQTTXY8CEMBK9RN7
T=$(mktemp -d "${TMPDIR:-/tmp}/orca-vm-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
FAKE_TOKEN=ghp_FAKEVALUE_notreal_0123456789

echo "== 1. setup.sh without ORCA_VM_SETUP (what orca scripts.setup runs in every workspace)"
env -u ORCA_VM_SETUP bash "$R/scripts/setup.sh"; echo "exit=$?"

echo
echo "== 2. git credential fill through real git + recipe helper, host github.com"
cd "$T" && git init -q h && cd h
printf 'protocol=https\nhost=github.com\n\n' | GH_TOKEN=$FAKE_TOKEN GIT_TERMINAL_PROMPT=0 \
  git -c credential.helper= -c "credential.helper=$R/scripts/orca-vm/git-credential-github.sh" credential fill \
  | sed "s/$FAKE_TOKEN/<GH_TOKEN value redacted>/"
echo "exit=${PIPESTATUS[1]}"

echo
echo "== 3. adversarial: non-GitHub host must not receive the token"
out=$(printf 'protocol=https\nhost=evil.example.com\n\n' | GH_TOKEN=$FAKE_TOKEN GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false \
  git -c credential.helper= -c "credential.helper=$R/scripts/orca-vm/git-credential-github.sh" credential fill 2>&1); rc=$?
printf '%s\n' "$out" | sed "s/$FAKE_TOKEN/<LEAKED>/"
echo "exit=$rc"; case "$out" in *"$FAKE_TOKEN"*) echo "RESULT: TOKEN LEAKED";; *) echo "RESULT: token not offered";; esac

echo
echo "== 4. adversarial: http (not https) github.com must not receive the token"
out=$(printf 'protocol=http\nhost=github.com\n\n' | GH_TOKEN=$FAKE_TOKEN GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false \
  git -c credential.helper= -c "credential.helper=$R/scripts/orca-vm/git-credential-github.sh" credential fill 2>&1); rc=$?
echo "exit=$rc"; case "$out" in *"$FAKE_TOKEN"*) echo "RESULT: TOKEN LEAKED";; *) echo "RESULT: token not offered";; esac

echo
echo "== 5. helper file holds no secret; git config gets no secret"
grep -c "$FAKE_TOKEN" "$R/scripts/orca-vm/git-credential-github.sh" || true
git config --list --show-origin | grep -c "$FAKE_TOKEN" || true

echo
echo "== 6. lifecycle scripts on a host without multipass: clear refusal, no state written to repo"
for s in create suspend resume destroy; do
  echo "-- multipass-$s.sh"
  echo '{"instanceId":"ws-test-1"}' | env XDG_STATE_HOME="$T/state" ORCA_VM_INSTANCE_ID=ws-test-1 \
    bash "$R/scripts/orca-vm/multipass-$s.sh"; echo "exit=$?"
done
echo "-- state files under XDG_STATE_HOME:"; find "$T/state" -type f 2>/dev/null || echo "(none)"
echo "-- git status of worktree (must be clean):"; git -C "$R" status --porcelain; echo "(end)"
