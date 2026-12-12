#!/usr/bin/env bash
# Atelier 10 — Envoie une requête LogQL à Loki et affiche les lignes trouvées.
# Usage : bash scripts/requete-loki.sh '<requête LogQL>' [nombre de lignes, 5 par défaut]
# Exemple : bash scripts/requete-loki.sh '{namespace="campus", pod="generateur"} |= "suspecte"'
# Prérequis : le port-forward vers Loki est lancé (port 3100 sur lab).
set -euo pipefail

REQUETE="${1:?usage: $0 '<requête LogQL>' [nombre de lignes]}"
LIMITE="${2:-5}"

# query_range cherche sur la dernière heure (valeur par défaut de Loki).
# direction=forward : du plus ancien au plus récent.
# jq garde le texte des lignes ; cut les coupe à 160 caractères pour rester lisible.
curl -sG http://localhost:3100/loki/api/v1/query_range \
  --data-urlencode "query=${REQUETE}" \
  --data-urlencode "limit=${LIMITE}" \
  --data-urlencode "direction=forward" \
  | jq -r '.data.result[].values[][1]' \
  | cut -c1-160
