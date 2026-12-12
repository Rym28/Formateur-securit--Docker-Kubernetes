#!/bin/bash
# ==============================================================================
# Atelier 09 : envoie le dossier courant à SonarQube (usine partagée de la session)
# Usage : bash analyse-sonar.sh <prenom>
#   - le jeton est lu dans la variable SONAR_TOKEN (saisie par « read -rs »),
#     il n'apparaît ni à l'écran, ni dans l'historique, ni dans un fichier ;
#   - l'analyse tourne dans un conteneur : rien à installer sur lab ;
#   - SonarQube analyse les manifests Kubernetes, le chart Helm, le Terraform
#     et les Dockerfile qu'il trouve (règles « IaC »).
# ==============================================================================
set -euo pipefail

PRENOM="${1:-}"
SONAR_URL="${SONAR_URL:-https://sonar.3-228-71-236.sslip.io}"

# Prénom en minuscules, sans accent ni espace : il sert de nom de projet
if ! [[ "$PRENOM" =~ ^[a-z0-9-]+$ ]]; then
  echo "Usage : bash analyse-sonar.sh <prenom>   (minuscules, sans accent)"
  exit 1
fi
# Retire les espaces et retours chariot qu'un copier-coller peut ajouter
SONAR_TOKEN="$(printf '%s' "${SONAR_TOKEN:-}" | tr -d '[:space:]')"
export SONAR_TOKEN
if [ -z "$SONAR_TOKEN" ]; then
  echo "Jeton absent : tapez d'abord « read -rs SONAR_TOKEN », collez le jeton, Entrée, puis « export SONAR_TOKEN »."
  exit 1
fi

echo "Analyse envoyée à ${SONAR_URL} (projet campus-iac-${PRENOM})…"
docker run --rm \
  -e SONAR_HOST_URL="$SONAR_URL" \
  -e SONAR_TOKEN \
  -v "$PWD:/usr/src" \
  sonarsource/sonar-scanner-cli:11 \
  -Dsonar.projectKey="campus-iac-${PRENOM}" \
  -Dsonar.projectName="Campus IaC - ${PRENOM}" \
  -Dsonar.sources=. \
  -Dsonar.exclusions="**/*.sh" \
  -Dsonar.qualitygate.wait=false \
  | grep -E "ANALYSIS SUCCESSFUL|EXECUTION (SUCCESS|FAILURE)|ERROR" || true

echo "Tableau de bord : ${SONAR_URL}/dashboard?id=campus-iac-${PRENOM}"
