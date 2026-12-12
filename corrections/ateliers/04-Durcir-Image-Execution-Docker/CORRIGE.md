# Corrigé — Atelier 04 : Durcir l'image et l'exécution Docker

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (65 min)

Étape 0 : 2 · Ex. 1 : 20 (dont 2 min de build) · Ex. 2 : 20 · Ex. 3 : 20.

## Réponses

**Exercice 1** (secrets trouvés : `API_KEY` par `docker inspect`, `.env` par `cat /app/.env`, jeton par `chercher-jeton.sh`)
1. Non : on **révoque** d'abord le secret (il est compromis), puis on reconstruit et on supprime l'ancienne image du registre.
2. La grande majorité : `python:3` (Debian complète, gcc, curl) apporte des centaines de paquets inutiles.

**Exercice 2**
1. Tableau : ~1,7 Go → ~110 Mo ; root → 10001 ; ~490 failles graves → 0 ou 1 (selon la base du jour) ; 3 secrets → 0.
2. Ouverte : le plus souvent `USER`, puis le `COPY . .` sans `.dockerignore`.

**Exercice 3** (avant : `0.0.0.0:8081`, root, `CapEff` non nul, code modifiable ; après : `127.0.0.1:8081`, UID 10001, `CapEff: 0000000000000000`, `NoNewPrivs: 1`, `Permission denied`, seul `API_KEY_FILE` dans les variables)
1. `securityContext` (runAsNonRoot, readOnlyRootFilesystem, capabilities.drop, allowPrivilegeEscalation) et `resources.limits`.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| `chercher-jeton.sh` n'affiche rien | image `avant` absente ou `jq` manquant | vérifier `docker images atelier04/app` et `jq --version` |
| `apres` ne démarre pas en `--read-only` | `/tmp` absent | vérifier `--tmpfs /tmp` |
| `curl` ne renvoie rien | gunicorn pas encore démarré | attendre 3 s et relancer |
| `cle_api_configuree: false` | droits du fichier secret | `sudo chown 10001:10001`, `chmod 400` |
| build très long | image `python:3` à télécharger | lancer l'étape 0 pendant le cours |
