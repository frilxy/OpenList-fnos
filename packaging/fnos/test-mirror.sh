#!/bin/bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

git init -q --bare "$tmp/upstream.git"
git init -q --bare "$tmp/origin.git"

git init -q "$tmp/seed"
git -C "$tmp/seed" symbolic-ref HEAD refs/heads/main
git -C "$tmp/seed" remote add origin "$tmp/upstream.git"
mkdir -p "$tmp/seed/.github/workflows"
printf 'name: upstream-a\n' > "$tmp/seed/.github/workflows/upstream.yml"
printf 'base\n' > "$tmp/seed/src.txt"
git -C "$tmp/seed" add -A
git -C "$tmp/seed" commit -qm initial
git -C "$tmp/seed" push -q origin main

git clone -q "$tmp/origin.git" "$tmp/work"
cd "$tmp/work"
git fetch -q "$tmp/upstream.git" main
git switch -q --force-create upstream-main FETCH_HEAD
printf 'name: pinned\n' > .github/workflows/upstream.yml
git add -A
git commit -qm "chore: keep pinned upstream workflow files"
git push -q -u origin upstream-main

# upstream advances and also changes a workflow file
printf 'v2\n' >> "$tmp/seed/src.txt"
printf 'name: upstream-b\n' > "$tmp/seed/.github/workflows/upstream.yml"
git -C "$tmp/seed" commit -qam "upstream v2"
git -C "$tmp/seed" push -q origin main

export GITHUB_STEP_SUMMARY="$tmp/summary1"
bash "$here/mirror.sh" "$tmp/upstream.git" origin
grep -qx v2 <(git -C "$tmp/origin.git" show upstream-main:src.txt) ||
    fail "source changes were not mirrored"
grep -qx 'name: pinned' <(git -C "$tmp/origin.git" show upstream-main:.github/workflows/upstream.yml) ||
    fail "pinned workflow files were not kept"

# the same upstream state is a no-op
export GITHUB_STEP_SUMMARY="$tmp/summary2"
bash "$here/mirror.sh" "$tmp/upstream.git" origin
grep -qx 'The mirror already contains upstream main.' "$tmp/summary2" ||
    fail "repeat sync was not reported as a no-op"

# upstream advances again without touching workflow files
printf 'v3\n' >> "$tmp/seed/src.txt"
git -C "$tmp/seed" commit -qam "upstream v3"
git -C "$tmp/seed" push -q origin main
export GITHUB_STEP_SUMMARY="$tmp/summary3"
bash "$here/mirror.sh" "$tmp/upstream.git" origin
grep -qx v3 <(git -C "$tmp/origin.git" show upstream-main:src.txt) ||
    fail "source-only change was not mirrored"
grep -qx 'name: pinned' <(git -C "$tmp/origin.git" show upstream-main:.github/workflows/upstream.yml) ||
    fail "pinned workflow files were not kept after a source-only change"

echo "mirror sync tests passed"
