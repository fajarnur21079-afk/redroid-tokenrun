#!/bin/bash
# Pantau run workflow terakhir + unduh log kalau gagal.
# Usage: PAT=xxx ./watch_run.sh [run_id]
set -euo pipefail
: "${PAT:?export PAT=... dulu}"
OWNER="fajarnur21079-afk"
REPO="redroid-tokenrun"
API="https://api.github.com"
GH() { curl -sf -H "Authorization: Bearer $PAT" -H 'Accept: application/vnd.github+json' "$@"; }

RUN_ID="${1:-}"
if [ -z "$RUN_ID" ]; then
  RUN_ID=$(GH "$API/repos/$OWNER/$REPO/actions/runs?per_page=1" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d["workflow_runs"][0]["id"] if d["workflow_runs"] else "")')
fi
[ -z "$RUN_ID" ] && { echo "belum ada run"; exit 1; }
echo "RUN_ID=$RUN_ID"

for i in $(seq 1 40); do
  INFO=$(GH "$API/repos/$OWNER/$REPO/actions/runs/$RUN_ID")
  read -r STATUS CONC URL <<<"$(echo "$INFO" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d["status"], d.get("conclusion") or "-", d["html_url"])')"
  echo "[$i] status=$STATUS conclusion=$CONC"
  echo "    $URL"
  if [ "$STATUS" = "completed" ]; then break; fi
  sleep 20
done

echo "== jobs =="
GH "$API/repos/$OWNER/$REPO/actions/runs/$RUN_ID/jobs" | python3 -c '
import json,sys
d=json.load(sys.stdin)
for j in d["jobs"]:
    print(f"{j[\"name\"]}: {j[\"status\"]} / {j.get(\"conclusion\")}")
    for s in j["steps"]:
        mark = "OK " if s.get("conclusion")=="success" else ("!! " if s.get("conclusion") else ".. ")
        print(f"   {mark}{s[\"name\"]} -> {s.get(\"conclusion\")}")
'
echo "== unduh log (semua job) =="
mkdir -p /tmp/gha-logs && rm -rf /tmp/gha-logs/*
GH "$API/repos/$OWNER/$REPO/actions/runs/$RUN_ID/logs" -L -o /tmp/gha-logs/logs.zip || true
ls -l /tmp/gha-logs/logs.zip 2>/dev/null && cd /tmp/gha-logs && unzip -qo logs.zip && ls | head -20
