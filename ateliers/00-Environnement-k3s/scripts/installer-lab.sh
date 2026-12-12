#!/usr/bin/env bash
# ==============================================================================
# Atelier 00 — Installer la machine de lab « lab »
# Formation Dawan « Sécuriser Docker et Kubernetes » (CYB102776-F)
#
# À lancer sur la VM Ubuntu 24.04, en utilisateur ubuntu, AVEC sudo :
#   sudo bash ~/formation/ateliers/00-Environnement-k3s/scripts/installer-lab.sh
#
# Installe :
#   - le nom d'hôte « lab » ;
#   - les paquets de base (git, curl, jq, sqlite3, apache2-utils, micro, unzip, pipx…) ;
#   - Docker CE (dépôt officiel Docker) + plugin compose ; ubuntu dans le groupe docker ;
#   - k3s, un seul nœud, avec ses RÉGLAGES PAR DÉFAUT (Traefik, ServiceLB, local-path,
#     metrics-server, NetworkPolicies kube-router, SQLite). Volontairement SANS
#     chiffrement des Secrets ni audit log : les ateliers 06 et 10 les activent ;
#   - le kubeconfig de l'utilisateur ubuntu (~/.kube/config, mode 600) ;
#   - Helm, Trivy, hadolint, kubesec, yq (versions épinglées), Checkov (pipx) ;
#   - complétion kubectl, alias k, réglages de l'éditeur micro.
#
# Relançable : ce qui est déjà en place dans la bonne version est sauté.
# Journal complet : /var/log/installer-lab.log
# ==============================================================================
set -euo pipefail

# ------------------------------------------------------------------------------
# Versions épinglées — À VÉRIFIER AVANT CHAQUE SESSION
# (changement de version = relire les ateliers qui en dépendent)
# ------------------------------------------------------------------------------
K3S_VERSION="v1.37.3+k3s1"
HELM_VERSION="v3.16.4"
TRIVY_VERSION="0.76.2"
HADOLINT_VERSION="v2.12.0"
KUBESEC_VERSION="v2.14.2"
YQ_VERSION="v4.44.3"
CHECKOV_SPEC="checkov==3.2.*"      # dernière 3.2.x publiée sur PyPI
# Docker CE : vide = dernière version stable du dépôt officiel Docker.
# Pour figer, indiquer la version apt complète (apt-cache madison docker-ce),
# par exemple « 5:28.5.2-1~ubuntu.24.04~noble ».
DOCKER_VERSION=""
# Images Docker préchargées pour l'atelier 01 (gain de temps en séance)
IMAGES_ATELIER01=("alpine:3.20" "nginx:1.27-alpine")

NOM_HOTE="lab"
UTILISATEUR="ubuntu"
HOME_UTIL="/home/${UTILISATEUR}"
JOURNAL="/var/log/installer-lab.log"
APT_OPTS=(-y -q -o DPkg::Lock::Timeout=300)

# ------------------------------------------------------------------------------
# Contrôles préalables
# ------------------------------------------------------------------------------
if [ "$(id -u)" -ne 0 ]; then
  echo "Lancez ce script avec sudo :  sudo bash $0" >&2
  exit 1
fi
if ! id "$UTILISATEUR" >/dev/null 2>&1; then
  echo "L'utilisateur ${UTILISATEUR} n'existe pas sur cette machine." >&2
  exit 1
fi
if [ "$(dpkg --print-architecture)" != "amd64" ]; then
  echo "Architecture $(dpkg --print-architecture) non prise en charge (amd64 attendu)." >&2
  exit 1
fi

# Tout ce qui s'affiche est aussi écrit dans le journal
touch "$JOURNAL"
chmod 644 "$JOURNAL"
exec > >(tee -a "$JOURNAL") 2>&1

export DEBIAN_FRONTEND=noninteractive
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
DEBUT="$(date +%s)"

etape() { echo ""; echo "==> [$(date +%H:%M:%S)] $*"; }
ok()    { echo "    OK : $*"; }
saute() { echo "    déjà en place : $*"; }

# Téléchargement depuis les publications officielles, avec reprise
telecharger() { curl -fsSL --retry 5 --retry-delay 3 "$1" -o "$2"; }

# Exécute une commande en tant qu'ubuntu, avec son HOME
en_ubuntu() { sudo -u "$UTILISATEUR" -H "$@"; }

echo ""
echo "=============================================================="
echo " Installation de la machine de lab — $(date '+%d/%m/%Y %H:%M')"
echo "=============================================================="

