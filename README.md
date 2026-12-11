# Sécuriser Docker et Kubernetes

> **Programme officiel :** [Dawan, réf. CYB102776-F](https://www.dawan.fr/formations/cybersecurite/cybersecurite-avance-cloud-devsecops/securiser-docker-et-kubernetes) (3 jours, 21 h, au moins 70 % de pratique)
> **Formatrice :** Rym Regaieg
> **Fil rouge :** le *Campus Summer Portal* de l'Université Horizon (Nginx, Spring Boot, PostgreSQL), déployé sur **k3s** et livré par **Bitbucket Pipelines**

---

## Démarrer

1. Lisez le [déroulé](DEROULE.md) : horaires, durée de chaque atelier, répartition pratique / apports.
2. Faites l'[Atelier 00](ateliers/00-Environnement-k3s/README.md) : il crée, depuis AWS CloudShell, votre propre machine de lab et son cluster k3s.
3. Enchaînez les ateliers dans l'ordre. Chacun est **autonome** : son étape 0 remet en place ce dont il a besoin.

## Ateliers

| # | Atelier | Module Dawan | Durée |
| :---: | :--- | :---: | :---: |
| 00 | [Préparer l'environnement : machine de lab et cluster k3s](ateliers/00-Environnement-k3s/README.md) | — | 15 min |
| 01 | [Rappels Docker par la pratique](ateliers/01-Rappels-Docker/README.md) | Rappels | 60 min |
| 02 | [Rappels Kubernetes par la pratique sur k3s](ateliers/02-Rappels-Kubernetes-k3s/README.md) | Rappels | 60 min |
| 03 | [**Fil rouge** — Analyser une architecture conteneurisée et lister ses risques](ateliers/03-Analyser-Risques-Architecture/README.md) | 1 | 60 min |
| 04 | [Durcir l'image et l'exécution des conteneurs Docker](ateliers/04-Durcir-Image-Execution-Docker/README.md) | 2 | 70 min |
| 05 | [**Fil rouge** — Registre privé, analyse d'images et politique d'analyse](ateliers/05-Registre-Prive-Politique-Analyse/README.md) | 2 | 90 min |
| 06 | [Protéger l'accès au cluster : API server, RBAC, ServiceAccounts, Secrets](ateliers/06-Acces-Cluster-API-RBAC-Secrets/README.md) | 3 | 70 min |
| 07 | [Pod Security Admission et NetworkPolicies](ateliers/07-Pod-Security-NetworkPolicies/README.md) | 3 | 75 min |
| 08 | [Contrôleurs d'admission avec Gatekeeper](ateliers/08-Controle-Admission-Gatekeeper/README.md) | 3 | 45 min |
| 09 | [**Fil rouge** — Modèle RBAC et NetworkPolicies pour un cluster d'entreprise](ateliers/09-Modele-RBAC-NetPol-Entreprise/README.md) | 3 | 60 min |
| 10 | [Analyse statique : manifests, chart Helm et Terraform](ateliers/10-Analyse-Statique-Manifests-Helm-Terraform/README.md) | 4 | 60 min |
| 11 | [Superviser la sécurité : audit logs, Falco, Loki et alertes](ateliers/11-Supervision-Securite-Audit-Falco/README.md) | 4 | 80 min |
| 12 | [**Fil rouge** — Chaîne de contrôle avec Bitbucket Pipelines](ateliers/12-Chaine-Controle-Bitbucket-Pipelines/README.md) | 4 | 75 min |
| 13 | [Audits, vulnérabilités et mises à jour](ateliers/13-Audits-Vulnerabilites-Mises-A-Jour/README.md) | 5 | 50 min |
| 14 | [**Fil rouge final** — Plan de durcissement par étapes](ateliers/14-Plan-Durcissement-Par-Etapes/README.md) | 5 | 60 min |

## Contenu du dépôt

| Chemin | Contenu |
| :--- | :--- |
| `DEROULE.md` | Déroulé minuté des 3 jours |
| `ateliers/` | Les 15 ateliers (énoncé `README.md`, fichiers de départ `starter/`, `manifests/`, `scripts/`) et `commun/campus-depart.yaml`, le déploiement **volontairement non sécurisé** du fil rouge |
| `evaluation/` | QCM formatifs des 3 jours |
| `campus-app/` | Sources de l'application fil rouge : backend, frontend, chart Helm |
| `Sécurité_Docker_Et_Kubernetes_Dawan_v2.pptx` | Support de cours |
| `Audit/` | Questionnaires de positionnement (usage formatrice) |
| `archives/` | Anciennes versions des ateliers, conservées pour mémoire |

> Les fichiers marqués `# VOLONTAIREMENT NON SÉCURISÉ — démonstration` servent aux démonstrations : ne les déployez jamais ailleurs que sur votre machine de lab.
