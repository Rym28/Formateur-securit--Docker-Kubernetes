# Déroulé : Sécuriser Docker et Kubernetes (Dawan CYB102776-F)

> **Durée :** 3 jours, **7 h de formation par jour** (9 h 00 – 12 h 30, 14 h 00 – 17 h 30), soit **21 h**. Pause déjeuner d'1 h 30 ; les courtes pauses se prennent pendant les ateliers.
> **Pédagogie :** **78 % de pratique** (objectif : au moins 70 %). Chaque cours dure au plus 25 minutes et débouche sur un atelier.
> **Ateliers :** simples, toutes les commandes sont données ; le stagiaire lit, lance, observe et répond aux questions. Les quatre livrables fil rouge sont, eux, rédigés par le stagiaire.
> **Environnement :** une machine `lab` par stagiaire (EC2, k3s), créée depuis AWS CloudShell (Atelier 00).
> **Fil rouge :** le *Campus Summer Portal* de l'Université Horizon, déployé sur **k3s** et livré par **Bitbucket Pipelines**.

---

## Ce que le déroulé prend en compte (questionnaires de positionnement)

| Constat dans les deux questionnaires | Conséquence dans la formation |
| :--- | :--- |
| Deux responsables développement, autoformés, qui administrent eux-mêmes leur cluster ; demande d'un rappel des bases | **Rappels Docker et Kubernetes pas à pas** le matin du jour 1 : chaque notion du cours est vérifiée aussitôt dans l'atelier 01 ou 02 (allers-retours de 3 à 10 min de cours) |
| Production sur **k3s** | Lab en k3s **réglages par défaut**, puis durci : chiffrement des Secrets, audit, NetworkPolicies, `registries.yaml`, kube-bench profil k3s |
| CI/CD sur **Bitbucket Pipelines** | Chaîne de contrôle (atelier 13) en `bitbucket-pipelines.yml` avec un runner auto-hébergé ; GitHub Actions en annexe |
| Helm 1-2 / 3, Terraform 0 / 3 | Helm lu et rendu (atelier 09) ; Terraform seulement **lu et scanné** (atelier 09) |
| Supervision déjà en place ; souhait de « nouveaux outils de supervision, d'alertes et de **détection d'intrusion** » | Trois ateliers dédiés : **audit, événements et Loki** (10), **métriques et alertes Prometheus / Grafana** (11), **détection d'intrusion Falco** (12) |
| « Contexte de piratage assisté par IA » | Modules 1 et 5 : attaques automatisées, exposition minimale, délai de correction |
| Intérêt 3 / 3 pour tous les thèmes | Les 5 modules ont chacun leur atelier fil rouge et leur livrable |

---

## Vue d'ensemble

