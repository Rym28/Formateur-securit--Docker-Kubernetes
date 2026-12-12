#!/usr/bin/env bash
# ==============================================================================
# Atelier 08 — Auto-évaluation du modèle RBAC et réseau : 14 contrôles (SANS sudo)
#   bash ~/formation/ateliers/08bis-Modele-RBAC-NetPol-Gatekeeper/scripts/verifier-modele.sh
#
# Le script lit et teste ; il ne corrige rien. Il crée un pod de test
# « sonde-verif » dans campus-prod et campus-recette, puis le supprime.
# Code de retour : 0 si 14/14, 1 sinon.
# ==============================================================================
set -uo pipefail

export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
VERT=$'\e[32m'; ROUGE=$'\e[31m'; RAZ=$'\e[0m'
TOTAL=0; REUSSIS=0; DETAIL=""

PROD=campus-prod; REC=campus-recette
DEV=system:serviceaccount:personas:developpeur
OPS=system:serviceaccount:personas:astreinte
AUD=system:serviceaccount:personas:auditeur
PROM=system:serviceaccount:monitoring:prometheus
RUN_REC=system:serviceaccount:$REC:runner-bitbucket
RUN_PROD=system:serviceaccount:$PROD:runner-bitbucket

# --- Outils -------------------------------------------------------------------
rate() { DETAIL="${DETAIL}       → $1"$'\n'; }       # note la cause d'un échec

# conclure <intitulé> : ✔ si aucune cause d'échec n'a été notée, sinon ✘ et les causes
conclure() {
  TOTAL=$((TOTAL + 1))
  if [ -z "$DETAIL" ]; then
    REUSSIS=$((REUSSIS + 1)); printf '  %s✔%s %2d. %s\n' "$VERT" "$RAZ" "$TOTAL" "$1"
  else
    printf '  %s✘%s %2d. %s\n%s' "$ROUGE" "$RAZ" "$TOTAL" "$1" "$DETAIL"
  fi
  DETAIL=""
}

# reponse <identité> <verbe> <ressource> [options] : première ligne de « can-i » (yes / no)
reponse() { local qui="$1"; shift; kubectl auth can-i "$@" --as="$qui" 2>/dev/null | head -n 1; }

# doit_pouvoir / ne_doit_pas <identité> <verbe> <ressource> [options]
doit_pouvoir() {
  case "$(reponse "$@")" in yes*) ;; *) rate "devrait être permis : ${1##*:} → ${*:2}" ;; esac
}
ne_doit_pas() {
  case "$(reponse "$@")" in
    no*)  ;;
    yes*) rate "devrait être refusé : ${1##*:} → ${*:2}" ;;
    *)    rate "test impossible : ${1##*:} → ${*:2}" ;;
  esac
}

ip_service() { kubectl -n "$1" get svc "$2" -o jsonpath='{.spec.clusterIP}' 2>/dev/null; }

# port_depuis_backend <namespace> <hôte> <port> : affiche OUVERT, FERME, ou rien si le test échoue
port_depuis_backend() {
  kubectl -n "$1" exec deploy/campus-backend -- bash -c \
    "if timeout 3 bash -c '</dev/tcp/$2/$3' 2>/dev/null; then echo OUVERT; else echo FERME; fi" 2>/dev/null
}

supprimer_sondes() {
  for ns in "$PROD" "$REC"; do
    kubectl -n "$ns" delete pod sonde-verif --ignore-not-found --wait=false >/dev/null 2>&1
  done
}
trap supprimer_sondes EXIT

# lancer_sonde <namespace> : un pod SANS label du Campus, conforme au profil PSA restricted
lancer_sonde() {
  kubectl -n "$1" delete pod sonde-verif --ignore-not-found --timeout=30s >/dev/null 2>&1
  kubectl -n "$1" apply -f - >/dev/null 2>&1 <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: sonde-verif
  labels: { role: sonde }
spec:
  automountServiceAccountToken: false
  terminationGracePeriodSeconds: 1
  securityContext:
    runAsNonRoot: true
    runAsUser: 70
    runAsGroup: 70
    seccompProfile: { type: RuntimeDefault }
  containers:
    - name: sonde
      image: postgres:16-alpine
      command: ["sleep", "300"]
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities: { drop: ["ALL"] }
      resources:
        requests: { cpu: 10m, memory: 16Mi }
        limits: { cpu: 100m, memory: 64Mi }
YAML
  kubectl -n "$1" wait pod/sonde-verif --for=condition=Ready --timeout=60s >/dev/null 2>&1
}

