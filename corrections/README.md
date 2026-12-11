# Déroulé formateur — Formation Kubernetes (Doussou Formation, 3 jours)

> **Confidentiel formateur.** Programme de référence : <https://www.doussou-formation.com/formation/formation-kubernetes/> (copie : `pgm/Programme-Formation-Kubernetes-Doussou.pdf`).
> Horaires : **9 h – 16 h 30**, déjeuner 12 h – 13 h, deux pauses de 15 min.

## Logique pédagogique

| Jour | Fil conducteur | Modules Doussou | Question à laquelle le stagiaire sait répondre le soir |
| :--- | :--- | :--- | :--- |
| **1. Fondamentaux** | Du conteneur au Pod, puis au Deployment | 1, début du 2 | « Comment je fais tourner et je mets à jour une application sur un cluster ? » |
| **2. Ressources et approfondissement** | Exposer, configurer, persister, limiter et contrôler les accès | fin du 2, 3, accès du 4 | « Comment je rends cette application joignable, configurable, durable et maîtrisée en ressources ? » |
| **3. Gestion, supervision et projet** | Exploiter, outiller, puis tout réinvestir | 3 (Helm), 4, 5 | « Comment je l'exploite, je la package, et je la déploie seul de bout en bout ? » |

Principes appliqués :

* **Spirale** : chaque jour réutilise l'application fil rouge *Campus Summer Portal* telle que la veille l'a laissée (starters cumulatifs).
* **Apport court, puis manipulation** : aucun exposé ne dépasse 25 min ; environ 70 % du temps est pratique.
* **Temps mort utile** : la création du cluster (environ 13 min) se déroule pendant le premier apport théorique.
* **Ancrage** : chaque matin s'ouvre sur un rappel actif (quiz oral), chaque soir se ferme sur un QCM.
* **Autonomie croissante** : guidage fort le jour 1, indices repliés les jours 2 et 3, projet en autonomie à la fin du jour 3.
* **Ressources et accès avant exploitation** : l'Atelier 07 précède l'Atelier 06 (ordre annoncé **à l'oral uniquement** ; le starter 06 part de l'état de fin 07).

Légende : 🗣️ apport ; 🛠️ atelier ; ✅ évaluation ; 🆕 contenu **à créer** pour couvrir le programme.

---

## Jour 1 — Fondamentaux : cluster, Pods, Déploiements

