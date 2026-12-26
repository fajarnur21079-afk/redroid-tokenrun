#!/bin/bash
# Bootstrap sekali jalan: buat repo, push workflow, set secret/variable,
# push image ke ghcr, set package public, trigger workflow.
# Butuh: env PAT (GitHub fine-grained/classic dengan repo+workflows+packages write)
#        env TSKEY (Tailscale auth key)
# Contoh: PAT=github_pat_xxx TSKEY=tskey-auth-xxx ./bootstrap.sh
set -euo pipefail
cd "$(dirname "$0")"

: "${PAT:?export PAT=... dulu}"
: "${TSKEY:?export TSKEY=... dulu}"

REPO_NAME="${REPO_NAME:-redroid-tokenrun}"
IMAGE_NAME="redroid-gapps-16"
API="https://api.github.com"

say() { printf '\n== %s\n' "$*"; }

say "1. Verifikasi PAT"
LOGIN=$(curl -sf -H "Authorization: Bearer $PAT" "$API/user" | python3 -c 'import json,sys;print(json.load(sys.stdin)["login"])') || { echo "PAT INVALID"; exit 1; }
echo "login: $LOGIN"
GH="https://github.com/$LOGIN/$REPO_NAME"

say "2. Buat repo (public; ubah ke private sendiri jika mau)"
code=$(curl -s -o /tmp/repo_create.json -w '%{http_code}' -X POST -H "Authorization: Bearer $PAT" \
  -H 'Accept: application/vnd.github+json' "$API/user/repos" \
  -d "{\"name\":\"$REPO_NAME\",\"private\":false,\"has_issues\":true,\"has_projects\":false,\"has_wiki\":false}")
if [ "$code" = "201" ]; then echo "repo dibuat: $GH"; elif grep -q 'already exists' /tmp/repo_create.json; then echo "repo sudah ada"; else cat /tmp/repo_create.json; exit 1; fi

say "3. Push workflow"
git init -q 2>/dev/null || true
git config user.name "$LOGIN"
git config user.email "$LOGIN@users.noreply.github.com"
git checkout -q -b main 2>/dev/null || true
git add -A
git commit -qm "redroid-tokenrun workflow" || true
git remote remove origin 2>/dev/null || true
git remote add origin "https://x-access-token:$PAT@github.com/$LOGIN/$REPO_NAME.git"
git push -q -u origin main --force

say "4. Set secret TAILSCALE_AUTHKEY"
python3 - "$PAT" "$LOGIN" "$REPO_NAME" "$TSKEY" <<'PY'
import base64, json, sys, urllib.request
pat, login, repo, tskey = sys.argv[1:5]
api = "https://api.github.com"

def req(url, data=None, method="GET"):
    r = urllib.request.Request(url, method=method)
    r.add_header("Authorization", "Bearer " + pat)
    r.add_header("Accept", "application/vnd.github+json")
    if data is not None:
        r.add_header("Content-Type", "application/json")
        data = json.dumps(data).encode()
    with urllib.request.urlopen(r, data) as resp:
        body = resp.read()
        return json.loads(body) if body else {}

try:
    from nacl import encoding, public as nacl_pub
except ImportError:
    print("pynacl belum terpasang (apt-get install -y python3-nacl)")
    sys.exit(1)

key = req(f"{api}/repos/{login}/{repo}/actions/secrets/public-key")
pk = nacl_pub.PublicKey(key["key"].encode(), encoding.Base64Encoder())
sealed = nacl_pub.SealedBox(pk).encrypt(tskey.encode())
enc = base64.b64encode(sealed).decode()
req(f"{api}/repos/{login}/{repo}/actions/secrets/TAILSCALE_AUTHKEY",
    {"encrypted_value": enc, "key_id": key["key_id"]}, "PUT")
print("secret tersimpan")
PY

say "5. Set variable REDROID_IMAGE"
curl -s -X POST -H "Authorization: Bearer $PAT" -H 'Accept: application/vnd.github+json' \
  "$API/repos/$LOGIN/$REPO_NAME/actions/variables" \
  -d "{\"name\":\"REDROID_IMAGE\",\"value\":\"ghcr.io/$LOGIN/$IMAGE_NAME:latest\"}" >/dev/null || \
curl -s -X PATCH -H "Authorization: Bearer $PAT" -H 'Accept: application/vnd.github+json' \
  "$API/repos/$LOGIN/$REPO_NAME/actions/variables/REDROID_IMAGE" \
  -d "{\"name\":\"REDROID_IMAGE\",\"value\":\"ghcr.io/$LOGIN/$IMAGE_NAME:latest\"}" >/dev/null
echo "variable di-set: ghcr.io/$LOGIN/$IMAGE_NAME:latest"

say "6. Push image redroid-gapps:16 ke GHCR"
if docker image inspect redroid-gapps:16 >/dev/null 2>&1; then
  echo "$PAT" | docker login ghcr.io -u "$LOGIN" --password-stdin
  docker tag redroid-gapps:16 "ghcr.io/$LOGIN/$IMAGE_NAME:latest"
  docker push "ghcr.io/$LOGIN/$IMAGE_NAME:latest"
else
  echo "image redroid-gapps:16 tidak ada di host ini — lewati push"
fi

say "7. Jadikan package public (agar runner bisa pull tanpa login)"
curl -s -X PATCH -H "Authorization: Bearer $PAT" -H 'Accept: application/vnd.github+json' \
  "$API/user/packages/container/$IMAGE_NAME" -d '{"visibility":"public"}' | head -c 200; echo

say "8. Trigger workflow pertama"
curl -s -X POST -H "Authorization: Bearer $PAT" -H 'Accept: application/vnd.github+json' \
  "$API/repos/$LOGIN/$REPO_NAME/actions/workflows/redroid.yml/dispatches" \
  -d '{"ref":"main","inputs":{"duration_minutes":"330","install_apps":"tokenrun,whatsapp,solflare"}}' -w 'dispatch HTTP %{http_code}\n'

say "SELESAI"
echo "Repo : $GH"
echo "Runs : $GH/actions"
