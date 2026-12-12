#!/usr/bin/env bash
# =============================================================================
# Atelier 13 : préparer la machine lab pour la chaîne de contrôle Bitbucket
# -----------------------------------------------------------------------------
# À lancer sur lab, en tant qu'ubuntu (le script appelle sudo quand il le faut) :
#     bash ~/formation/ateliers/13bis-Chaine-Controle-Bitbucket-Pipelines/scripts/preparer-atelier.sh
#
# Ce qu'il met en place (idempotent : on peut le relancer sans risque) :
#   1. vérifie les outils de l'atelier 00 (docker, kubectl, trivy, hadolint, yq, git, tmux) ;
#   2. installe gitleaks (version épinglée, somme SHA-256 vérifiée) ;
#   2 bis. installe cosign (signature des images, version épinglée, somme SHA-256 vérifiée) ;
#   3. installe Java (prérequis du runner Bitbucket Linux Shell) ;
#   4. crée l'utilisateur dédié « bbrunner » (il fera tourner le runner) ;
#   5. démarre un registre local registry:2.8.3 sur 127.0.0.1:5000 (boucle locale seulement)
#      et le déclare à k3s (/etc/rancher/k3s/registries.yaml, en HTTP) ;
#   6. déploie le Campus de départ (namespace campus) ;
#   7. crée le ServiceAccount bitbucket-deployer (Role limité à campus) et écrit
#      son kubeconfig, à durée limitée, dans /home/bbrunner/.kube/ (hors du dépôt) ;
#   8. pré-télécharge les images de base et les bases Trivy (gain de temps au 1er pipeline).
#
# Variables facultatives :
#   DUREE_JETON  durée de validité du jeton du déployeur (défaut : 8h)
# =============================================================================
set -euo pipefail

GITLEAKS_VERSION="8.30.1"
COSIGN_VERSION="2.4.1"
REGISTRY_IMAGE="registry:2.8.3"
REGISTRY_NAME="campus-registry"
RUNNER_USER="bbrunner"
DUREE_JETON="${DUREE_JETON:-8h}"
K3S_REGISTRIES="/etc/rancher/k3s/registries.yaml"

ATELIER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FORMATION_DIR="$(cd "${ATELIER_DIR}/../.." && pwd)"
CAMPUS_DEPART="${FORMATION_DIR}/ateliers/commun/campus-depart.yaml"
RBAC_MANIFEST="${ATELIER_DIR}/manifests/rbac-bitbucket-deployer.yaml"

etape() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
ok()    { printf '    \033[32m[OK]\033[0m %s\n' "$*"; }
info()  { printf '    %s\n' "$*"; }
echec() { printf '    \033[31m[ÉCHEC]\033[0m %s\n' "$*" >&2; exit 1; }

if [ "$(id -u)" -eq 0 ]; then
  echec "lancez ce script en tant qu'ubuntu (pas avec sudo) : il appelle sudo lui-même."
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# -----------------------------------------------------------------------------
etape "1/9 Outils de l'atelier 00"
for outil in docker kubectl trivy hadolint yq git tmux curl sha256sum; do
  command -v "$outil" >/dev/null 2>&1 || echec "$outil introuvable : relancez l'installation de l'atelier 00."
done
# k3s vient peut-être d'être redémarré (nettoyage de l'atelier 05) : on lui laisse une minute
for _ in $(seq 1 30); do kubectl get --raw /readyz >/dev/null 2>&1 && break; sleep 2; done
kubectl get nodes >/dev/null 2>&1 || echec "kubectl ne joint pas le cluster (kubeconfig ~/.kube/config ?)."
if kubectl get namespace gatekeeper-system >/dev/null 2>&1; then
  echec "Gatekeeper est encore installé : il refuserait le registre local. Voir l'encadré « Le script s'arrête sur Gatekeeper » de l'étape 0."
