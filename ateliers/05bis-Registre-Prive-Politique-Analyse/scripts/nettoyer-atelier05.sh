#!/usr/bin/env bash
# =============================================================================
# Atelier 05 : remettre lab dans l'état d'avant l'atelier
#     bash ~/formation/ateliers/05bis-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh
# Supprime : namespace campus, registres de l'atelier, déclaration à k3s, images construites.
# Conserve : ~/livrables et ~/backend-durci (Atelier 04). Réexécutable sans risque.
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
docker logout 127.0.0.1:5000 >/dev/null 2>&1
docker rm -f -v registre-ouvert registre >/dev/null 2>&1

echo "==> Déclaration à k3s"
if sudo grep -qs 'campus-ci' "$K3S_REG"; then
  if sudo test -f "${K3S_REG}.avant-atelier05"; then
    sudo mv "${K3S_REG}.avant-atelier05" "$K3S_REG"
  else
    sudo rm -f "$K3S_REG"
  fi
  sudo systemctl restart k3s
  echo "    k3s redémarré"
fi

echo "==> Images et dossiers de travail"
docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^(campus/backend|127\.0\.0\.1:5000/)' | xargs -r docker rmi >/dev/null 2>&1
rm -rf "$HOME/atelier05" "$HOME/registre"

echo "Terminé. ~/livrables et ~/backend-durci sont conservés."