| # | Atelier | Module | Durée | Livrable | Source |
| :---: | :--- | :---: | :---: | :--- | :--- |
| 00 | Créer sa machine de lab depuis CloudShell | — | 20 min | — | — |
| 01 | Rappels Docker par la pratique | Rappels | 50 min | — | — |
| 02 | Rappels Kubernetes par la pratique sur k3s | Rappels | 50 min | — | — |
| 03 | **Fil rouge M1** : analyser une architecture et lister ses risques | 1 | 45 min | `RISQUES.md` | — |
| 04 | Durcir le Dockerfile et l'exécution Docker | 2 | 60 min | — | — |
| 04bis | *Au choix* : l'atelier 04 en **version mission** (enquête, tests d'acceptation, prédictions) | 2 | 60 min | — | — |
| 05 | **Fil rouge M2** : valider l'image et la déployer : registre, barrière d'analyse, premier pipeline Bitbucket, politique d'analyse | 2 | 60 min | `POLITIQUE-ANALYSE-IMAGES.md` | — |
| 05bis | *Au choix* : l'atelier 05 en **version mission** (missions avec tests, attaque du registre, prédictions) | 2 | 70 min | `POLITIQUE-ANALYSE-IMAGES.md` | — |
| 06 | Accès au cluster : rappel RBAC, API server, comptes de service, Secrets | 3 | 40 min | — | — |
| 06bis | *Au choix* : l'atelier 06 en **version mission** (enquêtes de l'auditeur, correction validée par des tests, droits prouvés) | 3 | 70 min | — | — |
| 07 | Pods durcis et NetworkPolicies | 3 | 80 min | — | — |
| 07bis | *Au choix* : l'atelier 07 en **version mission** (enquête sur le pod d'évasion, prédictions, cloisonnement validé par des tests) | 3 | 85 min | — | — |
| 08 | **Fil rouge M3** : modèle RBAC et NetworkPolicies, imposé par Gatekeeper | 3 | 50 min | `MODELE-RBAC-NETPOL.md` | — |
| 08bis | *Au choix* : l'atelier 08 en **version mission** (interdictions prouvées par le stagiaire, prédictions sur Gatekeeper) | 3 | 55 min | `MODELE-RBAC-NETPOL.md` | — |
| 09 | Analyse statique : manifests, Helm, Terraform, SonarQube, pipeline de l'infrastructure | 4 | 50 min | — | Lab 01, Lab 02 |
| 09bis | *Au choix* : l'atelier 09 en **version mission** (prédictions sur les scanners, notes et secret trouvés par le stagiaire) | 4 | 55 min | — | — |
| 10 | Journaux de sécurité : audit et Loki | 4 | 45 min | — | Lab 03 |
| 10bis | *Au choix* : l'atelier 10 en **version mission** (enquête dans le journal d'audit, prédictions sur les traces) | 4 | 50 min | — | — |
| 11 | Supervision de sécurité : Prometheus, Grafana et alertes | 4 | 50 min | — | Lab 04, atelier 08-bis (formation DevOps) |
| 11bis | *Au choix* : l'atelier 11 en **version mission** (attaques mesurées en PromQL par le stagiaire, prédictions sur les alertes) | 4 | 65 min | — | — |
| 12 | Détection d'intrusion : Falco et alertes | 4 | 50 min | — | Lab 05 |
| 12bis | *Au choix* : l'atelier 12 en **version mission** (intrusion jouée par le stagiaire, prédictions des alertes, routage validé par des tests) | 4 | 65 min | — | — |
| 13 | **Fil rouge M4** : DevSecOps, chaîne de contrôle Bitbucket (SonarQube, Trivy, SBOM, Cosign) | 4 | 110 min | `CHAINE-CONTROLE.md` | Lab 06 |
| 13bis | *Au choix* : l'atelier 13 en **version mission** (prédictions sur la chaîne, signature vérifiée et image pirate poussée par le stagiaire) | 4 | 115 min | `CHAINE-CONTROLE.md` | — |
| 14 | **Fil rouge final M5** : audits et plan de durcissement | 5 | 90 min | `PLAN-DURCISSEMENT.md` | — |
| 14bis | *Au choix* : l'atelier 14 en **version mission** (script d'audit vérifié, quick wins prouvés par le stagiaire, prédictions) | 5 | 95 min | `PLAN-DURCISSEMENT.md` | — |

---

## Jour 1 : rappels, module 1 et module 2

