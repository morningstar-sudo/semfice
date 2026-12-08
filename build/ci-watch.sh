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
until [ "$(gh run view "$id" --json status -q .status 2>/dev/null)" = completed ]; do read -r -t 10 <> <(:); done
if [ "$(gh run view "$id" --json conclusion -q .conclusion)" = success ]; then
  echo "CI PASS $id"
else
  echo "CI FAIL $id"
  gh run view "$id" --log-failed | tail -60
  exit 1
fi
