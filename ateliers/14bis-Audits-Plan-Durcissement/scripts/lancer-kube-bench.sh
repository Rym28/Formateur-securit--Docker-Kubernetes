#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Atelier 14 — Lance le benchmark CIS de k3s avec kube-bench (version épinglée)
#
# Usage : bash lancer-kube-bench.sh <fichier-sortie>
#   ex. : bash lancer-kube-bench.sh cis-avant.txt
#
# La première fois, télécharge kube-bench v0.17.0 (binaire et règles CIS)
# dans le dossier ./kube-bench, à côté du script.
# Ensuite, lance TOUJOURS la même commande (profil k3s-cis-1.11) : la mesure
# « avant » et la mesure « après » sont donc comparables.
# kube-bench lit la configuration du nœud (sudo) ; il ne modifie rien.
# ---------------------------------------------------------------------------
set -euo pipefail

SORTIE="${1:?usage : bash lancer-kube-bench.sh <fichier-sortie>}"
VERSION=0.17.0
DOSSIER="$(cd "$(dirname "$0")" && pwd)/kube-bench"

# Téléchargement unique de la version épinglée
if [ ! -x "$DOSSIER/kube-bench" ]; then
  echo "Téléchargement de kube-bench $VERSION…"
  mkdir -p "$DOSSIER"
  curl -fsSL -o "$DOSSIER/kube-bench.tgz" \
    "https://github.com/aquasecurity/kube-bench/releases/download/v${VERSION}/kube-bench_${VERSION}_linux_amd64.tar.gz"
  tar -xzf "$DOSSIER/kube-bench.tgz" -C "$DOSSIER"
fi

# Le benchmark CIS de k3s : nœud serveur (master), nœud (node), politiques (policies)
sudo "$DOSSIER/kube-bench" run \
  --targets master,node,policies \
  --benchmark k3s-cis-1.11 \
  --config-dir "$DOSSIER/cfg" \
  --config "$DOSSIER/cfg/config.yaml" > "$SORTIE"

# Le bilan chiffré : nombre de PASS, FAIL, WARN, INFO
grep -A5 "== Summary total" "$SORTIE"
echo "Rapport complet : $SORTIE"
