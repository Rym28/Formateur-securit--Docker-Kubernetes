#!/usr/bin/env bash
# =============================================================================
# Atelier 05 : déclarer le registre privé à k3s
#     bash declarer-registre-k3s.sh      (sans sudo : il l'appelle lui-même)
# 1. Sauvegarde /etc/rancher/k3s/registries.yaml s'il existe déjà.
# 2. Installe ~/atelier05/registries.yaml en y mettant le vrai mot de passe (fichier en 600).
# 3. Redémarre k3s, qui lit ce fichier au démarrage (les pods continuent de tourner),
#    et attend que le nœud soit de nouveau prêt.
# =============================================================================
set -euo pipefail
K3S_REG="/etc/rancher/k3s/registries.yaml"

if [ "$(id -u)" -eq 0 ]; then
  echo "Lancez ce script en tant qu'ubuntu, sans sudo (il l'appelle lui-même)." >&2
  exit 1
fi

# 1. Sauvegarde (le script de nettoyage la remettra en place)
if sudo test -f "$K3S_REG" && ! sudo grep -qs 'campus-ci' "$K3S_REG"; then
  sudo cp "$K3S_REG" "${K3S_REG}.avant-atelier05"
fi

# 2. Remplace MOT_DE_PASSE par le contenu de ~/registre/mdp-campus-ci.txt, installe en 600
sed "s/MOT_DE_PASSE/$(cat "$HOME/registre/mdp-campus-ci.txt")/" "$HOME/atelier05/registries.yaml" \
  | sudo install -m 600 /dev/stdin "$K3S_REG"

# 3. Redémarre k3s et attend le nœud
sudo systemctl restart k3s
kubectl wait --for=condition=Ready node/lab --timeout=120s
