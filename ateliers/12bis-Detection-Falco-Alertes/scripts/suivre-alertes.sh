#!/usr/bin/env bash
# Atelier 12 — Affiche en continu les alertes Falco du namespace campus.
# Une ligne par alerte : heure, gravité, règle, pod.
# Usage : bash suivre-alertes.sh      (Ctrl+C pour arrêter)
# Lecture seule : le script lit seulement les journaux de Falco.

# Lit les journaux de Falco depuis une minute, puis en continu (-f),
# et ne garde que les alertes du namespace campus.
kubectl -n falco logs daemonset/falco -c falco -f --since=1m \
  | jq -rR --unbuffered 'fromjson? | select(.output_fields["k8s.ns.name"]=="campus") | [.time[11:19], .priority, .rule, .output_fields["k8s.pod.name"]] | @tsv'
