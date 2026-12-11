#!/usr/bin/env bash
# ==============================================================================
# Atelier 00 — Compléter l'outillage DevOps de bootstrap (formation MG7080)
#
# À lancer sur bootstrap, en utilisateur ubuntu (sudo sans mot de passe) :
#   curl -fsSL https://raw.githubusercontent.com/Rym28/devops-mettre-en-oeuvre-une-usine-logicielle-open-source/main/labs/00-Installation-Cluster-CloudShell/scripts/outils-devops.sh | bash
#
# Installe : OpenTofu, Ansible, jq, micro (éditeur), Trivy, Cosign, k6, CLI Argo CD
# (en plus de Docker, kubectl, Helm, Terraform et AWS CLI installés par le lanceur).
# Remplace le dépôt ~/formation (formation Kubernetes) par celui de cette formation,
# en conservant le cluster : l'ancien dépôt, qui contient l'état Terraform du cluster
# et ses scripts, est déplacé dans ~/cluster-k8s, et les commandes cluster-create,
# cluster-stop et cluster-destroy sont réorientées vers ce nouvel emplacement.
#
# Relançable : chaque outil déjà présent dans la bonne version est sauté.
# ==============================================================================
set -uo pipefail

TRIVY_VERSION="0.76.2"
COSIGN_VERSION="3.1.4"
K6_VERSION="1.8.3"
ARGOCD_VERSION="3.6.1"

# REPO_URL peut être surchargé (test, fork du dépôt) : REPO_URL=… bash outils-devops.sh
REPO_URL="${REPO_URL:-https://github.com/Rym28/devops-mettre-en-oeuvre-une-usine-logicielle-open-source.git}"
ANCIEN_REPO_URL="https://github.com/Rym28/Formation-Kubernetes---Doussou.git"
REPO_DIR="${HOME}/formation"
CLUSTER_DIR="${HOME}/cluster-k8s"

ECHECS=()
etape() { echo ""; echo "==> $*"; }
ok()    { echo "    OK : $*"; }
echec() { echo "    ÉCHEC : $*"; ECHECS+=("$1"); }

# Téléchargement depuis les publications GitHub officielles, avec reprise
telecharger() { curl -fsSL --retry 3 --retry-delay 2 "$1" -o "$2"; }
# Première ligne de la version d'un outil, ou « absent »
version() { if command -v "$1" >/dev/null; then shift; "$@" 2>/dev/null | head -1; else echo absent; fi; }

