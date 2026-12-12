#!/bin/bash
# Cherche le jeton « supprimé » dans les couches de l'image atelier04/app:avant.

# 1. Crée un dossier à part et s'y place
mkdir -p ~/fouille04
cd ~/fouille04

# 2. Exporte l'image (docker save) et l'ouvre : chaque couche devient un fichier
docker save atelier04/app:avant | tar -x

# 3. Pour chaque couche listée dans manifest.json, essaie d'en extraire app/jeton-prive.txt
for couche in $(jq -r '.[0].Layers[]' manifest.json); do
  tar -xOf "$couche" app/jeton-prive.txt 2>/dev/null
done
