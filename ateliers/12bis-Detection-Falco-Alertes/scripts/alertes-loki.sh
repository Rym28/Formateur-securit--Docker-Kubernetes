#!/usr/bin/env bash
# Atelier 12 — Affiche les 3 dernières alertes Falco « Critical » enregistrées dans Loki.
# Usage : bash alertes-loki.sh
# Lecture seule : ouvre un tunnel vers Loki, l'interroge, puis ferme le tunnel.
set -uo pipefail

# Ouvre un tunnel local vers le service Loki (port 3100), en arrière-plan
kubectl -n monitoring port-forward svc/loki 3100:3100 >/dev/null 2>&1 &
TUNNEL=$!
# Ferme le tunnel à la fin du script
trap 'kill "$TUNNEL" 2>/dev/null' EXIT

# Attend que Loki réponde (2 minutes au plus)
for essai in $(seq 1 40); do
  curl -s localhost:3100/ready | grep -q ready && break
  sleep 3
done

# Demande à Loki les alertes Falco (source syscall) de gravité Critical,
# puis n'affiche que le texte de chaque alerte (160 premiers caractères)
curl -sG http://localhost:3100/loki/api/v1/query_range \
  --data-urlencode 'query={source="syscall", priority="Critical"}' \
  --data-urlencode 'limit=3' \
  | jq -r '.data.result[].values[][1]' | cut -c1-160
