#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Atelier 14 — Lance EN ARRIÈRE-PLAN le scan des images déployées dans campus
#
# Usage : bash scanner-images.sh     (depuis ~/atelier14)
#
# Résultat : trivy-campus.txt, VIDE tant que le scan n'est pas fini
#            (plusieurs minutes) ; messages et erreurs dans trivy.log.
# Seules les failles HIGH et CRITICAL sont comptées, en résumé.
# trivy lit les pods et analyse leurs images ; il ne modifie rien.
# ---------------------------------------------------------------------------
nohup trivy k8s --include-namespaces campus --disable-node-collector --scanners vuln \
  --severity HIGH,CRITICAL --report summary --timeout 20m > trivy-campus.txt 2> trivy.log &

echo "Scan lancé en arrière-plan. Résultat dans trivy-campus.txt, d'ici quelques minutes."