| Horaire | Durée | Séquence | Module |
| :--- | ---: | :--- | :---: |
| 09:00 | 30 min | Accueil, objectifs et programme, attentes, **test de positionnement (entrée)** ✅ | — |
| 09:30 | 10 min | 🛠️ Atelier 01, ex. 2, étapes 1 à 3 : Learner Lab, CloudShell, **lancement de `bootstrap`** (le cluster se crée pendant l'apport suivant) | 4 |
| 09:40 | 40 min | 🗣️ De la conteneurisation à Kubernetes ; principes ; architecture (control plane : API Server, etcd, scheduler, controller manager ; nœuds : kubelet, runtime) | 1 |
| 10:20 | 10 min | 🛠️ Atelier 01, ex. 2, étapes 4 et 5 : suivre le journal, vérifier le cluster (on y retrouve les composants de l'apport) | 1, 4 |
| 10:30 | 15 min | Pause | |
| 10:45 | 35 min | 🛠️ Atelier 01, ex. 2, étapes 6 et 7 (kubeconfig, `kubectl` sur le poste), puis ex. 1 (Minikube sur le poste) | 1, 4 |
| 11:20 | 20 min | 🗣️ CLI et API Kubernetes ; l'objet Pod ; anatomie d'un manifest YAML | 1 |
| 11:40 | 20 min | 🛠️ Atelier 02 : premiers Pods (début) | 1 |
| 12:00 | 60 min | Déjeuner | |
| 13:00 | 45 min | 🛠️ Atelier 02 (suite) : cycle de vie, `describe`, `port-forward`, `exec`, flux `--dry-run=client` | 1, 2 |
| 13:45 | 15 min | 🛠️ Atelier 02, ex. 7 : **interface graphique Lens (FreeLens)** sur Minikube | 4 |
| 14:00 | 20 min | 🗣️ Contrôleurs : ReplicaSet, Deployment, stratégies de mise à jour ; applications **à long terme** (Deployment) et **à court terme** (Job, CronJob) | 2, 3 |
| 14:20 | 25 min | 🛠️ Atelier 03 : Deployment, ReplicaSets, self-healing | 2 |
| 14:45 | 15 min | Pause | |
| 15:00 | 40 min | 🛠️ Atelier 03 (suite) : mise à l'échelle, RollingUpdate, rollback | 2, 3 |
| 15:40 | 25 min | 🛠️ Atelier 03, ex. 5 : **Job et CronJob** (rapport des candidatures, sauvegarde `pg_dump`) | 2 |
| 16:05 | 25 min | ✅ QCM Jour 1, synthèse « 3 choses retenues », questions ouvertes | — |

## Jour 2 — Ressources et approfondissement : exposer, configurer, persister, limiter

| Horaire | Durée | Séquence | Module |
| :--- | ---: | :--- | :---: |
| 09:00 | 15 min | Rappel actif du Jour 1 (quiz oral, 10 questions) | — |
| 09:15 | 15 min | 🗣️ Services : IP volatiles, ClusterIP, DNS, NodePort | 2 |
| 09:30 | 60 min | 🛠️ Atelier 04 : Services et découverte DNS | 2 |
| 10:30 | 15 min | Pause | |
| 10:45 | 20 min | 🗣️ Externaliser la configuration (ConfigMap, Secret) ; persistance (PV, PVC, **classes de stockage**) ; **StatefulSet** | 3, 2 |
| 11:05 | 55 min | 🛠️ Atelier 05 : ConfigMap et Secret | 3 |
| 12:00 | 60 min | Déjeuner | |
| 13:00 | 50 min | 🛠️ Atelier 05 (suite) : PV, PVC, crash-test de persistance PostgreSQL | 3 |
| 13:50 | 45 min | 🛠️ Atelier 05, ex. 6 et 7 : **StorageClass** (sauvegardes conservées sur un PVC dynamique) puis **StatefulSet** (bases de recette) | 3, 2 |
| 14:35 | 15 min | Pause | |
| 14:50 | 15 min | 🗣️ Réserver et limiter les ressources de calcul (requests, limits, quotas) ; utilisateurs et accès (RBAC) | 3, 4 |
| 15:05 | 35 min | 🛠️ Atelier 07 : LimitRange, ResourceQuota, ServiceAccount et RBAC | 3, 4 |
| 15:40 | 40 min | Consolidation : rattrapage des exercices en retard, questions, rappel actif du Jour 2 | — |
| 16:20 | 10 min | ✅ QCM Jour 2 | — |

## Jour 3 — Gestion, supervision et projet

| Horaire | Durée | Séquence | Module |
| :--- | ---: | :--- | :---: |
| 09:00 | 15 min | Rappel actif du Jour 2 (quiz oral) | — |
| 09:15 | 20 min | 🗣️ Surveiller un cluster : logs, événements, méthode de dépannage ; Prometheus et Grafana | 1, 4 |
| 09:35 | 55 min | 🛠️ Atelier 06 : logs, `exec`, dépannage de 2 incidents (`CrashLoopBackOff`, `OOMKilled`), Node Problem Detector | 2, 4 |
| 10:30 | 15 min | Pause | |
| 10:45 | 45 min | 🛠️ Atelier 06 (suite) : Metrics Server, Prometheus, **Grafana** | 4 |
| 11:30 | 30 min | 🗣️ Helm : chart, release, values, dépôt ; démonstration | 3 |
| 12:00 | 60 min | Déjeuner | |
| 13:00 | 60 min | 🛠️ **Atelier 08 : Helm** — explorer le chart du Campus, l'installer, le mettre à jour, revenir en arrière, y ajouter la sauvegarde | 3 |
| 14:00 | 10 min | Briefing du projet récapitulatif (binômes) | 5 |
| 14:10 | 35 min | 🛠️ **Atelier 09 : projet récapitulatif** (ancien challenge d'intégration) — déployer le Campus dans `campus-prod` en autonomie | 5 |
| 14:45 | 15 min | Pause | |
| 15:00 | 45 min | 🛠️ Atelier 09 (suite) | 5 |
| 15:45 | 15 min | Restitution des projets (2 min par binôme) | 5 |
| 16:00 | 20 min | ✅ QCM Jour 3 et **test de positionnement (sortie)** | — |
| 16:20 | 10 min | Bilan à chaud (satisfaction), remise des **attestations de participation** | — |

---

## Contenus ajoutés le 28/11/2026

| Contenu | Place | Durée | Écart du programme comblé |
| :--- | :--- | ---: | :--- |
| Job et CronJob | Atelier 03, ex. 5 | 25 min | Module 2 : « applications à court et long terme » |
| StorageClass puis StatefulSet | Atelier 05, ex. 6 et 7 | 45 min | Module 3 : « classes de stockage » ; module 2 : « StatefulSet » |
| Interface graphique Lens (FreeLens) | Atelier 02, ex. 7 (déplacé de l'Atelier 06) | 15 min | Module 4 : « interface web Kubernetes » |
| Atelier 08 : Helm | Jour 3, après-midi | 60 min | Module 3 : « introduction à Helm » ; objectif 3 |
| Atelier 09 : projet récapitulatif | Jour 3, fin d'après-midi | 80 min | Module 5 ; objectif 4 |

Reste à faire : QCM Jour 3 et QCM Jour 2 recalé sur le nouveau périmètre (`docs/evaluation.md`).
