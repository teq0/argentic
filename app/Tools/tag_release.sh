#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 || ! "$1" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Usage: mise run tag-release -- vMAJOR.MINOR.PATCH, for example v0.1.0" >&2
    exit 2
fi

tag="$1"
notes_path="changes/$tag"
if [[ -n "$(git status --porcelain -- app/Tools/release_notes.py "$notes_path")" ]]; then
    echo "Commit the release notes generator and $notes_path before tagging." >&2
    exit 1
fi
if ! git ls-files --error-unmatch -- app/Tools/release_notes.py "$notes_path/*.md" > /dev/null 2>&1; then
    echo "Commit release-note fragments in $notes_path before tagging; see docs/RELEASING.md." >&2
    exit 1
fi
if ! python3 -I app/Tools/release_notes.py "$tag" > /dev/null; then
    echo "Fix the release notes before tagging; see docs/RELEASING.md." >&2
    exit 1
fi
git tag -a "$tag" -m "Argentic $tag"
if ! git push origin "refs/tags/$tag:refs/tags/$tag"; then
    echo "Push failed; local tag $tag still exists. Push it again or remove it before retrying." >&2
    exit 1
fi
