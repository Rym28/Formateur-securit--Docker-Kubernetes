#!/bin/bash
# Lance en arrière-plan le scan Trivy de l'image du backend (quelques minutes).
# Seules les failles graves (HIGH, CRITICAL) sont gardées.
# Le résultat s'écrit dans ~/atelier03/scan-backend.txt : vous le lirez à l'exercice 3.
nohup trivy image -q --scanners vuln --severity HIGH,CRITICAL regaieg/campus:backend-1.0.0 > ~/atelier03/scan-backend.txt 2>&1 &

echo "Scan lancé en arrière-plan : résultat dans ~/atelier03/scan-backend.txt"
