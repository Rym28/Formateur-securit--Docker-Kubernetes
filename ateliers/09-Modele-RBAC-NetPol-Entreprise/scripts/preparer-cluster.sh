#!/usr/bin/env bash
# ==============================================================================
# Atelier 09 — Transforme le cluster de lab en cluster partagé (SANS sudo)
#   bash ~/formation/ateliers/09-Modele-RBAC-NetPol-Entreprise/scripts/preparer-cluster.sh
#
# Crée  : campus-prod et campus-recette (le Campus de départ dans chacun),
#         monitoring (un pod « prometheus » factice), personas (identités de test),
#         et les ServiceAccounts des personas, SANS AUCUN DROIT : à vous de jouer.
# Ne crée ni Role, ni binding, ni NetworkPolicy, ni label PSA.
# Relançable sans risque : les objets existants sont seulement remis à jour.
# ==============================================================================
set -euo pipefail

export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPART="$ICI/../../commun/campus-depart.yaml"

etape() { printf '\n== %s\n' "$1"; }
bon()   { printf '  \e[32m✔\e[0m %s\n' "$1"; }
stop()  { printf '  \e[31m✘\e[0m %s\n' "$1" >&2; exit 1; }

etape "1/4 Vérifications"
[ -f "$DEPART" ] || stop "fichier introuvable : $DEPART"
kubectl get nodes >/dev/null 2>&1 || stop "le cluster ne répond pas (kubectl get nodes)"
bon "le cluster répond"
if kubectl get namespace campus >/dev/null 2>&1; then
  echo "  Suppression du namespace campus des ateliers précédents (libère de la mémoire)…"
  kubectl delete namespace campus --timeout=120s >/dev/null
fi
bon "namespace campus absent"

etape "2/4 Le Campus en recette et en production"
for ns in campus-recette campus-prod; do
  # Le même fichier de départ, adapté à chaque environnement :
  #   - namespace campus       → $ns (et nom du Namespace et de l'Ingress)
  #   - NodePort               → ClusterIP : deux NodePorts identiques entreraient en conflit
  #   - Ingress sans nom d'hôte → un nom par environnement
  sed -e "s/namespace: campus\$/namespace: ${ns}/" \
      -e "s/^  name: campus\$/  name: ${ns}/" \
      -e 's/^  type: NodePort.*$/  type: ClusterIP/' \
      -e '/^ *nodePort: /d' \
      -e "s/^    - http:\$/    - host: ${ns}.horizon.test\n      http:/" \
      "$DEPART" | kubectl apply -f - >/dev/null
  bon "$ns : déploiement demandé"
done

etape "3/4 Monitoring et identités des personas"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
---
apiVersion: v1
kind: Namespace
metadata:
  name: personas
---
# Les humains : en production, des utilisateurs ou des groupes (certificat, OIDC)
apiVersion: v1
kind: ServiceAccount
metadata: { name: developpeur, namespace: personas }
automountServiceAccountToken: false
---
apiVersion: v1
kind: ServiceAccount
metadata: { name: astreinte, namespace: personas }
automountServiceAccountToken: false
---
apiVersion: v1
kind: ServiceAccount
metadata: { name: auditeur, namespace: personas }
automountServiceAccountToken: false
---
# Les programmes : un runner par environnement, et Prometheus
apiVersion: v1
kind: ServiceAccount
metadata: { name: runner-bitbucket, namespace: campus-recette }
automountServiceAccountToken: false
---
apiVersion: v1
kind: ServiceAccount
metadata: { name: runner-bitbucket, namespace: campus-prod }
automountServiceAccountToken: false
---
apiVersion: v1
kind: ServiceAccount
metadata: { name: prometheus, namespace: monitoring }
automountServiceAccountToken: false
---
# Pod factice : il a l'identité et les labels de Prometheus, et sert de point de
# départ aux tests réseau (le vrai Prometheus est installé à l'atelier 11)
apiVersion: apps/v1
kind: Deployment
metadata:
  name: prometheus
  namespace: monitoring
  labels: { app.kubernetes.io/name: prometheus }
spec:
  replicas: 1
  selector:
    matchLabels: { app.kubernetes.io/name: prometheus }
  template:
    metadata:
      labels: { app.kubernetes.io/name: prometheus }
    spec:
      serviceAccountName: prometheus
      automountServiceAccountToken: false
      terminationGracePeriodSeconds: 1
      securityContext:
        runAsNonRoot: true
        runAsUser: 65534
        runAsGroup: 65534
        seccompProfile: { type: RuntimeDefault }
      containers:
        - name: prometheus
          image: busybox:1.36.1
          command: ["sleep", "infinity"]
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities: { drop: ["ALL"] }
          resources:
            requests: { cpu: 10m, memory: 16Mi }
            limits: { cpu: 100m, memory: 32Mi }
YAML
bon "namespaces monitoring et personas, 6 ServiceAccounts, pod prometheus factice"

etape "4/4 Attente des pods (2 à 3 minutes : deux backends Java démarrent)"
for ns in campus-recette campus-prod monitoring; do
  kubectl -n "$ns" wait deploy --all --for=condition=Available --timeout=300s >/dev/null \
    || stop "$ns n'est pas prêt : kubectl -n $ns get pods, puis relancez ce script"
  bon "$ns : prêt"
done

printf '\nCluster partagé prêt. Aucun droit, aucun cloisonnement : à vous de proposer le modèle.\n'