# ------------------------------------------------------------------------------
etape "1/9 Nom d'hôte « ${NOM_HOTE} »"
# ------------------------------------------------------------------------------
# Le nom doit être fixé AVANT k3s : k3s enregistre le nœud sous ce nom.
if [ "$(hostname)" != "$NOM_HOTE" ]; then
  hostnamectl set-hostname "$NOM_HOTE"
  ok "nom d'hôte fixé à ${NOM_HOTE}"
else
  saute "nom d'hôte ${NOM_HOTE}"
fi
grep -qE "^127\.0\.1\.1[[:space:]]+${NOM_HOTE}\b" /etc/hosts \
  || echo "127.0.1.1 ${NOM_HOTE}" >> /etc/hosts
# Sur EC2, cloud-init remettrait le nom « ip-172-… » à chaque démarrage
if [ -d /etc/cloud/cloud.cfg.d ]; then
  echo "preserve_hostname: true" > /etc/cloud/cloud.cfg.d/99-lab-hostname.cfg
fi
# SSH est joignable depuis toute adresse (lancer-lab.sh) : clé seulement, jamais de mot de
# passe, jamais root. L'image Ubuntu d'AWS le fait déjà ; on l'écrit pour que ce soit garanti.
cat > /etc/ssh/sshd_config.d/10-formation-lab.conf <<'SSHD'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
SSHD
if sshd -t; then
  systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true
  ok "SSH : clé obligatoire, mot de passe et root refusés"
else
  rm -f /etc/ssh/sshd_config.d/10-formation-lab.conf
  echo "    ATTENTION : réglage SSH refusé par sshd -t, réglages d'origine conservés"
fi

# ------------------------------------------------------------------------------
etape "2/9 Paquets de base"
# ------------------------------------------------------------------------------
apt-get update -q
apt-get install "${APT_OPTS[@]}" \
  ca-certificates curl gnupg git jq sqlite3 apache2-utils micro unzip pipx \
  bash-completion libcap2-bin binutils xxd tree tmux
ok "git, curl, jq, sqlite3, apache2-utils (htpasswd), micro, unzip, pipx, capsh"

# Réglages de micro pour ubuntu (réécrits à chaque passage)
#   autoindent false : un texte collé (YAML) ne part pas en escalier
#   autoclose false  : micro n'ajoute pas tout seul ", ', ), ] ou }
#   tabsize 2 + tabstospaces : la touche Tab insère 2 espaces (YAML refuse les tabulations)
install -d -o "$UTILISATEUR" -g "$UTILISATEUR" "${HOME_UTIL}/.config" "${HOME_UTIL}/.config/micro"
cat > "${HOME_UTIL}/.config/micro/settings.json" <<'MICRO'
{
    "autoindent": false,
    "autoclose": false,
    "tabsize": 2,
    "tabstospaces": true
}
MICRO
chown "$UTILISATEUR:$UTILISATEUR" "${HOME_UTIL}/.config/micro/settings.json"

# ------------------------------------------------------------------------------
etape "3/9 Docker CE (dépôt officiel Docker) + plugin compose"
# ------------------------------------------------------------------------------
if [ ! -f /etc/apt/sources.list.d/docker.list ]; then
  install -m 0755 -d /etc/apt/keyrings
  telecharger https://download.docker.com/linux/ubuntu/gpg /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  CODENAME="$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")"
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -q
  ok "dépôt Docker ajouté"
fi
if command -v docker >/dev/null && docker compose version >/dev/null 2>&1 && [ -z "$DOCKER_VERSION" ]; then
  saute "$(docker --version)"
else
  if [ -n "$DOCKER_VERSION" ]; then
    apt-get install "${APT_OPTS[@]}" --allow-downgrades \
      "docker-ce=${DOCKER_VERSION}" "docker-ce-cli=${DOCKER_VERSION}" \
      containerd.io docker-buildx-plugin docker-compose-plugin
  else
    apt-get install "${APT_OPTS[@]}" \
      docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  fi
  ok "$(docker --version)"
fi
systemctl enable --now docker >/dev/null
# Groupe docker = droits root sur l'hôte (démontré à l'atelier 01) : accepté pour le lab
if id -nG "$UTILISATEUR" | grep -qw docker; then
  saute "${UTILISATEUR} est dans le groupe docker"
else
  usermod -aG docker "$UTILISATEUR"
  ok "${UTILISATEUR} ajouté au groupe docker (effectif à la prochaine connexion SSH)"
