#!/usr/bin/env bash
# =============================================================================
# Atelier 06 : afficher l'identité contenue dans votre kubeconfig d'administration
#     bash scripts/voir-identite-admin.sh
# Le kubeconfig contient un certificat (encodé en base64). Le script :
#   1. extrait ce certificat du kubeconfig ;
#   2. le décode ;
#   3. affiche son titulaire (subject) et sa date de fin (notAfter).
# =============================================================================
set -euo pipefail

kubectl config view --raw -o jsonpath='{.users[0].user.client-certificate-data}' \
  | base64 -d \
  | openssl x509 -noout -subject -enddate