# --- Préalables ---------------------------------------------------------------
for ns in "$PROD" "$REC" monitoring personas; do
  if ! kubectl get namespace "$ns" >/dev/null 2>&1; then
    echo "Namespace $ns absent : lancez d'abord scripts/preparer-cluster.sh"; exit 1
  fi
done

# --- RBAC ---------------------------------------------------------------------
printf '\nRBAC : qui a le droit de faire quoi\n'

doit_pouvoir "$DEV" create deployments.apps -n "$REC"
doit_pouvoir "$DEV" delete pods -n "$REC"
doit_pouvoir "$DEV" update secrets -n "$REC"
conclure "Développeur : travaille librement en recette"

doit_pouvoir "$DEV" list pods -n "$PROD"
doit_pouvoir "$DEV" get pods --subresource=log -n "$PROD"
ne_doit_pas  "$DEV" get secrets/campus-postgres-secret -n "$PROD"
ne_doit_pas  "$DEV" patch deployments.apps/campus-backend -n "$PROD"
ne_doit_pas  "$DEV" create pods --subresource=exec -n "$PROD"
conclure "Développeur : lecture et logs en production, sans Secrets ni modification"

doit_pouvoir "$OPS" list pods -n "$PROD"
doit_pouvoir "$OPS" patch deployments.apps/campus-backend -n "$PROD"
ne_doit_pas  "$OPS" create pods --subresource=exec -n "$PROD"
ne_doit_pas  "$OPS" get pods --subresource=exec -n "$PROD"
ne_doit_pas  "$OPS" get secrets/campus-postgres-secret -n "$PROD"
conclure "Astreinte : redémarre un Deployment de production, sans exec ni Secrets"

doit_pouvoir "$RUN_REC"  patch  deployments.apps/campus-backend -n "$REC"
doit_pouvoir "$RUN_REC"  update deployments.apps/campus-backend -n "$REC"
doit_pouvoir "$RUN_PROD" patch  deployments.apps/campus-backend -n "$PROD"
ne_doit_pas  "$RUN_REC"  patch  deployments.apps/campus-backend -n "$PROD"
ne_doit_pas  "$RUN_PROD" patch  deployments.apps/campus-backend -n "$REC"
conclure "Runners Bitbucket : chacun déploie dans son namespace, et nulle part ailleurs"

for couple in "$RUN_REC $REC" "$RUN_PROD $PROD"; do
  read -r qui ns <<<"$couple"
  ne_doit_pas "$qui" get secrets/campus-postgres-secret -n "$ns"
  ne_doit_pas "$qui" list secrets -n "$ns"
  ne_doit_pas "$qui" create pods --subresource=exec -n "$ns"
  ne_doit_pas "$qui" create rolebindings.rbac.authorization.k8s.io -n "$ns"
done
conclure "Runners Bitbucket : ni Secrets, ni exec, ni attribution de droits"

doit_pouvoir "$AUD" list pods -A
doit_pouvoir "$AUD" list namespaces
doit_pouvoir "$AUD" list nodes
doit_pouvoir "$AUD" list clusterrolebindings.rbac.authorization.k8s.io
ne_doit_pas  "$AUD" get secrets -A
ne_doit_pas  "$AUD" delete pods -A
conclure "Auditeur : lit tout le cluster, sauf les Secrets, et ne modifie rien"

for ns in "$PROD" "$REC"; do
  for r in pods services endpoints; do doit_pouvoir "$PROM" watch "$r" -n "$ns"; done
  ne_doit_pas "$PROM" get secrets/campus-postgres-secret -n "$ns"
