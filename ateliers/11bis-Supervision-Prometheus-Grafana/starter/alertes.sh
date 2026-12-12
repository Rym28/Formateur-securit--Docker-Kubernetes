#!/bin/bash
# Atelier 11 : affiche les alertes de l'atelier connues de Prometheus et leur état
# inactive : la condition est fausse · pending : vraie depuis moins de 30 s · firing : alerte déclenchée
curl -s http://localhost:30090/api/v1/rules \
  | jq -r '.data.groups[] | select(.name == "campus-securite") | .rules[] | "\(.name)  =>  \(.state)"'
