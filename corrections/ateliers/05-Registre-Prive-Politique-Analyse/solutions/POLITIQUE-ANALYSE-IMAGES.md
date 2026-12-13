# Politique d'analyse des images de conteneurs

| | |
| :--- | :--- |
| **Périmètre** | Campus Summer Portal (backend, frontend, base) ; cluster k3s `lab` ; registre `127.0.0.1:5000` |
| **Responsable** | le responsable sécurité de l'équipe plateforme (une fonction, pas un outil) |
| **Date et prochaine révision** | 2026-12-14 ; révision tous les 6 mois, ou après un incident |

## 1. Images de base autorisées

| Usage | Image autorisée (tag précis) | Qui la met à jour, à quelle fréquence |
| :--- | :--- | :--- |
| Construction | `maven:3.9.11-eclipse-temurin-21` | l'équipe backend, chaque mois |
| Exécution | `eclipse-temurin:21-jre-alpine`, `nginxinc/nginx-unprivileged:1.27-alpine`, `postgres:16-alpine` | l'équipe plateforme, chaque mois et dès qu'un CRITICAL est corrigé |

Images interdites : tag `latest` ; image d'un compte inconnu du Docker Hub ; image complète (JDK, outils de build) en exécution.

## 2. Règles du Dockerfile (non négociables)

* Construction en deux étapes : Maven et le JDK ne vont pas dans l'image finale.
* Un utilisateur sans privilèges : `USER 10001:10001`.
* Aucun secret dans l'image : ni `ENV`, ni `COPY` d'un fichier `.env` ; un `.dockerignore` est obligatoire ; un secret de build passe par `--secret`.
* Un `HEALTHCHECK`.
* Contrôle automatique : `hadolint Dockerfile` ne doit afficher aucune remarque de niveau `error`.

## 3. Quand analyser

| Moment | Outil et commande | Bloquant ? |
| :--- | :--- | :---: |
| Avant la construction (Dockerfile) | `hadolint Dockerfile` | Oui (niveau `error`) |
| Après la construction, **avant** le push | `trivy image -q --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1`, dans le pipeline Bitbucket, à chaque push | Oui |
| Chaque nuit, images en production | `trivy sbom` sur les SBOM conservés (pipeline planifié) | Non : alerte au responsable |

## 4. Seuils et délais de correction

* Une image est **refusée** si : Trivy trouve au moins une faille HIGH ou CRITICAL **qui a un correctif** (code de sortie 1).
* Faille sans correctif disponible : non bloquante (`--ignore-unfixed`), mais suivie au scan de nuit ; corrigée dès que le correctif sort.
* Secret trouvé dans une image : image refusée, secret **changé** tout de suite (le retirer de l'image ne suffit pas : il a fuité).

| Sévérité | Délai, service exposé | Délai, service interne |
| :--- | :---: | :---: |
| CRITICAL | 7 jours | 30 jours |
| HIGH | 30 jours | 90 jours |

## 5. Exceptions

* Seul le responsable sécurité en accorde une, pour **90 jours au plus**, dans le fichier `.trivyignore` du dépôt : une ligne `CVE-… exp:AAAA-MM-JJ`, précédée d'un commentaire (date, nom, raison). Passé la date, la faille bloque de nouveau.

## 6. Registre

* Registre autorisé : le registre privé `127.0.0.1:5000`, avec mot de passe ; jamais un registre public pour la production.
* Qui (ou quoi) peut **pousser**, qui peut **tirer** : pousser, le compte `campus-ci` du pipeline seulement ; tirer, k3s (`registries.yaml`). Aucun accès anonyme (401).
* Rotation des mots de passe et jetons : tous les 90 jours, et tout de suite après le départ d'une personne ou une fuite.

## 7. Traçabilité

* SBOM : format CycloneDX (`trivy image --format cyclonedx`), produit à chaque image poussée, conservé avec l'image (artefact du pipeline) pendant toute sa vie en production.
* Répondre en 10 minutes à « sommes-nous touchés par la CVE X ? » : chercher le composant dans les SBOM (`jq … select(.name == "…")`), puis `trivy sbom` sur chaque SBOM.