fi
# Préchargement des images de l'atelier 01 (non bloquant)
for img in "${IMAGES_ATELIER01[@]}"; do
  if docker image inspect "$img" >/dev/null 2>&1; then
    saute "image ${img}"
  elif docker pull -q "$img" >/dev/null 2>&1; then
    ok "image ${img} préchargée"
  else
    echo "    (préchargement de ${img} impossible : elle sera tirée pendant l'atelier)"
  fi
done

# ------------------------------------------------------------------------------
etape "4/9 k3s ${K3S_VERSION} (réglages par défaut, un seul nœud)"
# ------------------------------------------------------------------------------
if command -v k3s >/dev/null && k3s --version | grep -qF "$K3S_VERSION" && systemctl is-active --quiet k3s; then
  saute "$(k3s --version | head -1)"
else
  # Script d'installation officiel ; aucune option : les réglages par défaut de k3s
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="$K3S_VERSION" sh -
  ok "$(k3s --version | head -1)"
fi
echo "    attente du nœud ${NOM_HOTE} à l'état Ready (3 min au plus)…"
PRET=0
for _ in $(seq 1 60); do
  if k3s kubectl get node "$NOM_HOTE" --no-headers 2>/dev/null | awk '{print $2}' | grep -qx Ready; then
    PRET=1; break
  fi
  sleep 3
done
if [ "$PRET" -eq 1 ]; then ok "nœud ${NOM_HOTE} Ready"; else echo "    ATTENTION : le nœud n'est pas encore Ready (vérifiez avec verifier-lab.sh)"; fi

# ------------------------------------------------------------------------------
etape "5/9 kubeconfig de ${UTILISATEUR} (~/.kube/config, mode 600)"
# ------------------------------------------------------------------------------
# On laisse /etc/rancher/k3s/k3s.yaml en mode 600 (réglage par défaut, lisible par root seul)
# et on en donne une copie personnelle à ubuntu.
install -d -m 700 -o "$UTILISATEUR" -g "$UTILISATEUR" "${HOME_UTIL}/.kube"
install -m 600 -o "$UTILISATEUR" -g "$UTILISATEUR" /etc/rancher/k3s/k3s.yaml "${HOME_UTIL}/.kube/config"
ok "${HOME_UTIL}/.kube/config ($(stat -c '%a %U' "${HOME_UTIL}/.kube/config"))"

# ------------------------------------------------------------------------------
etape "6/9 Helm ${HELM_VERSION}"
# ------------------------------------------------------------------------------
if command -v helm >/dev/null && helm version --short 2>/dev/null | grep -q "^${HELM_VERSION}+"; then
  saute "$(helm version --short)"
else
  telecharger "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" "$TMP/helm.tgz"
  tar -xzf "$TMP/helm.tgz" -C "$TMP"
  install -m 0755 "$TMP/linux-amd64/helm" /usr/local/bin/helm
  ok "$(helm version --short)"
fi

# ------------------------------------------------------------------------------
etape "7/9 Scanners : Trivy ${TRIVY_VERSION}, hadolint ${HADOLINT_VERSION}, kubesec ${KUBESEC_VERSION}, yq ${YQ_VERSION}"
# ------------------------------------------------------------------------------
if trivy --version 2>/dev/null | grep -q "Version: ${TRIVY_VERSION}$"; then
  saute "trivy ${TRIVY_VERSION}"
else
  telecharger "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_Linux-64bit.deb" "$TMP/trivy.deb"
  dpkg -i "$TMP/trivy.deb" >/dev/null
  ok "$(trivy --version | head -1)"
fi

if hadolint --version 2>/dev/null | grep -q "${HADOLINT_VERSION#v}"; then
  saute "hadolint ${HADOLINT_VERSION}"
else
  telecharger "https://github.com/hadolint/hadolint/releases/download/${HADOLINT_VERSION}/hadolint-Linux-x86_64" "$TMP/hadolint"
  install -m 0755 "$TMP/hadolint" /usr/local/bin/hadolint
  ok "$(hadolint --version)"
fi

if kubesec version 2>/dev/null | grep -q "${KUBESEC_VERSION#v}"; then
  saute "kubesec ${KUBESEC_VERSION}"
