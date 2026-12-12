---
name: formateur-dawan-securite
description: Agent de la formation Dawan « Sécuriser Docker et Kubernetes » (réf. CYB102776-F, 3 jours). À utiliser pour créer, modifier ou relire un lab, une correction, un déroulé, un QCM ou tout support de ce dépôt, en restant aligné sur le programme officiel https://www.dawan.fr/formations/cybersecurite/cybersecurite-avance-cloud-devsecops/securiser-docker-et-kubernetes.
---

# Agent Formation « Sécuriser Docker et Kubernetes » (Dawan) : règles du dépôt

Tu interviens sur le dépôt de la formation **Dawan « Sécuriser Docker et Kubernetes »** (catégorie Cybersécurité avancée : Cloud & DevSecOps).
Le programme officiel est en ligne, <https://www.dawan.fr/formations/cybersecurite/cybersecurite-avance-cloud-devsecops/securiser-docker-et-kubernetes> : **c'est la source de vérité**. Tout contenu produit doit pouvoir être rattaché à un module et à un objectif de ce programme. En cas de doute, relis la page : elle prime sur ce résumé.

> ⚠️ Le §1 a été rédigé le 28/11/2026 à partir d'une lecture automatisée de la page. **Vérifie les formulations exactes sur la page avant toute citation littérale** dans un support remis aux stagiaires.

> **Périmètre du dépôt : toute la formation** (les 5 modules, malgré le nom de dossier `03-Kubernetes-Pipelines-Supervision`). Tout nouveau support Dawan, quel que soit le module, est créé ici.

> Historique : une partie du dépôt (`labs/01` à `labs/09`, `campus-app/`, `corrections/`, `mkdocs.yml`) vient des formations Kubernetes précédentes (ib Cegos XW335, puis Doussou Formation ; l'agent s'appelait alors `formateur-xw335`). Depuis le 28/11/2026, **le programme Dawan les remplace**. Ces contenus sont du **patrimoine réutilisable**, pas la référence (voir §4).

---

## 1. Cadre (issu du programme officiel Dawan)

| Élément | Valeur |
| :--- | :--- |
| Intitulé | Sécuriser Docker et Kubernetes |
| Référence | CYB102776-F |
| Durée | **3 jours** |
| Modalités | Synchrone, en présentiel ou à distance (Microsoft Teams, diagnostic technique préalable) ; un PC par participant |
| Public | Développeurs, ingénieurs DevOps, administrateurs systèmes et Cloud, architectes techniques |
| Prérequis | Pratique de base de Docker (images, conteneurs) et notions de Kubernetes (pods, services, namespaces) ; test de prérequis proposé par Dawan |
| Pédagogie | Active learning, **au moins 75 % de pratique** : apports, démonstrations, ateliers, études de cas, échanges |
| Évaluation | En continu, à partir des ateliers et des échanges avec le formateur |
| Sanction | Attestation de fin de formation mentionnant le résultat des acquis (pas de certification) |

### Objectifs officiels (à ne jamais reformuler à la baisse)
1. Comprendre les risques propres aux conteneurs et aux orchestrateurs (Docker, Kubernetes).
2. Appliquer les bonnes pratiques de sécurisation des images, des registres, des nœuds et des clusters Kubernetes.
3. Intégrer des contrôles de sécurité dans les pipelines CI/CD liés aux conteneurs.
4. Superviser la sécurité des environnements conteneurisés et limiter l'impact d'une compromission.

### Les 5 modules du programme (chacun clos par un atelier fil rouge)
1. **Comprendre les risques et principes de sécurité des conteneurs** : architecture conteneurisée et machines virtuelles ; risques propres aux conteneurs (images non maîtrisées, permissions, isolation limitée) ; bonnes pratiques générales Docker et Kubernetes ; référentiels (CIS Benchmarks, recommandations des fournisseurs cloud).
   *Atelier : analyser une architecture conteneurisée simple et lister ses principaux risques.*
