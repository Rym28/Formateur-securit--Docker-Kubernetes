#!/usr/bin/env bash
# =============================================================================
# Atelier 06 : lancer kubectl « en tant que » développeur dev-lecteur
#     bash scripts/kubectl-dev.sh get pods -n campus
# Le script :
#   1. crée un jeton de 2 heures pour le compte dev-lecteur ;
#   2. récupère l'adresse de l'API et son certificat d'autorité ;
#   3. lance kubectl SANS votre kubeconfig d'administrateur (--kubeconfig=/dev/null),
#      avec le seul jeton du développeur, et les arguments que vous avez donnés.
# Le fichier temporaire du certificat est supprimé à la fin.
# =============================================================================
set -uo pipefail

CA=$(mktemp)
trap 'rm -f "$CA"' EXIT

# 1. Un jeton de deux heures pour dev-lecteur
TOKEN=$(kubectl create token dev-lecteur -n campus --duration=2h)

# 2. L'adresse de l'API et son autorité de certification
SERVER=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
kubectl config view --raw --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > "$CA"

# 3. kubectl avec le seul jeton du développeur
kubectl --kubeconfig=/dev/null --server="$SERVER" --certificate-authority="$CA" --token="$TOKEN" "$@"
