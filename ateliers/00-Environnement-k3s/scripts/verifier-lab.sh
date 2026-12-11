#!/usr/bin/env bash
# ==============================================================================
# Atelier 00 — Vérifier la machine de lab « lab » (SANS sudo)
#   bash ~/formation/ateliers/00-Environnement-k3s/scripts/verifier-lab.sh
#
# Affiche ✔ ou ✘ pour chaque outil (avec sa version), puis l'état du cluster k3s.
# Code de retour : 0 si tout est bon, 1 sinon.
# ==============================================================================
set -uo pipefail

export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export PATH="$HOME/.local/bin:$PATH"

VERT=$'\e[32m'; ROUGE=$'\e[31m'; RAZ=$'\e[0m'
ECHECS=0

bon()     { printf '  %s✔%s %-22s %s\n' "$VERT" "$RAZ" "$1" "$2"; }
mauvais() { printf '  %s✘%s %-22s %s\n' "$ROUGE" "$RAZ" "$1" "$2"; ECHECS=$((ECHECS + 1)); }

# outil <nom affiché> <commande testée> [commande de version…]
outil() {
  local nom="$1" cmd="$2"; shift 2
  if ! command -v "$cmd" >/dev/null 2>&1; then
    mauvais "$nom" "absent"
    return
  fi
  if [ "$#" -eq 0 ]; then
    bon "$nom" "présent ($(command -v "$cmd"))"
    return
  fi
  local sortie
  if sortie="$("$@" 2>&1 | head -1)" && [ -n "$sortie" ]; then
    bon "$nom" "$sortie"
  else
    mauvais "$nom" "présent mais ne répond pas : $sortie"
  fi
}

echo ""
echo "Machine : $(hostname)   Utilisateur : $(id -un)"
echo ""
echo "Outils"
outil "docker"          docker    docker --version
# Le démon répond-il SANS sudo ? (il faut être dans le groupe docker ET s'être reconnecté)
if docker info >/dev/null 2>&1; then
  bon "docker sans sudo" "le démon répond (groupe docker actif)"
else
  mauvais "docker sans sudo" "permission refusée : déconnectez-vous puis reconnectez-vous (exit, ssh lab)"
fi
outil "docker compose"  docker    docker compose version
outil "kubectl"         kubectl   kubectl version --client
outil "helm"            helm      helm version --short
outil "trivy"           trivy     trivy --version
outil "hadolint"        hadolint  hadolint --version
outil "kubesec"         kubesec   kubesec version
outil "checkov"         checkov   checkov --version
outil "yq"              yq        yq --version
outil "jq"              jq        jq --version
outil "sqlite3"         sqlite3   sqlite3 --version
outil "htpasswd"        htpasswd
outil "micro"           micro     micro --version
outil "git"             git       git --version
outil "curl"            curl      curl --version

echo ""
echo "Cluster k3s"
if [ -f "$KUBECONFIG" ]; then
  MODE="$(stat -c '%a' "$KUBECONFIG")"
  if [ "$MODE" = "600" ]; then
    bon "kubeconfig" "$KUBECONFIG (mode 600)"
  else
    mauvais "kubeconfig" "$KUBECONFIG en mode $MODE (600 attendu : chmod 600 $KUBECONFIG)"
  fi
else
  mauvais "kubeconfig" "$KUBECONFIG absent (relancez l'installation avec sudo)"
fi

if NOEUDS="$(kubectl get nodes --no-headers 2>/dev/null)" && [ -n "$NOEUDS" ]; then
  while read -r nom etat _ _ version; do
    if [ "$etat" = "Ready" ]; then
      bon "nœud $nom" "Ready ($version)"
    else
      mauvais "nœud $nom" "$etat"
    fi
  done <<< "$NOEUDS"
else
  mauvais "API du cluster" "kubectl ne joint pas le cluster (sudo systemctl status k3s)"
fi

if PODS="$(kubectl get pods -n kube-system --no-headers 2>/dev/null)" && [ -n "$PODS" ]; then
  TOTAL=$(echo "$PODS" | wc -l)
  # Les pods helm-install-* sont des Jobs : « Completed » est leur état normal
  KO="$(echo "$PODS" | awk '$3 != "Running" && $3 != "Completed" {print $1" ("$3")"}')"
  if [ -z "$KO" ]; then
    bon "pods kube-system" "$TOTAL pods Running ou Completed"
  else
    mauvais "pods kube-system" "pas encore prêts : $(echo "$KO" | tr '\n' ' ')"
  fi
else
  mauvais "pods kube-system" "aucun pod lisible"
fi

echo ""
if [ "$ECHECS" -eq 0 ]; then
  echo "${VERT}Tout est prêt.${RAZ}"
  exit 0
else
  echo "${ROUGE}${ECHECS} point(s) à corriger.${RAZ} Pods pas prêts : attendez une minute et relancez ce script."
  exit 1
fi
