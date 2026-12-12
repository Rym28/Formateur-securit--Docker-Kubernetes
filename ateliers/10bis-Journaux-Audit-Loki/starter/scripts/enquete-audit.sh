#!/usr/bin/env bash
# Atelier 10 — Enquête dans le journal d'audit de l'API server de k3s.
# Usage : sudo bash scripts/enquete-audit.sh secrets         (qui a touché aux Secrets du Campus ?)
#         sudo bash scripts/enquete-audit.sh porte-derobee   (qui a créé puis supprimé le binding ?)
# Heures en UTC.
set -euo pipefail

AUDIT=/var/lib/rancher/k3s/server/logs/audit.log

case "${1:-}" in
  secrets)
    # Accès aux Secrets du namespace campus, sauf ceux du nœud (il les lit pour démarrer les pods).
    # Une ligne par accès : heure, compte, verbe, code HTTP, adresse d'origine. Les 4 derniers.
    jq -c 'select(.objectRef.resource=="secrets" and .objectRef.namespace=="campus")
      | select(.user.username | startswith("system:node") | not)
      | {quand: .requestReceivedTimestamp[11:19], qui: .user.username, verbe: .verb, code: .responseStatus.code, depuis: .sourceIPs[0]}' \
      "$AUDIT" | tail -4
    ;;
  porte-derobee)
    # Création et suppression du ClusterRoleBinding « porte-derobee » : quand, qui, au profit de qui.
    jq -c 'select(.objectRef.name=="porte-derobee")
      | {quand: .requestReceivedTimestamp[11:19], qui: .user.username, verbe: .verb, pour: .requestObject.subjects}' \
      "$AUDIT"
    ;;
  *)
    echo "usage : sudo bash $0 secrets|porte-derobee" >&2
    exit 1
    ;;
esac
