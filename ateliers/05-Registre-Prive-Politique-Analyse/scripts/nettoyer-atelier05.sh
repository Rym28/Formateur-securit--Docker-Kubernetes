#!/usr/bin/env bash
# =============================================================================
# Atelier 05 : remettre lab dans l'état d'avant l'atelier
# -----------------------------------------------------------------------------
# À lancer sur lab, en tant qu'ubuntu :
#     bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh
#
# Supprime : namespace campus, registres de l'atelier, certificat déclaré à Docker,
# à Ubuntu et à k3s, images construites, dossier ~/registre.
# Conserve : ~/atelier05 et ~/livrables. Réexécutable sans risque.
# =============================================================================
set -uo pipefail

K3S_REG="/etc/rancher/k3s/registries.yaml"

if [ "$(id -u)" -eq 0 ]; then
  echo "Lancez ce script en tant qu'ubuntu, sans sudo (il l'appelle lui-même)." >&2
  exit 1
fi

echo "==> Namespace campus"
kubectl delete namespace campus --ignore-not-found

echo "==> Registres de l'atelier"
docker logout lab:5000 >/dev/null 2>&1
docker rm -f -v registre-ouvert registre >/dev/null 2>&1

echo "==> Certificat déclaré à Docker et à Ubuntu"
sudo rm -rf "/etc/docker/certs.d/lab:5000"
if [ -f /usr/local/share/ca-certificates/registre-lab.crt ]; then
  sudo rm -f /usr/local/share/ca-certificates/registre-lab.crt
  sudo update-ca-certificates --fresh >/dev/null 2>&1
fi

echo "==> Déclaration à k3s"
if sudo grep -qs 'lab:5000' "$K3S_REG"; then
  if sudo test -f "${K3S_REG}.avant-atelier05"; then
    sudo mv "${K3S_REG}.avant-atelier05" "$K3S_REG"
  else
    sudo rm -f "$K3S_REG"
  fi
  sudo rm -f /etc/rancher/k3s/registre-lab.crt
  sudo systemctl restart k3s
  echo "    k3s redémarré"
fi

echo "==> Images et mot de passe du registre"
docker images --format '{{.Repository}}:{{.Tag}}' \
  | grep -E '^(campus/backend|lab:5000/|localhost:5000/)' \
  | xargs -r docker rmi >/dev/null 2>&1
sudo rm -rf "$HOME/registre"

echo "Terminé. ~/atelier05 et ~/livrables sont conservés."