| Horaire | Séquence | Type | Durée |
| :--- | :--- | :---: | :---: |
| 09:00 | Accueil, tour de table, attentes des stagiaires | Échange | 15 |
| 09:15 | **Atelier 00** : créer sa machine et s'y connecter | Pratique | 20 |
| 09:35 | Rappels Docker pas à pas, en alternance avec l'**atelier 01** (détail ci-dessous) | Cours 25 + pratique 50 | 75 |
| 10:50 | Rappels Kubernetes pas à pas, en alternance avec l'**atelier 02** (détail ci-dessous) | Cours 30 + pratique 50 | 80 |
| 12:10 | Cours, module 1 : risques, CIS, attaques assistées par IA | Cours | 20 |
| 12:30 | *Déjeuner* | | |
| 14:00 | **Atelier 03, fil rouge M1** : analyser les risques du Campus | Pratique | 45 |
| 14:45 | Cours, module 2 : images, exécution, registres, puis rappel Git et Bitbucket Pipelines | Cours | 20 |
| 15:05 | **Atelier 04** : durcir le Dockerfile et l'exécution Docker | Pratique | 60 |
| 16:05 | *Pause* (et marge) | | 25 |
| 16:30 | **Atelier 05, fil rouge M2** : valider l'image et la déployer : registre, barrière d'analyse, **premier pipeline Bitbucket** (le scan d'image à chaque push), politique d'analyse | Pratique | 60 |

Pratique : 285 min · Cours, échanges : 110 min. Le QCM du jour 1 passe au début du jour 2.

### Détail des rappels : allers-retours cours / atelier

Aucune tranche de cours ne dépasse 10 minutes : chaque slide « Pas » du support indique l'exercice où la notion se vérifie.

| Rappels Docker (75 min) | Cours | Pratique |
| :--- | :---: | :---: |
| Étape 0 de l'atelier 01, lancée pendant la présentation du plan | — | 2 |
| Vocabulaire, processus isolé, architecture, pas 1 (lancer) → exercice 1 | 10 | 12 |
| Pas 2 (publier un port) → exercice 2 | 3 | 8 |
| Pas 3 à 6 (Dockerfile, couches, build, multi-stage, exec, inspect) → exercice 3 | 8 | 16 |
| Pas 7 et 8 (volumes, limites), aide-mémoire → exercice 4 | 4 | 12 |

| Rappels Kubernetes (80 min) | Cours | Pratique |
| :--- | :---: | :---: |
| Pourquoi orchestrer, architecture, k3s, objets, pas 1 (namespaces) → étape 0 | 7 | 3 |
| Pas 2 à 4 (Pod, STATUS, describe) → exercice 1 | 5 | 10 |
| YAML, pas 5 à 8 (déclaratif, Deployment, rollout, sondes), DaemonSet → exercice 2 | 7 | 17 |
| Labels, pas 9 (Service) → exercice 3 | 3 | 10 |
| Pas 10 (NodePort, LoadBalancer, Ingress), Ingress, réseau → exercice 4 | 3 | 10 |
| Pas 11 (ConfigMap, Secret), ressources, kubeconfig, kubectl : le pont vers le module 3 | 5 | — |

Helm, Git, Bitbucket, Terraform et supervision (slides de rappel suivantes) se présentent au moment où ils servent : Git et Bitbucket juste avant le premier pipeline (atelier 05, exercice 3), Helm et Terraform au début du module 4 (atelier 09), supervision juste avant les ateliers 10 à 12.

## Jour 2 : module 3 et début du module 4

| Horaire | Séquence | Type | Durée |
| :--- | :--- | :---: | :---: |
| 09:00 | Retour sur le jour 1 et QCM du jour 1 | Évaluation | 15 |
| 09:15 | Cours, module 3 : API server, RBAC, Secrets | Cours | 25 |
| 09:40 | **Atelier 06** : rappel RBAC, accès au cluster, comptes de service, Secrets | Pratique | 40 |
| 10:20 | *Pause* (et marge) | | 30 |
| 10:50 | Cours : sécurité des pods et réseau | Cours | 10 |
| 11:00 | **Atelier 07** : pods durcis et NetworkPolicies | Pratique | 45 |
| 11:45 | *Marge* : retours sur les ateliers 06 et 07, questions | | 35 |
| 12:20 | Cours : contrôle d'admission (Gatekeeper) | Cours | 10 |
| 12:30 | *Déjeuner* | | |
| 14:00 | Cours : le modèle d'entreprise (RBAC et réseau d'un cluster partagé) | Cours | 10 |
| 14:10 | **Atelier 08, fil rouge M3** : modèle RBAC et NetworkPolicies, Gatekeeper | Pratique | 50 |
| 15:00 | *Pause* (et marge) | | 20 |
| 15:20 | Cours, module 4 : rappels Helm et Terraform, analyse statique | Cours | 15 |
| 15:35 | **Atelier 09** : manifests, chart Helm, Terraform, SonarQube, puis le **pipeline de l'infrastructure** (rouge, puis vert) | Pratique | 50 |
| 16:25 | *Marge* : retours sur les ateliers 08 et 09, questions | | 15 |
| 16:40 | Cours : centraliser les journaux | Cours | 5 |
| 16:45 | **Atelier 10** : audit de l'API server, événements et Loki | Pratique | 45 |