else
  telecharger "https://github.com/controlplaneio/kubesec/releases/download/${KUBESEC_VERSION}/kubesec_linux_amd64.tar.gz" "$TMP/kubesec.tgz"
  mkdir -p "$TMP/kubesec-x"
  tar -xzf "$TMP/kubesec.tgz" -C "$TMP/kubesec-x"
  install -m 0755 "$(find "$TMP/kubesec-x" -type f -name kubesec | head -1)" /usr/local/bin/kubesec
  ok "kubesec $(kubesec version 2>/dev/null | head -1)"
fi

if yq --version 2>/dev/null | grep -q "${YQ_VERSION}"; then
  saute "yq ${YQ_VERSION}"
else
  telecharger "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_amd64" "$TMP/yq"
  install -m 0755 "$TMP/yq" /usr/local/bin/yq
  ok "$(yq --version)"
fi

# ------------------------------------------------------------------------------
etape "8/9 Checkov (${CHECKOV_SPEC}) via pipx, pour ${UTILISATEUR}"
# ------------------------------------------------------------------------------
CHECKOV_BIN="${HOME_UTIL}/.local/bin/checkov"
if [ -x "$CHECKOV_BIN" ] && en_ubuntu "$CHECKOV_BIN" --version 2>/dev/null | grep -q '^3\.2\.'; then
  saute "checkov $(en_ubuntu "$CHECKOV_BIN" --version)"
else
  en_ubuntu pipx install --force "$CHECKOV_SPEC"
  ok "checkov $(en_ubuntu "$CHECKOV_BIN" --version)"
fi
en_ubuntu pipx ensurepath >/dev/null 2>&1 || true

# ------------------------------------------------------------------------------
etape "9/9 Confort du terminal : complétion kubectl et helm, alias k, KUBECONFIG"
# ------------------------------------------------------------------------------
kubectl completion bash > /etc/bash_completion.d/kubectl
helm completion bash > /etc/bash_completion.d/helm
BASHRC="${HOME_UTIL}/.bashrc"
if ! grep -q "# >>> formation-lab >>>" "$BASHRC"; then
  # En TÊTE du fichier : Ubuntu arrête de lire .bashrc plus bas pour une commande non interactive (ssh lab kubectl …)
  { cat <<'BLOC'
# >>> formation-lab >>>
export KUBECONFIG="$HOME/.kube/config"
export PATH="$HOME/.local/bin:$PATH"
alias k=kubectl
complete -o default -F __start_kubectl k
# <<< formation-lab <<<
BLOC
    cat "$BASHRC"; } > "${BASHRC}.nouveau" && mv "${BASHRC}.nouveau" "$BASHRC"
  chown "$UTILISATEUR:$UTILISATEUR" "$BASHRC"
  ok "bloc formation-lab ajouté à ${BASHRC}"
else
  saute "bloc formation-lab dans ${BASHRC}"
fi

# ------------------------------------------------------------------------------
# Récapitulatif
# ------------------------------------------------------------------------------
v() { if command -v "$1" >/dev/null 2>&1; then shift; "$@" 2>/dev/null | head -1; else echo "ABSENT"; fi; }
DUREE=$(( $(date +%s) - DEBUT ))

echo ""
echo "=============================================================="
echo " Récapitulatif"
echo "=============================================================="
printf '  %-14s %s\n' \
  "nom d'hôte"  "$(hostname)" \
  "docker"      "$(v docker docker --version)" \
  "compose"     "$(v docker docker compose version)" \
  "k3s"         "$(v k3s k3s --version)" \
  "kubectl"     "$(v kubectl kubectl version --client)" \
  "helm"        "$(v helm helm version --short)" \
  "trivy"       "$(v trivy trivy --version)" \
  "hadolint"    "$(v hadolint hadolint --version)" \
  "kubesec"     "$(v kubesec kubesec version)" \
  "yq"          "$(v yq yq --version)" \
  "checkov"     "$(en_ubuntu "$CHECKOV_BIN" --version 2>/dev/null || echo ABSENT)" \
  "jq"          "$(v jq jq --version)" \
  "sqlite3"     "$(v sqlite3 sqlite3 --version | cut -d' ' -f1)"
echo ""
k3s kubectl get nodes -o wide 2>/dev/null || true
echo ""
echo "==> Machine de lab prête en $((DUREE / 60)) min $((DUREE % 60)) s. Journal : ${JOURNAL}"
echo "==> Fermez la session SSH (exit) puis reconnectez-vous (ssh lab) :"
echo "    le groupe docker, la complétion et l'alias k ne s'appliquent qu'à une nouvelle connexion."
