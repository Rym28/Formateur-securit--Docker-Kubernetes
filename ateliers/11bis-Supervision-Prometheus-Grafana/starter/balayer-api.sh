#!/bin/bash
# Atelier 11 : joue un attaquant qui balaie l'API du Campus depuis un pod du cluster
# Une première requête, puis 60 requêtes vers des adresses classiques d'administration,
# qui n'existent pas (réponses 404). La pause laisse Prometheus noter le point de départ.
set -euo pipefail
kubectl run balayage -n campus --rm -i --restart=Never --quiet --image=curlimages/curl:8.11.1 --command -- sh -c '
curl -s -o /dev/null http://campus-backend:8080/robots.txt
echo "Premier essai envoye, pause de 35 secondes..."
sleep 35
for i in 1 2 3 4 5 6 7 8 9 10; do
  for chemin in admin .env wp-login.php api/admin api/users/export backup.sql; do
    curl -s -o /dev/null http://campus-backend:8080/$chemin
  done
done
echo "Balayage termine : 60 requetes envoyees"'