# Tout le travail est dans main(), appelée à la dernière ligne : avec « curl … | bash »,
# bash lit le script entier avant d'exécuter quoi que ce soit, et aucune commande
# ne peut avaler la suite du script sur l'entrée standard.
main() {
if [ "$(id -u)" -eq 0 ]; then
  echo "Lancez ce script en utilisateur ubuntu, pas en root (il utilise sudo)." >&2
  return 1
fi
if [ "$(dpkg --print-architecture)" != "amd64" ]; then
  echo "Architecture $(dpkg --print-architecture) non prise en charge (amd64 attendu)." >&2
  return 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export DEBIAN_FRONTEND=noninteractive

# ------------------------------------------------------------------------------
etape "1/7 Paquets Ubuntu : Ansible, jq, git, unzip, micro"
# ------------------------------------------------------------------------------
if sudo DEBIAN_FRONTEND=noninteractive apt-get update -q >/dev/null && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q ansible jq git unzip micro >/dev/null; then
  ok "$(ansible --version | head -1), $(jq --version)"
else
  echec "Ansible/jq" "apt-get install ansible jq a échoué"
fi
# micro : réglages de la formation (réécrits à chaque passage)
#   autoindent false : un texte collé (YAML) ne part pas en escalier
#   autoclose false  : micro n'ajoute pas tout seul ", ', ), ] ou }
#   tabsize 2 + tabstospaces : la touche Tab insère 2 espaces (YAML refuse les tabulations)
mkdir -p "$HOME/.config/micro"
cat > "$HOME/.config/micro/settings.json" <<'MICRO'
{
    "autoindent": false,
    "autoclose": false,
    "tabsize": 2,
    "tabstospaces": true
}
MICRO

# ------------------------------------------------------------------------------
etape "2/7 OpenTofu (dépôt APT officiel)"
# ------------------------------------------------------------------------------
if command -v tofu >/dev/null; then
  ok "déjà installé : $(tofu version | head -1)"
elif telecharger https://get.opentofu.org/install-opentofu.sh "$TMP/install-opentofu.sh" \
     && chmod +x "$TMP/install-opentofu.sh" \
     && sudo DEBIAN_FRONTEND=noninteractive "$TMP/install-opentofu.sh" --install-method deb >"$TMP/tofu.log" 2>&1; then
  ok "$(tofu version | head -1)"
else
  tail -5 "$TMP/tofu.log" 2>/dev/null
  echec "OpenTofu" "installation OpenTofu"
fi

# ------------------------------------------------------------------------------
etape "3/7 Trivy ${TRIVY_VERSION}"
# ------------------------------------------------------------------------------
if trivy --version 2>/dev/null | grep -q "Version: ${TRIVY_VERSION}$"; then
  ok "déjà installé"
elif telecharger "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_Linux-64bit.deb" "$TMP/trivy.deb" \
     && sudo DEBIAN_FRONTEND=noninteractive dpkg -i "$TMP/trivy.deb" >/dev/null; then
  ok "$(trivy --version | head -1)"
else
  echec "Trivy" "installation Trivy"
fi

# ------------------------------------------------------------------------------
etape "4/7 Cosign ${COSIGN_VERSION}"
# ------------------------------------------------------------------------------
if cosign version 2>/dev/null | grep -q "v${COSIGN_VERSION}$"; then
  ok "déjà installé"
elif telecharger "https://github.com/sigstore/cosign/releases/download/v${COSIGN_VERSION}/cosign_${COSIGN_VERSION}_amd64.deb" "$TMP/cosign.deb" \
     && sudo DEBIAN_FRONTEND=noninteractive dpkg -i "$TMP/cosign.deb" >/dev/null; then
  ok "$(cosign version 2>/dev/null | grep GitVersion)"
else
  echec "Cosign" "installation Cosign"
fi

# ------------------------------------------------------------------------------
etape "5/7 k6 ${K6_VERSION}"
# ------------------------------------------------------------------------------
if k6 version 2>/dev/null | grep -q "v${K6_VERSION}"; then
  ok "déjà installé"
elif telecharger "https://github.com/grafana/k6/releases/download/v${K6_VERSION}/k6-v${K6_VERSION}-linux-amd64.tar.gz" "$TMP/k6.tgz" \
     && tar -xzf "$TMP/k6.tgz" -C "$TMP" \
     && sudo install -m 0755 "$TMP/k6-v${K6_VERSION}-linux-amd64/k6" /usr/local/bin/k6; then
  ok "$(k6 version | head -1)"
else
  echec "k6" "installation k6"
fi

# ------------------------------------------------------------------------------
etape "6/7 CLI Argo CD ${ARGOCD_VERSION}"
# ------------------------------------------------------------------------------
if argocd version --client --short 2>/dev/null | grep -q "v${ARGOCD_VERSION}"; then
  ok "déjà installé"
elif telecharger "https://github.com/argoproj/argo-cd/releases/download/v${ARGOCD_VERSION}/argocd-linux-amd64" "$TMP/argocd" \
     && sudo install -m 0755 "$TMP/argocd" /usr/local/bin/argocd; then
  ok "$(argocd version --client --short 2>/dev/null)"
else
  echec "Argo CD" "installation du CLI Argo CD"
fi

# Docker sans sudo (Ateliers 02, 04, 08) : le lanceur ajoute déjà ubuntu au groupe docker ;
# on le vérifie, au cas où.
if command -v docker >/dev/null && ! id -nG "$USER" | grep -qw docker; then
  sudo usermod -aG docker "$USER" \
    && echo "    $USER ajouté au groupe docker : fermez puis rouvrez « ssh bootstrap » pour en profiter."
fi

# Docker 29 ajoute à chaque image une attestation de provenance (index OCI) que le registre
# GitLab de l'usine refuse au « docker push » (« blob unknown to registry », vu le 5 décembre 2026).
# Les ateliers 02 et 07 publient depuis bootstrap : on désactive ces attestations par défaut.
if ! grep -q '^BUILDX_NO_DEFAULT_ATTESTATIONS=' /etc/environment 2>/dev/null; then
  echo 'BUILDX_NO_DEFAULT_ATTESTATIONS=1' | sudo tee -a /etc/environment >/dev/null
fi
export BUILDX_NO_DEFAULT_ATTESTATIONS=1

# ------------------------------------------------------------------------------
etape "7/7 Dépôt de la formation dans ~/formation"
# ------------------------------------------------------------------------------
# Le cluster se crée DEPUIS l'ancien ~/formation (create-cluster.sh, Terraform) :
# tant que cette création tourne, on ne touche pas au dépôt.
if pgrep -f "create-cluster.sh|terraform (apply|init|plan|destroy)" >/dev/null 2>&1; then
  echec "Dépôt" "la création du cluster est encore en cours : attendez la ligne « Instance bootstrap prête », puis relancez ce script (les outils déjà installés seront sautés)"
else
# a) L'ancien dépôt (formation Kubernetes) garde l'état Terraform du cluster : on le déplace
if [ -d "${REPO_DIR}/.git" ] && [ "$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null)" = "$ANCIEN_REPO_URL" ]; then
  if [ -e "$CLUSTER_DIR" ]; then
    echec "Ancien dépôt" "${CLUSTER_DIR} existe déjà : déplacement de ${REPO_DIR} impossible, rien n'a été supprimé"
  else
    mv "$REPO_DIR" "$CLUSTER_DIR"
    ok "ancien dépôt (formation Kubernetes) déplacé dans ${CLUSTER_DIR} : le cluster et son état Terraform sont conservés"
  fi
fi
# b) Les commandes cluster-* pointent désormais sur ~/cluster-k8s
for c in cluster-create cluster-stop cluster-destroy; do
  if [ -f "/usr/local/bin/$c" ] && grep -q "${REPO_DIR}/labs/01-Installation-Cluster" "/usr/local/bin/$c"; then
    sudo sed -i "s#${REPO_DIR}/labs/01-Installation-Cluster#${CLUSTER_DIR}/labs/01-Installation-Cluster#g" "/usr/local/bin/$c"
    ok "$c réorientée vers ${CLUSTER_DIR}"
  fi
done
# c) Le dépôt de cette formation
if [ -d "${REPO_DIR}/.git" ] && [ "$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null)" = "$REPO_URL" ]; then
  if git -C "$REPO_DIR" pull --ff-only -q 2>/dev/null; then
    ok "dépôt déjà présent, mis à jour (git pull)"
  else
    echo "    Dépôt présent mais non mis à jour (modifications locales ?) : cd ~/formation && git status"
  fi
elif [ -e "$REPO_DIR" ]; then
  echec "Dépôt" "${REPO_DIR} existe et n'est ni l'ancien ni le nouveau dépôt : rien n'a été modifié, vérifiez son contenu"
elif git clone -q "$REPO_URL" "$REPO_DIR" 2>"$TMP/clone.log" && [ -d "${REPO_DIR}/labs" ]; then
  ok "dépôt cloné dans ${REPO_DIR}"
else
  cat "$TMP/clone.log" 2>/dev/null
  rm -rf "$REPO_DIR"
  echec "Dépôt" "clonage de ${REPO_URL} impossible (dépôt vide, privé ou inaccessible) : prévenez le formateur, puis relancez ce script"
fi
if [ -d "${REPO_DIR}/labs" ]; then
  ln -sfn "${REPO_DIR}/labs" "${HOME}/labs"
  ok "raccourci ~/labs -> ${REPO_DIR}/labs"
elif [ -L "${HOME}/labs" ] && [ ! -e "${HOME}/labs" ]; then
  rm -f "${HOME}/labs"   # raccourci vers l'ancien dépôt déplacé : on le retire
fi
fi   # fin de la garde « création du cluster en cours »

# ------------------------------------------------------------------------------
echo ""
echo "==> Versions installées"
# ------------------------------------------------------------------------------
printf '    %-10s %s\n' \
  "tofu"     "$(version tofu tofu version)" \
  "ansible"  "$(version ansible ansible --version)" \
  "jq"       "$(version jq jq --version)" \
  "trivy"    "$(version trivy trivy --version)" \
  "cosign"   "$(version cosign sh -c 'cosign version | grep GitVersion')" \
  "k6"       "$(version k6 k6 version)" \
  "argocd"   "$(version argocd argocd version --client --short)"

echo ""
if [ "${#ECHECS[@]}" -eq 0 ]; then
  echo "==> Outillage DevOps prêt."
else
  echo "==> Terminé avec ${#ECHECS[@]} échec(s) : ${ECHECS[*]}. Relancez le script ; si l'échec persiste, prévenez le formateur."
  return 1
fi
}

main "$@" </dev/null
