#!/bin/bash
# Atelier 11 : joue un attaquant qui essaie des jetons volés ou devinés sur l'API server
# Un premier essai, une pause (Prometheus note le point de départ), puis 30 essais.
# L'API server répond 401 (non authentifié) à chacun.
curl -sk -o /dev/null -H "Authorization: Bearer faux-jeton-0" https://127.0.0.1:6443/api/v1/secrets
echo "Premier essai envoyé, pause de 35 secondes..."
sleep 35
for i in $(seq 1 30); do
  curl -sk -o /dev/null -H "Authorization: Bearer faux-jeton-$i" https://127.0.0.1:6443/api/v1/secrets
done
echo "30 jetons essayés (tous refusés)"