fi
docker info >/dev/null 2>&1 || echec "docker ne répond pas (ubuntu est-il dans le groupe docker ? reconnectez-vous)."
ok "docker, kubectl, trivy, hadolint, yq, git, tmux présents ; cluster joignable"

# -----------------------------------------------------------------------------
etape "2/9 gitleaks v${GITLEAKS_VERSION}"
if gitleaks version 2>/dev/null | grep -q "${GITLEAKS_VERSION}"; then
  ok "gitleaks ${GITLEAKS_VERSION} déjà installé"
else
  BASE="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}"
  ARCHIVE="gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz"
  curl -fsSL -o "${TMP}/${ARCHIVE}" "${BASE}/${ARCHIVE}"
  curl -fsSL -o "${TMP}/checksums.txt" "${BASE}/gitleaks_${GITLEAKS_VERSION}_checksums.txt"
  # Vérifie l'intégrité de l'archive avant de l'installer
  (cd "$TMP" && grep " ${ARCHIVE}\$" checksums.txt | sha256sum -c -) \
    || echec "somme SHA-256 de gitleaks incorrecte : archive refusée."
  tar -xzf "${TMP}/${ARCHIVE}" -C "$TMP" gitleaks
  sudo install -m 0755 "${TMP}/gitleaks" /usr/local/bin/gitleaks
  ok "gitleaks $(gitleaks version) installé dans /usr/local/bin"
fi

# -----------------------------------------------------------------------------
etape "3/9 cosign v${COSIGN_VERSION} (signature des images)"
if cosign version 2>/dev/null | grep -q "v${COSIGN_VERSION}"; then
  ok "cosign ${COSIGN_VERSION} déjà installé"
else
  BASE="https://github.com/sigstore/cosign/releases/download/v${COSIGN_VERSION}"
  curl -fsSL -o "${TMP}/cosign-linux-amd64" "${BASE}/cosign-linux-amd64"
  curl -fsSL -o "${TMP}/cosign_checksums.txt" "${BASE}/cosign_checksums.txt"
  # Vérifie l'intégrité du binaire avant de l'installer
  (cd "$TMP" && grep " cosign-linux-amd64\$" cosign_checksums.txt | sha256sum -c -) \
    || echec "somme SHA-256 de cosign incorrecte : binaire refusé."
  sudo install -m 0755 "${TMP}/cosign-linux-amd64" /usr/local/bin/cosign
  ok "cosign v${COSIGN_VERSION} installé dans /usr/local/bin"
fi

# -----------------------------------------------------------------------------
etape "4/9 Java pour le runner Bitbucket (OpenJDK 25, paquet Ubuntu noble-updates)"
if java -version 2>&1 | grep -q 'version "25'; then
  ok "Java 25 déjà présent"
else
  sudo apt-get update -qq
  if ! sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openjdk-25-jre-headless >/dev/null; then
    info "openjdk-25 indisponible : installation d'openjdk-21 (suffit pour les runners d'ancienne génération)."
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openjdk-21-jre-headless >/dev/null
  fi
  ok "$(java -version 2>&1 | head -1)"
fi

# -----------------------------------------------------------------------------
etape "5/9 Utilisateur dédié au runner : ${RUNNER_USER}"
if id "$RUNNER_USER" >/dev/null 2>&1; then
  ok "${RUNNER_USER} existe déjà"
else
  sudo useradd --create-home --shell /bin/bash "$RUNNER_USER"
  ok "${RUNNER_USER} créé (sans mot de passe : on y entre par sudo -iu ${RUNNER_USER})"
fi
# Le runner construit des images : il doit parler au démon Docker (groupe docker = équivalent root, discuté dans l'atelier)
sudo usermod -aG docker "$RUNNER_USER"
ok "${RUNNER_USER} ajouté au groupe docker"

