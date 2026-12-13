#!/usr/bin/env bash
# =============================================================================
# Atelier 05 : lancer le registre privé du Campus, avec mot de passe
#     bash lancer-registre.sh
# 1. Crée un mot de passe aléatoire pour le compte « campus-ci » (lisible par vous seul).
# 2. Calcule son empreinte bcrypt, dans le fichier htpasswd que lit le registre.
# 3. Lance le registre, durci comme à l'Atelier 04.
# =============================================================================
set -euo pipefail

mkdir -p "$HOME/registre/auth"
cd "$HOME/registre"

# 1. Mot de passe aléatoire ; umask 077 = fichier lisible par vous seul
(umask 077; openssl rand -hex 16 > mdp-campus-ci.txt)

# 2. Empreinte bcrypt (-B) du mot de passe, lue sur l'entrée standard (-i)
htpasswd -n -i -B campus-ci < mdp-campus-ci.txt > auth/htpasswd

# 3. Le registre :
#    -p 127.0.0.1:5000:5000        écoute sur la boucle locale seulement
#    --read-only --tmpfs /tmp      système de fichiers en lecture seule
#    --cap-drop ALL                aucune capacité Linux
#    --security-opt no-new-privileges, --memory 256m
#    -v registre-data:…            les images sont gardées dans un volume
#    -v ~/registre/auth:/auth:ro   le fichier htpasswd, en lecture seule
#    REGISTRY_AUTH=htpasswd        mot de passe obligatoire
docker run -d --name registre --restart unless-stopped -p 127.0.0.1:5000:5000 \
  --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges --memory 256m \
  -v registre-data:/var/lib/registry -v "$HOME/registre/auth:/auth:ro" \
  -e REGISTRY_AUTH=htpasswd -e REGISTRY_AUTH_HTPASSWD_REALM="Registre Horizon" \
  -e REGISTRY_AUTH_HTPASSWD_PATH=/auth/htpasswd \
  registry:2.8.3

# Attend que le registre réponde (quelques secondes), pour que la vérification suivante soit fiable
until curl -s -o /dev/null http://127.0.0.1:5000/v2/; do sleep 1; done

echo "Registre lancé. Mot de passe de campus-ci : ~/registre/mdp-campus-ci.txt"
