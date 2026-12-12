#!/usr/bin/env bash
# ==============================================================================
# Atelier 07 — Teste si le pod « intrus » d'un namespace joint un Service du Campus
#   bash scripts/tester.sh <namespace-de-l-intrus> <service> <port>
#   exemple : bash scripts/tester.sh pirate campus-postgres 5432
#
# Affiche OUVERT si la connexion TCP réussit, fermé sinon (délai : 3 secondes).
# Le Service est cherché dans le namespace campus.
# ==============================================================================
set -u

NS="${1:?usage : bash scripts/tester.sh <namespace-de-l-intrus> <service> <port>}"
SVC="${2:?usage : bash scripts/tester.sh <namespace-de-l-intrus> <service> <port>}"
PORT="${3:?usage : bash scripts/tester.sh <namespace-de-l-intrus> <service> <port>}"

echo -n "intrus de $NS vers $SVC:$PORT : "

# nc -z : teste seulement l'ouverture du port ; les erreurs de nc sont masquées
if kubectl exec -n "$NS" intrus -- nc -z -w 3 "$SVC.campus.svc.cluster.local" "$PORT" 2>/dev/null; then
  echo OUVERT
else
  echo fermé
fi