# -----------------------------------------------------------------------------
etape "6/9 Registre local ${REGISTRY_IMAGE} sur 127.0.0.1:5000"
if docker ps --format '{{.Names}}' | grep -qx "$REGISTRY_NAME"; then
  ok "conteneur ${REGISTRY_NAME} déjà démarré"
else
  if docker ps -a --format '{{.Names}}' | grep -qx "$REGISTRY_NAME"; then
    docker start "$REGISTRY_NAME" >/dev/null
  else
    if ss -ltn | grep -qE '(127\.0\.0\.1|0\.0\.0\.0|\*|\[::\]):5000 '; then
      echec "le port 5000 est déjà occupé sur 127.0.0.1 : libérez-le (docker ps ; docker rm -f registre-ouvert) puis relancez."
    fi
    docker run -d --name "$REGISTRY_NAME" --restart unless-stopped \
      -p 127.0.0.1:5000:5000 \
      -v campus-registry-data:/var/lib/registry \
      "$REGISTRY_IMAGE" >/dev/null
  fi
  ok "registre ${REGISTRY_NAME} démarré, écoute sur 127.0.0.1:5000 uniquement"
fi
for _ in $(seq 1 15); do
  curl -fsS http://127.0.0.1:5000/v2/ >/dev/null 2>&1 && break
  sleep 1
done
curl -fsS http://127.0.0.1:5000/v2/ >/dev/null || echec "le registre ne répond pas sur http://127.0.0.1:5000/v2/"

# Déclaration à k3s : le registre parle HTTP (pas de TLS), containerd doit le savoir.
ENDPOINT_ACTUEL="$(sudo test -f "$K3S_REGISTRIES" && sudo yq '.mirrors."127.0.0.1:5000".endpoint[0] // ""' "$K3S_REGISTRIES" || true)"
if [ "$ENDPOINT_ACTUEL" = "http://127.0.0.1:5000" ]; then
  ok "127.0.0.1:5000 déjà déclaré dans ${K3S_REGISTRIES}"
else
  if sudo test -f "$K3S_REGISTRIES"; then
    sudo cp "$K3S_REGISTRIES" "${K3S_REGISTRIES}.avant-atelier13"
    info "sauvegarde : ${K3S_REGISTRIES}.avant-atelier13"
    sudo yq -i '.mirrors."127.0.0.1:5000".endpoint = ["http://127.0.0.1:5000"]' "$K3S_REGISTRIES"
  else
    printf 'mirrors:\n  "127.0.0.1:5000":\n    endpoint:\n      - "http://127.0.0.1:5000"\n' > "${TMP}/registries.yaml"
    sudo install -m 0600 "${TMP}/registries.yaml" "$K3S_REGISTRIES"
  fi
  info "redémarrage de k3s pour prendre en compte ${K3S_REGISTRIES} (environ 30 s, les pods continuent de tourner)"
  sudo systemctl restart k3s
  for _ in $(seq 1 60); do
    kubectl get --raw /readyz >/dev/null 2>&1 && break
    sleep 2
  done
  kubectl get --raw /readyz >/dev/null 2>&1 || echec "l'API k3s ne répond plus après le redémarrage : sudo journalctl -u k3s -n 50"
  ok "127.0.0.1:5000 déclaré à k3s (endpoint http://127.0.0.1:5000)"
fi

# -----------------------------------------------------------------------------
etape "7/9 Campus de départ (namespace campus)"
[ -f "$CAMPUS_DEPART" ] || echec "fichier introuvable : ${CAMPUS_DEPART}"
kubectl apply -f "$CAMPUS_DEPART" >/dev/null
info "attente des trois Deployments (jusqu'à 3 min au premier lancement)"
kubectl -n campus rollout status deployment/campus-postgres --timeout=180s >/dev/null
kubectl -n campus rollout status deployment/campus-backend  --timeout=240s >/dev/null
kubectl -n campus rollout status deployment/campus-frontend --timeout=120s >/dev/null
ok "campus-postgres, campus-backend et campus-frontend prêts"

