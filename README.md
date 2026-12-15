# Sécuriser Docker et Kubernetes

> **Programme officiel :** [Dawan, réf. CYB102776-F](https://www.dawan.fr/formations/cybersecurite/cybersecurite-avance-cloud-devsecops/securiser-docker-et-kubernetes) (3 jours de 7 h, 21 h, 78 % de pratique)
> **Formatrice :** Rym Regaieg
> **Fil rouge :** le *Campus Summer Portal* de l'Université Horizon (Nginx, Spring Boot, PostgreSQL), déployé sur **k3s** et livré par **Bitbucket Pipelines**

---

## Démarrer

1. Lisez le [déroulé](DEROULE.md) : horaires, durée de chaque atelier, répartition pratique / apports.
2. Faites l'[Atelier 00](ateliers/00-Environnement-k3s/README.md) : il crée, depuis AWS CloudShell, votre propre machine de lab et son cluster k3s.
3. Enchaînez les ateliers dans l'ordre. Chacun est **autonome** : son étape 0 remet en place ce dont il a besoin.

## Ateliers

Toutes les commandes sont données : vous lisez, lancez, observez, et répondez aux questions. Les livrables des ateliers fil rouge sont à rédiger.

| # | Atelier | Module Dawan | Durée |
| :---: | :--- | :---: | :---: |
| 00 | [Créer sa machine de lab depuis CloudShell](ateliers/00-Environnement-k3s/README.md) | — | 20 min |
| 01 | [Rappels Docker par la pratique](ateliers/01-Rappels-Docker/README.md) | Rappels | 50 min |
| 02 | [Rappels Kubernetes par la pratique sur k3s](ateliers/02-Rappels-Kubernetes-k3s/README.md) | Rappels | 50 min |
| 03 | [**Fil rouge** : analyser une architecture conteneurisée et lister ses risques](ateliers/03-Analyser-Risques-Architecture/README.md) | 1 | 45 min |
| 04 | [Durcir le Dockerfile et l'exécution Docker](ateliers/04-Durcir-Image-Execution-Docker/README.md) | 2 | 85 min |
| 04bis | [Version **mission** de l'atelier 04 : enquête, tests d'acceptation, prédictions (au choix)](ateliers/04bis-Durcir-Image-Execution-Docker/README.md) | 2 | 85 min |
| 05 | [**Fil rouge** : valider l'image et la déployer : registre privé, barrière d'analyse, premier pipeline, politique](ateliers/05-Registre-Prive-Politique-Analyse/README.md) | 2 | 60 min |
| 05bis | [Version **mission** de l'atelier 05 : missions avec tests, attaque du registre, prédictions (au choix)](ateliers/05bis-Registre-Prive-Politique-Analyse/README.md) | 2 | 70 min |
| 06 | [Accès au cluster : API server, RBAC, comptes de service, Secrets](ateliers/06-Acces-Cluster-API-RBAC-Secrets/README.md) | 3 | 70 min |
| 06bis | [Version **mission** de l'atelier 06 : enquêtes de l'auditeur, correction validée par des tests, droits prouvés (au choix)](ateliers/06bis-Acces-Cluster-API-RBAC-Secrets/README.md) | 3 | 80 min |
| 07 | [Pods durcis et NetworkPolicies](ateliers/07-Pod-Security-NetworkPolicies/README.md) | 3 | 80 min |
| 07bis | [Version **mission** de l'atelier 07 : enquête sur le pod d'évasion, prédictions, cloisonnement validé par des tests (au choix)](ateliers/07bis-Pod-Security-NetworkPolicies/README.md) | 3 | 85 min |
| 08 | [**Fil rouge** : modèle RBAC et NetworkPolicies d'entreprise, imposé par Gatekeeper](ateliers/08-Modele-RBAC-NetPol-Gatekeeper/README.md) | 3 | 50 min |
| 08bis | [Version **mission** de l'atelier 08 : interdictions prouvées par le stagiaire, prédictions sur Gatekeeper (au choix)](ateliers/08bis-Modele-RBAC-NetPol-Gatekeeper/README.md) | 3 | 55 min |
| 09 | [Analyse statique : manifests, chart Helm, Terraform, SonarQube, pipeline de l'infrastructure](ateliers/09-Analyse-Statique-Manifests-Helm-Terraform/README.md) | 4 | 50 min |
| 09bis | [Version **mission** de l'atelier 09 : prédictions sur les scanners, notes et secret trouvés par le stagiaire (au choix)](ateliers/09bis-Analyse-Statique-Manifests-Helm-Terraform/README.md) | 4 | 55 min |
| 10 | [Journaux de sécurité : audit de l'API server et Loki](ateliers/10-Journaux-Audit-Loki/README.md) | 4 | 45 min |
| 10bis | [Version **mission** de l'atelier 10 : enquête dans le journal d'audit, prédictions sur les traces (au choix)](ateliers/10bis-Journaux-Audit-Loki/README.md) | 4 | 50 min |
| 11 | [Supervision de sécurité : Prometheus, Grafana et alertes](ateliers/11-Supervision-Prometheus-Grafana/README.md) | 4 | 50 min |
| 11bis | [Version **mission** de l'atelier 11 : attaques mesurées en PromQL par le stagiaire, prédictions sur les alertes (au choix)](ateliers/11bis-Supervision-Prometheus-Grafana/README.md) | 4 | 65 min |
| 12 | [Détection d'intrusion : Falco et alertes](ateliers/12-Detection-Falco-Alertes/README.md) | 4 | 50 min |
| 12bis | [Version **mission** de l'atelier 12 : intrusion jouée par le stagiaire, prédictions des alertes, routage validé par des tests (au choix)](ateliers/12bis-Detection-Falco-Alertes/README.md) | 4 | 65 min |
| 13 | [**Fil rouge** : DevSecOps, chaîne de contrôle avec Bitbucket Pipelines](ateliers/13-Chaine-Controle-Bitbucket-Pipelines/README.md) | 4 | 110 min |
| 13bis | [Version **mission** de l'atelier 13 : prédictions sur la chaîne, signature vérifiée et image pirate poussée par le stagiaire (au choix)](ateliers/13bis-Chaine-Controle-Bitbucket-Pipelines/README.md) | 4 | 115 min |
| 14 | [**Fil rouge final** : audits et plan de durcissement par étapes](ateliers/14-Audits-Plan-Durcissement/README.md) | 5 | 90 min |
| 14bis | [Version **mission** de l'atelier 14 : script d'audit vérifié, quick wins prouvés par le stagiaire, prédictions (au choix)](ateliers/14bis-Audits-Plan-Durcissement/README.md) | 5 | 95 min |

Les `Lab-01` à `Lab-06` de la racine (module 4) sont repris dans les ateliers 09 à 13 (le `Lab-04`, Prometheus et Grafana, dans l'atelier 11).

## Contenu du dépôt

| Chemin | Contenu |
| :--- | :--- |
| `DEROULE.md` | Déroulé minuté des 3 jours |
| `ateliers/` | Les 15 ateliers (énoncé `README.md`, fichiers de départ `starter/`, `manifests/`, `scripts/`) et `commun/campus-depart.yaml`, le déploiement **volontairement non sécurisé** du fil rouge |
| `evaluation/` | QCM formatifs des 3 jours |
| `campus-app/` | Sources de l'application fil rouge : backend, frontend, chart Helm |
| `Sécurité_Docker_Et_Kubernetes_Dawan_v2.pptx` | Support de cours |
| `Audit/` | Questionnaires de positionnement (usage formatrice) |
| `Lab-01` à `Lab-06` | Labs du module 4, repris dans les ateliers 09 à 13 |
| `archives/` | Anciennes versions des ateliers, conservées pour mémoire |

> Les fichiers marqués `# VOLONTAIREMENT NON SÉCURISÉ — démonstration` servent aux démonstrations : ne les déployez jamais ailleurs que sur votre machine de lab.
