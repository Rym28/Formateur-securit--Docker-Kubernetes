#!/usr/bin/env bash
# =============================================================================
# Atelier 06 : activer le chiffrement des Secrets dans la base de k3s
#     bash scripts/activer-chiffrement.sh      (sans sudo : il l'appelle lui-même)
# 1. Ajoute « secrets-encryption: true » à /etc/rancher/k3s/config.yaml
#    (sauf si le réglage y est déjà ; le reste du fichier est conservé).
# 2. Redémarre k3s (les pods continuent de tourner).
# 3. Attend que l'API réponde de nouveau (une trentaine de secondes).
# 4. Attend que le chiffrement soit prêt, puis affiche son état.
# Les Secrets DÉJÀ créés restent en clair tant qu'on ne les réécrit pas.
# =============================================================================
set -uo pipefail
CONFIG=/etc/rancher/k3s/config.yaml

if [ "$(id -u)" -eq 0 ]; then
  echo "Lancez ce script en tant qu'ubuntu, sans sudo (il l'appelle lui-même)." >&2
  exit 1
fi

# 1. Le réglage
if ! sudo grep -qs '^secrets-encryption:' "$CONFIG"; then
  echo 'secrets-encryption: true' | sudo tee -a "$CONFIG"
fi

# 2. Redémarrage
echo "Redémarrage de k3s…"
sudo systemctl restart k3s

# 3. Attente de l'API
until kubectl get nodes >/dev/null 2>&1; do sleep 3; done
echo "L'API répond."

# 4. Attente du chiffrement, puis affichage de son état
until sudo k3s secrets-encrypt status 2>/dev/null; do sleep 3; done
