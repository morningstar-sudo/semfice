#!/usr/bin/env bash
# Wait for the CI run of HEAD and print failing logs.
sha=$(git rev-parse HEAD)
id=
for _ in $(seq 1 40); do
  id=$(gh run list --limit 10 --json databaseId,headSha -q ".[] | select(.headSha==\"$sha\") | .databaseId" | head -1)
  [ -n "$id" ] && break
  read -r -t 3 <> <(:)
done
[ -n "$id" ] || { echo "no run for $sha"; exit 1; }
if gh run watch "$id" --exit-status >/dev/null 2>&1; then
  echo "CI PASS $id"
else
  echo "CI FAIL $id"
  gh run view "$id" --log-failed | tail -60
  exit 1
fi