# -----------------------------------------------------------------------------
etape "8/9 ServiceAccount bitbucket-deployer et kubeconfig limité (${DUREE_JETON})"
[ -f "$RBAC_MANIFEST" ] || echec "fichier introuvable : ${RBAC_MANIFEST}"
kubectl apply -f "$RBAC_MANIFEST" >/dev/null
ok "ServiceAccount, Role et RoleBinding appliqués dans campus"

SERVEUR="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
CA_DATA="$(kubectl config view --raw --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')"
JETON="$(kubectl -n campus create token bitbucket-deployer --duration="$DUREE_JETON")"

umask 077
cat > "${TMP}/campus-deployer.yaml" <<EOF
# kubeconfig du déployeur Bitbucket : ServiceAccount campus/bitbucket-deployer
# Jeton à durée limitée (${DUREE_JETON}), créé le $(date '+%F %T'). NE PAS VERSIONNER.
apiVersion: v1
kind: Config
clusters:
  - name: k3s-lab
    cluster:
      server: ${SERVEUR}
      certificate-authority-data: ${CA_DATA}
users:
  - name: bitbucket-deployer
    user:
      token: ${JETON}
contexts:
  - name: campus-deployer
    context:
      cluster: k3s-lab
      user: bitbucket-deployer
      namespace: campus
current-context: campus-deployer
EOF
sudo install -d -m 0700 -o "$RUNNER_USER" -g "$RUNNER_USER" "/home/${RUNNER_USER}/.kube"
sudo install -m 0600 -o "$RUNNER_USER" -g "$RUNNER_USER" "${TMP}/campus-deployer.yaml" "/home/${RUNNER_USER}/.kube/campus-deployer.yaml"
unset JETON
ok "kubeconfig écrit dans /home/${RUNNER_USER}/.kube/campus-deployer.yaml (mode 600, propriétaire ${RUNNER_USER})"

# -----------------------------------------------------------------------------
etape "9/9 Pré-téléchargements (images de base, bases Trivy de ${RUNNER_USER})"
docker pull -q maven:3.9.11-eclipse-temurin-21 >/dev/null && ok "maven:3.9.11-eclipse-temurin-21"
docker pull -q eclipse-temurin:21-jre >/dev/null && ok "eclipse-temurin:21-jre"
sudo -iu "$RUNNER_USER" trivy image --download-db-only --quiet && ok "base de vulnérabilités Trivy (${RUNNER_USER})"
sudo -iu "$RUNNER_USER" trivy image --download-java-db-only --quiet && ok "base Java Trivy (${RUNNER_USER})"

# -----------------------------------------------------------------------------
etape "Vérifications finales"
sudo -iu "$RUNNER_USER" docker info >/dev/null 2>&1 && ok "${RUNNER_USER} peut utiliser Docker" \
  || info "${RUNNER_USER} ne joint pas encore Docker : normal si le groupe vient d'être ajouté, réessayez dans une nouvelle session sudo -iu"
sudo -iu "$RUNNER_USER" kubectl --kubeconfig "/home/${RUNNER_USER}/.kube/campus-deployer.yaml" \
  auth can-i patch deployment/campus-backend -n campus >/dev/null && ok "le déployeur peut patcher campus-backend"
if sudo -iu "$RUNNER_USER" kubectl --kubeconfig "/home/${RUNNER_USER}/.kube/campus-deployer.yaml" \
     auth can-i get secrets -n campus >/dev/null 2>&1; then
  echec "le déployeur peut lire les Secrets : le Role est trop large."
else
  ok "le déployeur ne peut PAS lire les Secrets"
fi
curl -fsS --max-time 10 http://127.0.0.1:30080/api/dashboard >/dev/null && ok "le Campus répond sur le NodePort 30080"

printf '\n\033[1;32mPréparation terminée.\033[0m Reprenez l'\''énoncé à l'\''exercice 1.\n'
