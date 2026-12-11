#!/bin/bash
# ==============================================================================
# Installation d'Argo CD pour l'Atelier 06 (lancé par create-cluster.sh,
# sur k8s-control, une fois le cluster prêt). Relançable : sauté s'il est déjà là.
# ==============================================================================
set -euo pipefail
VERSION=v3.6.1

if kubectl get deployment argocd-server -n argocd >/dev/null 2>&1; then
  echo "   Argo CD deja installe."
  exit 0
fi

echo "==> [1/4] Namespace argocd"
kubectl create namespace argocd

echo "==> [2/4] Argo CD ${VERSION} (--server-side : certaines définitions sont trop grosses pour un apply classique)"
kubectl apply -n argocd --server-side -f "https://raw.githubusercontent.com/argoproj/argo-cd/${VERSION}/manifests/install.yaml"

echo "==> [3/4] Service argocd-server en NodePort, HTTPS sur 30443"
kubectl patch svc argocd-server -n argocd -p '{"spec":{"type":"NodePort","ports":[{"name":"https","port":443,"nodePort":30443}]}}'

echo "==> [4/4] Attente des Deployments d'Argo CD"
kubectl wait deployment --all -n argocd --for=condition=Available --timeout=600s
echo "Argo CD pret : https://<IP d'un noeud>:30443"
