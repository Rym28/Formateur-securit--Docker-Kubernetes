#!/usr/bin/env bash
# Atelier 10 — Attend que Loki soit prêt à répondre (environ une minute après son installation).
# Usage : bash scripts/attendre-loki.sh
# Prérequis : le port-forward vers Loki est lancé (port 3100 sur lab).

# Interroge /ready toutes les 3 secondes, jusqu'à lire « ready »
until curl -s localhost:3100/ready | grep -q ready; do
  sleep 3
done
echo "Loki est prêt."
