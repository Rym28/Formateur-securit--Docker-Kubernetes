# Déroulé — Sécuriser Docker et Kubernetes (Dawan CYB102776-F)

> **Durée :** 3 jours, 21 h (9 h – 17 h, pause déjeuner d'une heure, pauses de 10 min).
> **Pédagogie :** au moins **70 % de pratique** (objectif Dawan : 75 %). Aucun apport théorique ne dépasse 30 min d'affilée ; chaque apport débouche directement sur un atelier.
> **Fil rouge :** le *Campus Summer Portal* de l'Université Horizon (`campus-app/`), déployé sur un cluster **k3s** et livré par **Bitbucket Pipelines**, comme dans le contexte des stagiaires.

---

## Ce que le déroulé prend en compte (questionnaires de positionnement)

| Constat dans les deux questionnaires | Conséquence dans la formation |
| :--- | :--- |
| Deux responsables développement, autoformés, qui administrent eux-mêmes leur cluster | Rappels Docker et Kubernetes **par la pratique** dès le matin du jour 1 (ateliers 01 et 02), demandés par les deux stagiaires |
| Production sur **k3s** | Tout l'environnement de lab est un cluster k3s installé avec ses **réglages par défaut**, puis durci : ce qui est appris se reporte tel quel en production (chiffrement des Secrets, audit logs, NetworkPolicies kube-router, Traefik, `registries.yaml`, kube-bench profil k3s) |
| CI/CD sur **Bitbucket Pipelines** | La chaîne de contrôle (atelier 12) est écrite en `bitbucket-pipelines.yml`, avec un **runner auto-hébergé** sur la machine de lab ; l'équivalent GitHub Actions est donné en annexe |
| Helm 1 à 2 / 3, Terraform 0 / 3 | Helm est revu à l'atelier 02 ; Terraform est limité à **lire et scanner** un fichier (atelier 10), sans écrire d'infrastructure |
| Supervision déjà en place (2 à 3 / 3) ; souhait de « nouveaux outils de supervision, d'alertes et de détection d'intrusion » | L'atelier 11 passe vite sur les métriques et se concentre sur **la détection** : audit logs de l'API server, Falco, alertes routées (Falcosidekick) |
| « Contexte actuel de piratage assisté par IA » | Module 1 et module 5 : attaques automatisées (scan de ports Kubernetes exposés, exploitation des CVE dans les heures qui suivent leur publication) → exposition minimale, vitesse de correctif, détection |
| Intérêt 3 / 3 pour **tous** les thèmes | Les 5 modules sont traités à poids comparable, chacun clos par son atelier fil rouge |

---

## Vue d'ensemble

| # | Atelier | Module Dawan | Durée | Livrable |
| :---: | :--- | :---: | :---: | :--- |
| 00 | Préparer l'environnement : machine de lab et cluster k3s | — | 15 min (+ installation pendant le cours) | Cluster `Ready`, outils vérifiés |
| 01 | Rappels Docker par la pratique : images, couches, conteneurs, isolation | Rappels → 1, 2 | 60 min | — |
| 02 | Rappels Kubernetes par la pratique sur k3s : objets, kubectl, Helm | Rappels → 3, 4 | 60 min | — |
| 03 | **Fil rouge M1** — Analyser une architecture conteneurisée et lister ses risques | 1 | 60 min | `RISQUES.md` |
| 04 | Durcir l'image et l'exécution des conteneurs Docker | 2 | 70 min | Dockerfile durci |
| 05 | **Fil rouge M2** — Registre privé, analyse d'images et politique d'analyse | 2 | 90 min | Dockerfile durci + `POLITIQUE-ANALYSE-IMAGES.md` |
| 06 | Protéger l'accès au cluster : API server, RBAC, ServiceAccounts, Secrets | 3 | 70 min | — |
| 07 | Durcir les pods (Pod Security Admission) et cloisonner le réseau (NetworkPolicies) | 3 | 75 min | — |
| 08 | Contrôleurs d'admission : imposer les règles avec Gatekeeper | 3 | 45 min | — |
| 09 | **Fil rouge M3** — Modèle RBAC et NetworkPolicies pour un cluster d'entreprise | 3 | 60 min | `MODELE-RBAC-NETPOL.md` + manifests |
| 10 | Analyse statique : manifests, chart Helm et Terraform | 4 | 60 min | — |
| 11 | Superviser la sécurité : audit logs, événements, Loki, Falco et alertes | 4 | 80 min | — |
| 12 | **Fil rouge M4** — Chaîne de contrôle de la build à la production (Bitbucket Pipelines) | 4 | 75 min | `bitbucket-pipelines.yml` + `CHAINE-CONTROLE.md` |
| 13 | Audits réguliers, vulnérabilités et mises à jour | 5 | 50 min | — |
| 14 | **Fil rouge final M5** — Plan de durcissement par étapes | 5 | 60 min | `PLAN-DURCISSEMENT.md` |

---

## Jour 1 — Rappels, risques (module 1) et images Docker (module 2)

| Horaire | Séquence | Type | Durée |
| :--- | :--- | :---: | :---: |
| 09:00 | Accueil, tour de table, retour sur les questionnaires, objectifs et règles du jeu | Échange | 15 |
| 09:15 | **Atelier 00** : lancer l'installation (elle tourne pendant l'apport suivant) | Pratique | 15 |
| 09:30 | Rappels Docker : processus isolé, namespaces, cgroups, capabilities, image en couches, daemon et socket | Apport | 25 |
| 09:55 | **Atelier 01** : rappels Docker par la pratique | Pratique | 60 |
| 10:55 | Pause | | 10 |
| 11:05 | Rappels Kubernetes : architecture, k3s, objets, réseau, kubeconfig, Helm | Apport | 25 |
| 11:30 | **Atelier 02** : rappels Kubernetes par la pratique sur k3s | Pratique | 60 |
| 12:30 | Déjeuner | | 60 |
| 13:30 | Module 1 : conteneur vs VM, 7 vecteurs d'attaque, attaques automatisées par IA, CIS Benchmarks | Apport | 30 |
| 14:00 | **Atelier 03 — fil rouge M1** : analyser le Campus et lister ses risques | Pratique | 60 |
| 15:00 | Pause | | 10 |
| 15:10 | Module 2 : image minimale, non-root, multi-stage, secrets, options `docker run` | Apport | 25 |
| 15:35 | **Atelier 04** : durcir l'image et l'exécution | Pratique | 70 |
| 16:45 | QCM formatif du jour 1, questions | Évaluation | 15 |