done
conclure "Prometheus : découvre pods, services et endpoints, sans Secrets"

# --- Pod Security Admission ---------------------------------------------------
printf '\nPod Security Admission\n'
for ns in "$PROD" "$REC" monitoring; do
  niveau="$(kubectl get ns "$ns" -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}')"
  case "$niveau" in
    baseline|restricted) ;;
    *) rate "$ns : enforce vaut « ${niveau:-absent} » (attendu : baseline ou restricted)" ;;
  esac
done
conclure "Les trois namespaces imposent un profil PSA (baseline ou restricted)"

# --- Réseau -------------------------------------------------------------------
printf '\nRéseau : qui parle à qui (compter 30 à 60 secondes)\n'

NOEUD="$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')"
for ns in "$PROD" "$REC"; do
  code="$(curl -s -o /dev/null -m 5 -w '%{http_code}' -H "Host: $ns.horizon.test" "http://$NOEUD/" || true)"
  [ "$code" = 200 ] || rate "$ns : Traefik → frontend répond HTTP $code (attendu : 200)"
done
conclure "Traefik → frontend : ouvert"

for ns in "$PROD" "$REC"; do
  r="$(kubectl -n "$ns" exec deploy/campus-frontend -- wget -q -T 3 -O- http://campus-backend:8080/actuator/health/readiness 2>/dev/null)"
  case "$r" in *UP*) ;; *) rate "$ns : frontend → backend:8080 ne passe pas (DNS ? entrée ? sortie ?)" ;; esac
done
conclure "frontend → backend:8080 : ouvert (DNS compris)"

for ns in "$PROD" "$REC"; do
  [ "$(port_depuis_backend "$ns" campus-postgres 5432)" = OUVERT ] \
    || rate "$ns : backend → postgres:5432 ne passe pas (DNS ? entrée ? sortie ?)"
done
conclure "backend → postgres:5432 : ouvert (DNS compris)"

for ns in "$PROD" "$REC"; do
  ip="$(ip_service "$ns" campus-postgres)"
  if ! lancer_sonde "$ns"; then
    rate "$ns : le pod sonde-verif ne démarre pas (kubectl -n $ns describe pod sonde-verif)"; continue
  fi
  # pg_isready : 0 = la base répond, 2 = aucune réponse (bloqué)
  r="$(kubectl -n "$ns" exec sonde-verif -- sh -c "pg_isready -q -t 3 -h $ip -p 5432; echo code=\$?" 2>/dev/null)"
  case "$r" in
    *code=2*) ;;
    *code=0*) rate "$ns : un pod quelconque joint postgres:5432" ;;
    *)        rate "$ns : test impossible depuis sonde-verif" ;;
  esac
done
conclure "Pod quelconque du namespace → postgres:5432 : bloqué (refus par défaut)"

for sens in "$REC $PROD" "$PROD $REC"; do
  read -r de vers <<<"$sens"
  for cible in "campus-backend 8080" "campus-postgres 5432"; do
    read -r svc port <<<"$cible"
    case "$(port_depuis_backend "$de" "$(ip_service "$vers" "$svc")" "$port")" in
      FERME)  ;;
      OUVERT) rate "$de → $vers : $svc:$port est joignable" ;;
      *)      rate "$de → $vers : test impossible" ;;
    esac
  done
done
conclure "recette ↔ production : bloqué dans les deux sens"

for ns in "$PROD" "$REC"; do
  n="$(kubectl -n monitoring exec deploy/prometheus -- wget -q -T 3 -O- "http://campus-backend.$ns.svc.cluster.local:8080/actuator/prometheus" 2>/dev/null | grep -c '^jvm_')"
  [ "${n:-0}" -gt 0 ] || rate "monitoring → $ns : les métriques du backend ne sont pas lisibles"
done
conclure "monitoring → backend:8080 (métriques) : ouvert"

# --- Bilan --------------------------------------------------------------------
printf '\nScore : %d/%d\n' "$REUSSIS" "$TOTAL"
[ "$REUSSIS" -eq "$TOTAL" ]
