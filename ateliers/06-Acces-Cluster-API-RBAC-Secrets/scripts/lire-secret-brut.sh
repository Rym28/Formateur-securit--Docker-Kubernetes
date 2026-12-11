#!/usr/bin/env bash
# Atelier 06 — Lit un Secret DIRECTEMENT dans le datastore SQLite de k3s,
# sans passer par l'API server (donc sans authentification ni RBAC).
# Usage : sudo ./lire-secret-brut.sh <namespace> <nom-du-secret>
# Lecture seule : la base n'est jamais modifiée.
set -euo pipefail

NS="${1:?usage: $0 <namespace> <nom-du-secret>}"
NOM="${2:?usage: $0 <namespace> <nom-du-secret>}"
DB=/var/lib/rancher/k3s/server/db/state.db
CLE="/registry/secrets/${NS}/${NOM}"

# k3s range chaque objet dans la table « kine » : une ligne par révision.
# On prend la plus récente (id le plus grand), en hexadécimal car la valeur est binaire.
HEX=$(sqlite3 "$DB" "SELECT hex(value) FROM kine WHERE name='${CLE}' ORDER BY id DESC LIMIT 1;")

if [ -z "$HEX" ]; then
  echo "Aucune ligne pour ${CLE} (nom ou namespace faux ?)" >&2
  exit 1
fi

# Affiche les 40 premiers octets (l'en-tête dit si la valeur est chiffrée),
# puis les suites de caractères lisibles qu'elle contient.
python3 - "$HEX" <<'PY'
import re, sys
donnees = bytes.fromhex(sys.argv[1])
print("Début de la valeur :", donnees[:40])
print("Textes lisibles     :", [t.decode() for t in re.findall(rb"[ -~]{6,}", donnees)])
PY