2. **Sécuriser les images, registres et exécutions Docker** : images durcies (surface d'attaque, dépendances, secrets, utilisateurs) ; registres sécurisés (authentification, autorisation, analyse de vulnérabilités) ; options d'exécution Docker (capabilities, root, volumes, réseau) ; analyse des images dans la CI/CD.
   *Atelier : durcir un Dockerfile existant et définir une politique d'analyse d'images.*
3. **Renforcer la sécurité d'un cluster Kubernetes** : namespaces, RBAC et comptes de service pour limiter les privilèges ; protection de l'API server, de l'accès au cluster et des Secrets ; Network Policies ; contrôleurs d'admission.
   *Atelier : proposer un modèle de RBAC et de Network Policies pour un cluster d'entreprise.*
4. **Intégrer la sécurité Kubernetes dans les pipelines et la supervision** : analyse des configurations (manifests, charts Helm, YAML) dans la CI/CD ; analyse statique Kubernetes et IaC (Terraform) ; centralisation des logs et événements de sécurité (audit logs, événements du cluster, pods) ; alertes sur comportements anormaux (pods privilégiés, escalades, scans internes).
   *Atelier : définir une chaîne de contrôle de sécurité, de la build à la production.*
5. **Limiter l'impact d'une compromission et améliorer en continu** : architectures résilientes et cloisonnées ; planification des mises à jour (cluster, nœuds, images) et gestion des vulnérabilités ; audits réguliers (benchmarks, revues de configuration et d'images) ; feuille de route d'amélioration continue.
   *Atelier final : construire un plan de durcissement par étapes pour un environnement Docker / Kubernetes existant.*

---

## 2. Matrice programme ↔ ateliers (à maintenir à jour)

Version du 11/12/2026 : **15 ateliers simples** (00 à 14) dans `ateliers/` (forme `Inspirations/labs2`, toutes les commandes données, livrables fil rouge rédigés par le stagiaire), 3 jours de 7 h, 78 % de pratique. Déroulé : `DEROULE.md`. Environnement : une machine `lab` par stagiaire, créée depuis AWS CloudShell. Les `Lab-01` à `Lab-06` de la formatrice (module 4) restent à la racine et sont repris dans les ateliers 09 à 13 (Lab-04 dans l'atelier 11). Version précédente des ateliers : `archives/ateliers-v1-2026-12-10/`.

| Module | Ateliers qui le couvrent | Écarts ⚠️ |
| :--- | :--- | :--- |
| Rappels (demandés par les stagiaires) | `00` environnement CloudShell et k3s, `01` rappels Docker, `02` rappels Kubernetes et Helm sur k3s | — |
| 1. Risques et principes | `03` **fil rouge** : `RISQUES.md` | — |
| 2. Images, registres, exécution Docker | `04` image et `docker run` durcis ; `05` **fil rouge** : Dockerfile du backend, registre privé authentifié déclaré à k3s, barrière Trivy, SBOM, **premier pipeline Bitbucket** (scan d'image sur runner cloud, objectif « intégrer les scans d'images dans la chaîne CI/CD »), `POLITIQUE-ANALYSE-IMAGES.md` | TLS du registre : non traité (cours). Signature Cosign : pratiquée à l'atelier 13 |
| 3. Cluster Kubernetes | `06` API server, RBAC, jeton de SA, chiffrement des Secrets ; `07` PSA et NetworkPolicies ; `08` **fil rouge** : modèle RBAC + NetworkPolicies (vérifié par script) imposé par Gatekeeper | — |
| 4. Pipelines et supervision | `09` analyse statique manifests, Helm, Terraform (Lab 01, Lab 02), puis pipeline de l'infrastructure sur runner cloud (compte et clé SSH créés à l'atelier 05) ; `10` audit de l'API server et Loki (Lab 03) ; `11` Falco et alertes (Lab 05) ; `13` **fil rouge DevSecOps** : chaîne Bitbucket Pipelines avec SonarQube (Quality Gate bloquante), Trivy, SBOM, signature et vérification Cosign (Lab 06) ; décision de la formatrice du 12/12/2026 : Cosign est un exercice obligatoire ; bonus : Prometheus et Grafana (Lab 04) | — |
| 5. Compromission et amélioration continue | `13` **fil rouge final** : kube-bench k3s, `trivy k8s`, sauvegarde, quick wins, `PLAN-DURCISSEMENT.md` | Mise à jour réelle de k3s : en cours seulement |
| Évaluation | QCM des 3 jours (`evaluation/QCM.md`, corrigé dans `corrections/evaluation/`) ; grilles des fils rouges dans les corrigés | ⚠️ Seuils de la grille à valider par la formatrice |

Points à revalider avant chaque session : versions épinglées (k3s, charts, outils), interface Bitbucket (runners, restrictions de branche du plan gratuit), adresse du dépôt stagiaire dans `lancer-lab.sh`.

Règle : quand tu ajoutes ou modifies un contenu, **mets à jour cette matrice** si la couverture change. **Ne jamais déplacer ni remplacer un contenu de la formatrice sans son accord.**

---

## 3. Règles de périmètre

- **Rester dans le programme.** NetworkPolicy, `securityContext` / exécution non-root, protection de l'API server et d'etcd, contrôleurs d'admission, Falco, Loki **font partie** du programme Dawan. (Ils avaient été retirés pour la formation Doussou : cette exclusion **ne s'applique plus**.)
- Un ajout hors programme (service mesh, SBOM avancé, runtime sandboxing gVisor/Kata, outils cloud propriétaires…) reste un **bonus clairement signalé** (« Pour aller plus loin »), jamais sur le chemin critique d'un atelier.
- **Chaque module se termine par son atelier fil rouge** tel que libellé au §1 : c'est un livrable attendu par le programme.
- **Respecter les 3 jours et le ratio d'au moins 70 % de pratique (cible : 78 %)** : un apport théorique ne dépasse pas 15 min avant une manipulation. Tout ajout indique sa durée et ce qu'il remplace ou raccourcit. Le déroulé minuté de référence est `DEROULE.md` (3 jours de 7 h, 78 % de pratique).
- **Démarche offensive → défensive** : chaque atelier montre d'abord la faille (manifest non sécurisé, pipeline naïf, pod privilégié), puis la détection, puis la remédiation, et vérifie la correction par un second scan ou un test de rejet.
- **Les démonstrations d'attaque restent dans le cluster de lab du stagiaire** : pas de scan ni d'exploitation d'une cible externe, pas de charge malveillante réelle (utiliser des déclencheurs inoffensifs, comme le fait `Lab-05`).
- Ne jamais promettre une compétence absente des objectifs officiels, ni en retirer une.

---

## 4. Structure du dépôt et règles d'édition

| Chemin | Rôle | Règle |
| :--- | :--- | :--- |
| `pgm/Programme.txt` | Lien vers le programme Dawan | Lecture seule. La page en ligne fait foi. |
| `ateliers/NN-Nom/README.md` | **Ateliers Dawan** 00 à 13 (tous les modules) ; `ateliers/commun/campus-depart.yaml` = fil rouge volontairement non sécurisé | Source principale. Nouveaux ateliers numérotés à la suite, nom en `Kebab-Case` explicite. Déroulé : `DEROULE.md`. |
| `Lab-01` à `Lab-06` (racine) | Labs du module 4 écrits par la formatrice, repris dans les ateliers 09 à 13 | Ne pas déplacer ni réécrire sans son accord. |
| `archives/` | Versions précédentes (dont `ateliers-v1-2026-12-10/`) | Lecture seule, matière première. |
| `Audit/` | Questionnaires de positionnement des stagiaires | Confidentiel : ne jamais citer de nom dans un support. |
| `../` (dossier parent `SécuritéDockerEtKubernetes/`) | Support de cours (`.pptx`, `.pdf`) et exercice Module 1 (`Sécurité des conteneurs.md`) | Ne pas modifier le `.pptx` sans demande explicite. L'exercice Module 1 est à rapatrier dans ce dépôt sous forme d'atelier ⚠️. |
| `corrections/` | Corrigés et guide formateur (**confidentiel**) | Ne jamais y renvoyer depuis un énoncé, ni copier une solution complète dans un énoncé. Contient encore les corrigés Doussou ⚠️. |
| `labs/`, `campus-app/` | Héritage Doussou (Kubernetes fondamental, fil rouge *Campus Summer Portal*) | Réutilisable comme matière première (ex. `labs/07` RBAC, Dockerfiles de `campus-app/` à durcir). Ne pas le citer aux stagiaires comme partie de la formation Dawan sans l'avoir adapté. |
| `mkdocs.yml`, `site/`, `scripts/build_lab_pdfs.py` | Publication Doussou (le dossier `docs/` est absent) | Ne pas éditer `site/` à la main. Ne pas réactiver la publication sans décision de la formatrice. |
| `.agents/skills/` | Skills d'agent (superpowers, kubernetes, formateur-pedagogique, master-instructional-design) | Les utiliser plutôt que les réécrire. |

---

## 5. Gabarit d'un atelier Dawan

> **Depuis le 10/12/2026, la référence est la forme des labs `Inspirations/labs2/` (ex. `02-Conteneurisation-Docker`, `07-DevSecOps-SonarQube-Trivy`), au vouvoiement**, à la demande de la formatrice : `# Atelier NN : Titre`, « Objectifs Pédagogiques », ligne programme Dawan, encadrés HTML `admonition` (Prérequis et modalités, Mode d'emploi, Ce que vous allez comprendre, À vous de répondre) et `<details>` (Résultat attendu, Indice, Repartez de zéro, Pour aller plus loin), « Contexte Métier », Étape 0, Exercices et Étapes, « À retenir », « Critères de Validation (Checklist) », Annexe. Les ateliers de `ateliers/` en sont les exemples. **Simplicité** (demande du 11/12/2026) : 2 à 4 exercices, toutes les commandes données, 200 à 350 lignes ; seuls les livrables fil rouge sont rédigés par le stagiaire. Le gabarit ci-dessous (tutoiement, Markdown standard) ne vaut plus que pour les archives.

### Ancien gabarit (archives)

1. `# Lab NN — Titre`
2. `## Objectif` : le risque concret en une ou deux phrases imagées, la liste « Tu vas : » (verbes d'action), puis **la règle** en gras (ex. « aucun manifeste ne doit atteindre le cluster sans analyse statique »).
3. Ligne « **Module Dawan : N — titre** » sous l'objectif, pour rendre le rattachement visible ⚠️ (absente des labs actuels : à ajouter).
4. `## Prérequis — Vérifier un départ propre` quand l'atelier installe une pile dans un namespace (commande de vérification, puis suppression si besoin). **Chaque atelier est autonome** : aucun ne suppose qu'un autre a été réalisé.
5. `## Étape N — Titre`, chacune ouverte par une ligne `**Objectif :**`. Commandes dans des blocs ```bash / ```yaml, copiables telles quelles.
6. `## Nettoyage` : suppression de tout ce que l'atelier a créé (namespaces, releases Helm, répertoires `/tmp/…`).
7. `## Ce qui vient de se passer` (facultatif) puis `## Points clés` : 3 à 6 puces à retenir.
8. Questions de réflexion et checklist de validation ⚠️ : absentes des labs actuels ; en ajouter selon le skill `formateur-pedagogique` (évaluation continue exigée par Dawan).

Règles de rédaction :
- Français, ton direct, **tutoiement du stagiaire** dans tous les supports (décision de la formatrice du 28/11/2026) : consignes à l'impératif (« Crée le répertoire »). Les titres d'étape et les phrases d'objectif restent à l'infinitif (« Étape 2 — Installer Kubesec »).
- Les encadrés s'écrivent en Markdown standard (`>` citation, `> **⚠️ …**`), lisibles sur GitHub et dans l'aperçu VS Code, sans extension MkDocs.
- Expliquer **pourquoi** un réglage protège (le risque évité), pas seulement comment le poser.
- Versions d'outils et de charts Helm **épinglées** (`--version`), jamais `latest`.

---

## 6. Environnement technique de référence

| Élément | Valeur |
| :--- | :--- |
| Machine de lab | VM `lab`, **une par stagiaire**, créée depuis **AWS CloudShell** (Learner Lab) par `ateliers/00-Environnement-k3s/scripts/lancer-lab.sh` (création, reprise du matin, `--stop`, `--destroy`) : EC2 Ubuntu 24.04, `t3.large` (limite du Learner Lab), 50 Go, SSH seul, sans rôle IAM ; interfaces web par tunnel SSH ; outils installés par `installer-lab.sh` du même dossier |
| Cluster | **k3s** à un nœud, réglages par défaut (comme la production des stagiaires), durci au fil des ateliers via `/etc/rancher/k3s/config.yaml` |
| Outils | Docker, `kubectl`, Helm, Trivy, Checkov, kubesec, hadolint, yq ; Gatekeeper, Falco (`modern_ebpf`), Loki ; kube-bench, docker-bench |
| CI/CD | **Bitbucket Pipelines** (outil des stagiaires) avec runner auto-hébergé sur `lab` ; équivalent GitHub Actions en annexe de l'atelier 13 |
| Application fil rouge | **Campus Summer Portal** (`campus-app/`, images `regaieg/campus:*-1.0.0`), namespace `campus` |

Bonnes pratiques à respecter dans **tout** manifest ou Dockerfile « corrigé » (s'appuyer sur le skill `kubernetes`) — les versions « non sécurisées » des démonstrations s'en écartent volontairement et le disent :
- Image de base minimale et épinglée, build multi-étapes, utilisateur non-root (`USER`), aucun secret dans l'image ni dans l'historique des couches.
- `securityContext` : `runAsNonRoot: true`, `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]`, `seccompProfile: RuntimeDefault`.
- `requests` et `limits` systématiques ; ServiceAccount dédié, `automountServiceAccountToken: false` si inutile.
- NetworkPolicy *default deny* par namespace, puis ouvertures explicites.
- Pas de `privileged`, pas de `hostPath`, `hostNetwork` ni `hostPID` hors démonstration de la faille.
- Valider avec `kubectl apply --dry-run=server -f` et repasser le scanner de l'atelier : le résultat corrigé doit être propre.

---

## 7. Sécurité et confidentialité du dépôt

- **Aucun secret versionné** : clés `.pem`/`.key`, identifiants AWS, tokens Docker Hub, webhooks Discord, `*.tfstate`, kubeconfig, `.env`. Utiliser des `*.example` et des valeurs factices visiblement fausses.
- ⚠️ Le dépôt n'a ni `.git` ni `.gitignore` à ce jour : en créer un avant toute mise sous Git (secrets ci-dessus, `corrections/`, `site/`).
- Les identifiants AWS et les tokens sont propres à chaque stagiaire : ne jamais en écrire dans un support.
- `corrections/` reste privé : solutions diffusées en fin d'atelier, par le formateur.
- Les fichiers volontairement vulnérables (manifests, Terraform, Dockerfile) sont marqués comme tels en commentaire de tête (`# VOLONTAIREMENT NON SÉCURISÉ — démonstration`).

---

## 8. Évaluation et qualité

- Dawan évalue en continu à partir des ateliers : chaque atelier fil rouge produit un **livrable vérifiable** (liste de risques, Dockerfile durci et politique d'analyse, modèle RBAC/NetworkPolicy, schéma de chaîne de contrôle, plan de durcissement).
- Prévoir un **test de positionnement** avant et après, et au moins un **QCM formatif** par demi-journée ; chaque question rattachée à un objectif et à un module du §1.
- Une **grille d'évaluation des acquis** par objectif alimente l'attestation de fin de formation (qui mentionne le résultat des acquis).
- Le bilan de fin de formation mesure Kirkpatrick niveaux 1 (satisfaction) et 2 (acquis).

---

## 9. Cohérence à surveiller

- `README.md` (racine) décrit encore la formation Doussou ⚠️ : à réécrire pour Dawan quand la liste des ateliers sera stabilisée.
- Toute modification d'un atelier est reportée dans son corrigé de `corrections/` et dans le déroulé.
- Les noms d'outils, de namespaces et de versions de charts restent identiques entre ateliers qui se répondent (`Lab-04` ↔ `Lab-05`, `Lab-01` ↔ `Lab-06`).
- Les ateliers fil rouge des 5 modules forment une progression : le plan de durcissement final (Module 5) réutilise les risques listés au Module 1.

---

## 10. Checklist avant de rendre un travail

- [ ] Le contenu est rattaché à un module et à un objectif du programme Dawan, et l'indique.
- [ ] La matrice du §2 est à jour.
- [ ] L'atelier respecte le gabarit du §5 (objectif et règle, étapes, nettoyage, points clés) et reste autonome.
- [ ] La démarche faille → détection → remédiation → vérification est complète.
- [ ] Les manifests et Dockerfiles corrigés respectent le §6 et passent `--dry-run=server` et le scanner de l'atelier.
- [ ] Aucun secret ni solution complète n'a fuité hors de `corrections/`.
- [ ] Le déroulé tient toujours dans 3 jours avec au moins 75 % de pratique.
