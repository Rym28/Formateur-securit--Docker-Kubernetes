#!/usr/bin/env bash
# =============================================================================
# Atelier 05 : compter les failles graves d'une image
#     bash compter-failles.sh <image>
# Affiche deux nombres : les failles HIGH et CRITICAL qui ont un correctif,
#   - dans le SYSTÈME de l'image (paquets Alpine, Debian…)  : ligne « os »
#   - dans les BIBLIOTHÈQUES de l'application (JAR Java…)    : ligne « library »
# =============================================================================
set -uo pipefail
IMAGE="${1:?usage : bash compter-failles.sh <image>}"

for type in os library; do
  echo -n "$IMAGE $type : "
  # Trivy rend un rapport JSON ; jq compte les failles qu'il contient
  trivy image -q --scanners vuln --pkg-types "$type" --severity HIGH,CRITICAL --ignore-unfixed --format json "$IMAGE" \
    | jq '[.Results[]?.Vulnerabilities // [] | length] | add // 0'
done
