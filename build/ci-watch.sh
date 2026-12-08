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
result=
for _ in $(seq 1 60); do
  # one request, so status and conclusion belong together; errors retry
  result=$(gh run view "$id" --json status,conclusion -q 'select(.status=="completed" and .conclusion!="") | .conclusion' 2>/dev/null)
  [ -n "$result" ] && break
  read -r -t 10 <> <(:)
done
if [ "$result" = success ]; then
  echo "CI PASS $id"
else
  echo "CI ${result:-TIMEOUT} $id"
  gh run view "$id" --log-failed | tail -60
  exit 1
fi
