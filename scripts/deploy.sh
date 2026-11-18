#!/usr/bin/env bash
# Deploys to one host (ARCHITECTURE.md 4.3): exports the Godot web build, builds the
# service, copies both to /opt/dsa-rpg on the host, installs the unit and Caddyfile,
# restarts, then plays one real battle through the public URL.
#
#   scripts/deploy.sh <ssh host> <public url>      e.g. scripts/deploy.sh vps https://game.example.org
#
# The host needs (once): a dsa-rpg user, /opt/dsa-rpg owned by the ssh user, a JDK 17 at
# /opt/dsa-rpg/jdk, node, bwrap, Caddy built with caddy-ratelimit, and sudo for systemctl.
# deploy/Caddyfile's host name must be the real one.
set -euo pipefail
cd "$(dirname "$0")/.."

HOST="${1:?usage: scripts/deploy.sh <ssh host> <public url>}"
URL="${2:?usage: scripts/deploy.sh <ssh host> <public url>}"
URL="${URL%/}"
GODOT="${GODOT:-$HOME/applications/godot/godot}"

if grep -q "game.example.org" deploy/Caddyfile; then
    echo "deploy/Caddyfile still names game.example.org; put the real host name in first"; exit 1
fi

echo "== building"
mkdir -p client/build/web
"$GODOT" --headless --path client --export-release Web build/web/index.html
(cd server && ./gradlew -q installDist)

echo "== copying to $HOST"
rsync -az --delete client/build/web/ "$HOST:/opt/dsa-rpg/web/"
rsync -az --delete server/build/install/server/ "$HOST:/opt/dsa-rpg/server/" \
    --exclude api --exclude runner
rsync -az --delete server/api/ "$HOST:/opt/dsa-rpg/server/api/"
rsync -az --delete server/runner/ "$HOST:/opt/dsa-rpg/server/runner/"
rsync -az deploy/ "$HOST:/opt/dsa-rpg/deploy/"

echo "== installing and restarting"
ssh "$HOST" 'set -e
    sudo -u dsa-rpg bwrap --unshare-all --ro-bind / / true \
        || { echo "bwrap --unshare-all does not work for dsa-rpg (ARCHITECTURE 4.3)"; exit 1; }
    sudo install -m 644 /opt/dsa-rpg/deploy/dsa-rpg.service /etc/systemd/system/dsa-rpg.service
    sudo install -m 644 /opt/dsa-rpg/deploy/Caddyfile /etc/caddy/Caddyfile
    sudo systemctl daemon-reload
    sudo systemctl enable --now dsa-rpg
    sudo systemctl restart dsa-rpg
    sudo systemctl reload caddy'

echo "== checking $URL"
for _ in $(seq 1 30); do
    if curl -fsS "$URL/api/health" | grep -q '"status":"ok"'; then break; fi
    sleep 1
done
curl -fsS "$URL/api/health"; echo
curl -fsSI "$URL/" | grep -qi "cross-origin-embedder-policy: require-corp" \
    || { echo "the page is missing COOP/COEP, so the web build cannot start threads"; exit 1; }
python3 scripts/load_test.py --url "$URL/api" --students 1 --decides 5
echo "deployed: $URL"
