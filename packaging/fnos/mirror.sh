#!/bin/bash
set -euo pipefail

upstream_url=${1:-https://github.com/OpenListTeam/OpenList.git}
origin_remote=${2:-origin}

summary() {
    if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
        printf '%s\n' "$1" >> "$GITHUB_STEP_SUMMARY"
    fi
}

git fetch --no-tags "$upstream_url" refs/heads/main

if git merge-base --is-ancestor FETCH_HEAD "$origin_remote/upstream-main" 2>/dev/null; then
    summary "The mirror already contains upstream main."
    exit 0
fi

git rev-parse --verify "$origin_remote/upstream-main" >/dev/null ||
    { echo "::error::upstream-main is missing; recreate it with a token that may push workflow files."; exit 1; }

git switch --force-create upstream-main FETCH_HEAD

# The built-in token rejects ref updates that change workflow files, so the
# mirror keeps the workflow copies it already carries and syncs source only.
git checkout "$origin_remote/upstream-main" -- .github/workflows

if git diff --cached --quiet; then
    summary "Upstream workflow files are unchanged."
else
    git -c user.name='github-actions[bot]' \
        -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
        commit --quiet --message "chore: keep pinned upstream workflow files"
    summary "Upstream workflow files were pinned; source changes are mirrored."
fi

# The mirror is derived from upstream main and carries a fresh pinned-workflow
# commit each run, so its tip is not a descendant of the previous mirror tip.
# Force-with-lease still refuses the push if another run or a manual push moved
# the branch since checkout; the pinned workflow copies match the previous tip,
# so the pushed diff contains no workflow-file changes.
git push --no-follow-tags --force-with-lease "$origin_remote" HEAD:refs/heads/upstream-main
