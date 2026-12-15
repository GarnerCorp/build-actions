#!/usr/bin/env bash
set -euo pipefail

IFS=. read -r old_major old_minor _ <<< "$OLD_VERSION"
IFS=. read -r new_major new_minor _ <<< "$VERSION"

if [ "$new_major" != "$old_major" ]; then
    echo "::error::Cannot request a higher version bump after a failed major bump push"
    exit 1
fi

if [ "$new_minor" != "$old_minor" ]; then
    release_directory=$MAJOR
else
    release_directory=$MINOR
fi

if [ -z "$release_directory" ]; then
    echo "::error::Configure the next higher version bump directory to record a release request"
    exit 1
fi

branch_ref=$(git symbolic-ref HEAD)
release_commit=$(git rev-parse HEAD)
release_commit_short=$(git rev-parse --short "$release_commit")
release_base=$(git rev-parse HEAD^)
git fetch origin "$branch_ref"
if ! git merge-base --is-ancestor "$release_base" FETCH_HEAD; then
    echo "::error::The remote branch no longer contains the attempted release's base commit"
    exit 1
fi

git switch --detach FETCH_HEAD

mkdir -p -- "$release_directory"
release_file="$release_directory/release.$release_commit_short"
printf 'Automated request for version bump\n\nbased on %s\n' "$release_commit" > "$release_file"
git add -- "$release_file"
if ! git diff --cached --quiet; then
    git commit -m "Request version bump"
    git push origin "HEAD:$branch_ref"
fi