Pratique : 230 min · Cours, échanges, QCM : 90 min. Le QCM du jour 2 passe au début du jour 3.

## Jour 3 : fin du module 4 et module 5

| Horaire | Séquence | Type | Durée |
| :--- | :--- | :---: | :---: |
| 09:00 | Retour sur le jour 2 et QCM du jour 2 | Évaluation | 15 |
| 09:15 | Cours : superviser et détecter (métriques, alertes, appels système) | Cours | 10 |
| 09:25 | **Atelier 11** : supervision de sécurité, Prometheus, Grafana et alertes | Pratique | 50 |
| 10:15 | **Atelier 12** : Falco et alertes | Pratique | 50 |
| 11:05 | *Pause* (et marge) | | 20 |
| 11:25 | Cours : la chaîne DevSecOps avec Bitbucket (SonarQube, signature Cosign) | Cours | 10 |
| 11:35 | **Atelier 13, fil rouge M4** : chaîne DevSecOps Bitbucket Pipelines (étape 0, exercices 1 à 3 : runner, secrets SonarQube et Cosign, pipeline rouge) | Pratique | 55 |
| 12:30 | *Déjeuner* (le runner continue de tourner) | | |
| 14:00 | **Atelier 13, suite** (exercices 4 et 5 : pipeline vert, protéger `main`, livrer une image signée, livrable) | Pratique | 55 |
| 14:55 | Cours, module 5 : compromission, mises à jour, audits | Cours | 15 |
| 15:10 | **Atelier 14, fil rouge final M5** : audits et plan de durcissement | Pratique | 90 |
| 16:40 | Présentation des plans par les stagiaires (deux stagiaires) | Pratique | 20 |
| 17:00 | QCM final | Évaluation | 20 |
| 17:20 | Bilan et évaluation à chaud | Échange | 10 |

Pratique : 320 min · Cours, échanges, QCM : 80 min.

---

## Bilan

| | Pratique | Cours, échanges, QCM | Total |
| :--- | :---: | :---: | :---: |
| Jour 1 | 310 min | 110 min | 420 min (7 h) |
| Jour 2 | 330 min | 90 min | 420 min (7 h) |
| Jour 3 | 340 min | 80 min | 420 min (7 h) |
| **Total** | **980 min (16 h 20)** | **280 min (4 h 40)** | **1 260 min (21 h)** |

Soit **78 % de pratique** (objectif : au moins 70 %).

## Si le temps manque

Dans cet ordre, sans toucher aux ateliers fil rouge (livrables du programme) :

1. Atelier 02 : sauter l'exercice 4 (Secret), repris à l'atelier 06 (−10 min).
2. Atelier 11 : exercice 4 (Grafana) en démonstration au vidéoprojecteur (−10 min).
3. Atelier 12 : routage vers le webhook en démonstration (−10 min).
4. Atelier 14 : la sauvegarde de k3s en démonstration (−10 min).

## À préparer avant la session

* Dépôt stagiaire publié (https://github.com/Rym28/-Dawan-Formation-S-curit-Docker-Et-Kubernetes) : le mettre à jour avant la session.
* **SonarQube de l'usine-ci (atelier 09, jour 2)** : usine démarrée, session Learner Lab de la formatrice active toute la journée, un compte par stagiaire (prénom en minuscules), mots de passe remis en message privé.
* Vérifier les accès AWS Academy Learner Lab des stagiaires.
* Demander aux stagiaires de créer leur compte **Bitbucket Cloud** personnel avant le jour 3, **avec la vérification en deux étapes activée** : sans elle, Pipelines ne s'active pas (constaté le 12/12/2026). Rappel : l'accès SSH est `ssh.bitbucket.org`, et non plus `bitbucket.org`.
* Répéter l'environnement complet et les ateliers 05, 08 et 13 la veille (versions des charts, bases Trivy, interface Bitbucket).