Pratique : 265 min · Apports et échanges : 135 min.

## Jour 2 — Registre et analyse d'images (fin du module 2), cluster Kubernetes (module 3)

| Horaire | Séquence | Type | Durée |
| :--- | :--- | :---: | :---: |
| 09:00 | Retour sur le jour 1 (3 questions flash) | Échange | 10 |
| 09:10 | Module 2 (suite) : registres, CVE et CVSS, barrière de scan, SBOM (5 min) puis **Atelier 05 — fil rouge M2** | Pratique | 90 |
| 10:40 | Pause | | 10 |
| 10:50 | Module 3 : cluster ouvert par défaut, API server, ServiceAccount, RBAC, Secrets et etcd | Apport | 30 |
| 11:20 | **Atelier 06** : protéger l'accès au cluster | Pratique | 70 |
| 12:30 | Déjeuner | | 60 |
| 13:30 | **Atelier 07** : PSA et NetworkPolicies (apport de 10 min intégré : logique ET / OU) | Pratique | 75 |
| 14:45 | Pause | | 10 |
| 14:55 | **Atelier 08** : Gatekeeper | Pratique | 45 |
| 15:40 | **Atelier 09 — fil rouge M3** : modèle RBAC et NetworkPolicies | Pratique | 60 |
| 16:40 | QCM formatif du jour 2, questions | Évaluation | 20 |

Pratique : 340 min · Apports et échanges : 60 min.

## Jour 3 — Pipelines et supervision (module 4), compromission et amélioration continue (module 5)

| Horaire | Séquence | Type | Durée |
| :--- | :--- | :---: | :---: |
| 09:00 | Retour sur le jour 2 | Échange | 10 |
| 09:10 | Module 4 : continuum DevSecOps, shift-left, triade de détection (logs, métriques, syscalls) | Apport | 20 |
| 09:30 | **Atelier 10** : analyse statique des manifests, du chart Helm et du Terraform | Pratique | 60 |
| 10:30 | Pause | | 10 |
| 10:40 | **Atelier 11** : audit logs, Loki, Falco et alertes | Pratique | 80 |
| 12:00 | Déjeuner | | 60 |
| 13:00 | **Atelier 12 — fil rouge M4** : chaîne de contrôle Bitbucket Pipelines | Pratique | 75 |
| 14:15 | Module 5 : concevoir pour la compromission, image « propre » qui vieillit, mises à jour k3s, audit continu | Apport | 20 |
| 14:35 | **Atelier 13** : audits, vulnérabilités et mises à jour | Pratique | 50 |
| 15:25 | Pause | | 10 |
| 15:35 | **Atelier 14 — fil rouge final** : plan de durcissement de **votre** environnement | Pratique | 60 |
| 16:35 | QCM final (positionnement de sortie), bilan, évaluation à chaud | Évaluation | 25 |

Pratique : 325 min · Apports et échanges : 75 min.

---

## Bilan de la répartition

| | Pratique | Apports, échanges, évaluation | Total hors pauses |
| :--- | :---: | :---: | :---: |
| Jour 1 | 265 min | 135 min | 400 min |
| Jour 2 | 340 min | 60 min | 400 min |
| Jour 3 | 325 min | 75 min | 400 min |
| **Total** | **930 min (15 h 30)** | **270 min (4 h 30)** | **1 200 min (20 h)** |

Soit **77,5 % de pratique**. Avec les pauses (1 h sur les 3 jours), la formation tient dans les 21 h.

## Si le temps manque

Dans cet ordre, sans toucher aux ateliers fil rouge (livrables du programme) :

1. Atelier 08 : faire seulement la contrainte « tag `latest` interdit » (−20 min).
2. Atelier 11 : sauter la partie Prometheus et Grafana, déjà connue des stagiaires (−15 min).
3. Atelier 02 : sauter l'exercice Helm si les deux stagiaires sont à l'aise (−15 min).
4. Atelier 13 : faire kube-bench et le scan du cluster, laisser la mise à jour de k3s en démonstration (−15 min).
