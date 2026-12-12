#!/bin/bash
# Atelier 11 : envoie une requête PromQL à Prometheus (port 30090 de lab) et affiche une ligne par résultat
# Usage : bash requete-prometheus.sh '<requête PromQL>'
set -euo pipefail
REQUETE="${1:?Usage : bash requete-prometheus.sh '<requête PromQL>'}"
curl -s http://localhost:30090/api/v1/query --data-urlencode "query=${REQUETE}" \
  | jq -r '.data.result[] | "\(.metric | del(.__name__) | to_entries | map("\(.key)=\(.value)") | join(" "))  =>  \(.value[1])"'
