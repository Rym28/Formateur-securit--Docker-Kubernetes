# Lab 06 — Atelier Fil Rouge : Chaîne de Contrôle de Sécurité de la Build à la Production

---

## Vue d'ensemble

Cet atelier simule un projet DevSecOps complet de bout en bout. Tu partiras d'une instance EC2 simple, déploieras l'application CyberWatch sur Kubernetes, puis construiras une chaîne CI/CD progressivement sécurisée — du pipeline naïf vers un pipeline durci avec analyse statique, scan de dépendances, scan d'images, et enforcement de sécurité Kubernetes.

**CyberWatch** est un dashboard Flask affichant en temps réel des menaces de cybersécurité simulées : score de risque, flux d'attaques, origines géographiques, timeline d'activité. C'est une application Python single-container — parfaite pour démontrer toute la chaîne DevSecOps sans la complexité de microservices.

```
Branche dev ──► Pipeline CI/CD insécurisé (point de départ)
        │
        ├── Gate SAST (Bandit)
        ├── Gate SCA (Safety)
        ├── Build Docker & Push Docker Hub
        ├── Gate Scan image (Trivy)
        ├── Déploiement Kubernetes
        └── Enforcement K8s (ServiceAccount, NetworkPolicy, Gatekeeper)
        │
        ▼
Pull Request dev → main (merge contrôlé)
        │
        ▼
Production vérifiée
```

---

## Prérequis

- Compte GitHub actif
- Compte Docker Hub — `https://hub.docker.com`
- Instance EC2 Ubuntu 22.04, `t3.large`, 50 Go (voir `00-Installation/one-shot-installation.sh`)
- MobaXterm (Windows) ou terminal SSH

---

# PARTIE 1 — L'application CyberWatch

## Objectif

Comprendre l'application avant de la conteneuriser et de la déployer. Tout le code est présenté ici — aucun fichier externe n'est requis.

---

## Architecture de CyberWatch

CyberWatch est une application Flask mono-fichier exposant :

- `/` — Dashboard dark theme (HTML/CSS/JS inline)
- `/api/threats` — flux JSON de menaces simulées
- `/api/stats` — métriques temps réel (score, sessions, rps)
- `/api/timeline` — historique 10 minutes pour le graphique
- `/health` — endpoint de liveness probe
- `/ready` — endpoint de readiness probe

---

## Étape 1.1 — Créer la structure du projet

**Objectif :** mettre en place l'arborescence du projet qui sera versionnée et déployée tout au long de ce lab.

Sur ton **poste local** (pas sur le serveur), crée le répertoire :

```bash
mkdir -p cyberwatch/templates
```

```bash
cd cyberwatch
```

---

## Étape 1.2 — Fichier `requirements.txt`

**Objectif :** définir les dépendances Python de l'application CyberWatch.

```
flask==3.0.3
gunicorn==22.0.0
```

---

## Étape 1.3 — Application Flask (`app.py`)

**Objectif :** créer l'application Flask qui servira de cible pour toute la chaîne de contrôle CI/CD.

> **Code source CyberWatch** — dépôt `hafedh049/recons` :
> ```bash
> git clone https://github.com/hafedh049/recons.git
> cat recons/app/app.py
> cat recons/app/templates/index.html
> ```

---

## Étape 1.4 — Template HTML (`templates/index.html`)

**Objectif :** créer le dashboard HTML de l'application.

Ce fichier contient le dashboard dark theme complet. Créer `templates/index.html` avec le contenu suivant :

> `recons/app/templates/index.html` — dans le dépôt `hafedh049/recons`.

---

## Étape 1.5 — Dockerfile (`Dockerfile`)

**Objectif :** écrire le Dockerfile de base (non sécurisé) que le pipeline améliorera progressivement.

Le Dockerfile utilise un build multi-étapes pour réduire la taille de l'image finale. **Compléter les champs `________` :**

```dockerfile
# ─── Build stage ──────────────────────────────────────────────────────────
FROM python:________-alpine AS builder   # quelle version Python récente ?
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ─── Runtime stage ────────────────────────────────────────────────────────
FROM python:________-alpine AS runtime   # même version que le build stage

LABEL org.opencontainers.image.title="CyberWatch"
LABEL org.opencontainers.image.description="Threat Intelligence Dashboard"

# Créer un utilisateur non-root
RUN addgroup -S appgroup && adduser -S ________ -G appgroup

WORKDIR /app

COPY --from=builder /install /usr/local
COPY --chown=________:appgroup app.py ./
COPY --chown=________:appgroup templates/ ./templates/

USER ________   # basculer vers l'utilisateur non-root

EXPOSE 8080

ENV PORT=8080

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", \
     "--threads", "2", "--timeout", "60", \
     "--access-logfile", "-", "--error-logfile", "-", "app:app"]
```

> **Indices :** utiliser Python 3.12, l'utilisateur s'appelle `appuser`. Le build multi-étapes signifie que seul ce qui est copié avec `COPY --from=builder` se retrouve dans l'image finale — les outils de build (`pip`, headers...) ne sont pas inclus.

---

## Étape 1.6 — `.dockerignore`

**Objectif :** exclure les fichiers sensibles du contexte de build Docker pour éviter leur inclusion accidentelle dans l'image.

```
__pycache__
*.pyc
.env
.git
.github
*.md
tests/
k8s/
```

---

## Étape 1.7 — Tester localement

**Objectif :** valider que l'application fonctionne correctement en local avant d'initialiser le pipeline.

```bash
pip install flask gunicorn
```

```bash
python app.py
```

Ouvre `http://localhost:8080` — le dashboard CyberWatch doit s'afficher avec les données en temps réel.

<details open>
<summary><strong>Point de contrôle</strong></summary>

Vérifie les endpoints un par un :

```bash
curl http://localhost:8080/health
```

```bash
curl http://localhost:8080/api/stats
```

```bash
curl "http://localhost:8080/api/threats?count=3"
```
Chaque endpoint doit retourner du JSON valide. Si une erreur `ModuleNotFoundError` apparaît, installe les dépendances avec `pip install flask gunicorn`.

</details>

---

# PARTIE 2 — Mise en place du pipeline CI/CD et flux de branches

## Objectif

Créer le dépôt GitHub, configurer les secrets, établir le flux `dev → main`, et déployer le premier pipeline intentionnellement insécurisé.

---

## Étape 2.1 — Créer le dépôt GitHub

**Objectif :** initialiser le dépôt GitHub qui hébergera le code et les workflows CI/CD.

1. `https://github.com` → **New repository**
2. Nom : `cyberwatch-devsecops`
3. Visibilité : **Private**
4. N'initialise pas avec un README
5. **Create repository**

---

## Étape 2.2 — Initialiser le dépôt local

**Objectif :** connecter le projet local au dépôt GitHub et configurer Git.

```bash
cd cyberwatch
git init
```

```bash
git add .
git commit -m "feat: CyberWatch threat dashboard — initial commit"
```

Lie le dépôt local au dépôt GitHub créé à l'étape précédente :

```bash
git remote add origin https://github.com/<USERNAME>/cyberwatch-devsecops.git
git branch -M main
```

```bash
git push -u origin main
```

---

## Étape 2.3 — Créer la branche dev et comprendre le flux

**Objectif :** mettre en place le flux dev → main avec protection de branche — toute modification passe par dev avant d'atteindre la production.

> **Règle fondamentale :**
>
> - Tout le travail et tous les commits se font sur la branche `dev`
> - Chaque `push` sur `dev` déclenche automatiquement le pipeline CI/CD
> - La branche `main` ne reçoit jamais de push direct — elle n'évolue que via Pull Request
> - Une PR `dev → main` ne peut être mergée que si le pipeline `dev` est entièrement vert

```bash
git checkout -b dev
git push -u origin dev
```

### Flux de travail

```
┌─────────────────────────────────────────────────────────┐
│  dev  (branche de travail)                              │
│                                                         │
│  git add . && git commit -m "..."                       │
│  git push origin dev          ← déclenche le pipeline  │
│                                         │               │
│                          ┌──────────────┴──────────┐   │
│                          ▼                         ▼   │
│                       PIPELINE FAIL          PIPELINE PASS
│                          │                         │   │
│                    Corriger le code         PR dev → main
│                    git push origin dev      (merge autorisé)
└─────────────────────────────────────────────────────────┘
```

> ⚠️ Jamais de `git push origin main` directement. Si le pipeline est rouge sur `dev`, corrige et repousse sur `dev` — ne merge pas.

Désormais :
- `dev` — reçoit tous les commits, pipeline s'exécute à chaque push
- `main` — protégée, évolue uniquement via PR après pipeline vert sur `dev`

---

## Étape 2.4 — Générer le token Docker Hub

**Objectif :** créer les credentials Docker Hub nécessaires pour que le pipeline puisse pousser les images.

1. `https://hub.docker.com` → **Account Settings → Security → New Access Token**
2. Nom : `github-actions-cyberwatch`
3. Permissions : **Read, Write, Delete**
4. Copie le token (non récupérable ensuite)

---

## Étape 2.5 — Configurer les secrets GitHub

**Objectif :** stocker les credentials sensibles (Docker Hub, Discord) dans les secrets GitHub Actions.

**Settings → Secrets and variables → Actions → New repository secret**

| Nom du secret | Valeur |
|---|---|
| `DOCKERHUB_USERNAME` | Ton nom d'utilisateur Docker Hub |
| `DOCKERHUB_TOKEN` | Token Docker Hub généré |
| `VM_HOST` | IP publique de l'instance EC2 |
| `VM_SSH_KEY` | Contenu complet du fichier `.pem` (BEGIN ... END) |
| `SNYK_TOKEN` | Token N/A |

---

## Étape 2.6 — Manifeste Kubernetes (`k8s/deployment.yaml`)

**Objectif :** créer le manifeste Kubernetes de déploiement de l'application.

Crée le répertoire et le fichier :

```bash
mkdir k8s
```

> **Manifeste Kubernetes** — dans `hafedh049/recons` : `recons/k8s/deployment.yaml`

> Remplace `DOCKERHUB_USERNAME` par ton vrai nom d'utilisateur Docker Hub.

---

## Étape 2.7 — Pipeline initial insécurisé

**Objectif :** créer un premier pipeline fonctionnel mais volontairement non sécurisé pour servir de point de départ à l'amélioration.

Crée `.github/workflows/pipeline.yaml` :

<details>
<summary><strong>Pipeline insécurisé initial (cliquer pour afficher)</strong></summary>

> **Pipeline insécurisé** — récupérer depuis le dépôt :
> ```bash
> # Dans le même dépôt cloné
cat .github/workflows/pipeline.yaml
> ```

</details>

---

## Étape 2.8 — Premier push sur dev

**Objectif :** déclencher le premier pipeline et observer son exécution dans GitHub Actions.

```bash
git add .
```

```bash
git commit -m "ci: add initial pipeline + k8s manifests"
```

```bash
git push origin dev
```

Va dans **GitHub → Actions** et observe l'exécution.

<details open>
<summary><strong>Point de contrôle — Analyse des risques</strong></summary>

Ce pipeline fonctionne. Mais il présente des risques majeurs :

**Permissions trop larges** : le `GITHUB_TOKEN` a des droits par défaut excessifs. Un job compromis pourrait modifier le code source du dépôt.

**Job unique = blast radius maximal** : build, push et déploiement partagent le même environnement. Les credentials Docker Hub et SSH sont disponibles simultanément dans le même contexte.

**Pas de validation de sécurité** : aucune analyse du code Python, aucun scan des dépendances, aucune analyse de l'image avant push.

**Tag `run_number` prévisible** : le numéro de run est incrémental et prévisible. Sans signature, impossible de prouver l'origine d'une image.

**Déploiement via SSH sur le nœud master** : la clé SSH donne un accès complet à la machine, bien au-delà de ce qui est nécessaire pour déployer.

Ces risques seront corrigés dans les parties suivantes.

</details>

---

# PARTIE 3 — Analyse et identification des risques

## Objectif

Répondre aux questions d'analyse avant d'appliquer les corrections. La réflexion précède l'outillage.

---

### Modèle de permissions

**Q : Quelles permissions minimales ce pipeline requiert-il réellement ?**

<details>
<summary><strong>Réponse</strong></summary>

| Opération | Permission requise |
|---|---|
| `actions/checkout@v4` | `contents: read` |
| Build Docker | Aucune permission GitHub |
| Push Docker Hub | Secret externe uniquement |
| SSH deploy | Secret externe uniquement |

Le pipeline n'a jamais besoin de `contents: write`, `packages: write`, ni d'aucune permission de modification du dépôt.

</details>

---

### Séparation des responsabilités

**Q : Pourquoi séparer build, scan et sign en jobs distincts ?**

<details>
<summary><strong>Réponse</strong></summary>

Chaque job s'exécute dans un runner isolé. Les secrets ne sont accessibles que dans le job qui en a besoin.

Si le job de build est compromis via une dépendance malveillante, il n'a pas accès aux credentials Docker Hub ni au token OIDC de signature — ceux-ci ne sont disponibles que dans le job `sign`, qui ne s'exécute qu'après validation complète des scans.

La séparation réduit le rayon d'impact d'une compromission à un seul job. Le déploiement est volontairement exclu du pipeline — c'est une décision humaine consciente appliquée manuellement après vérification de l'image signée.

</details>

---

### Chaîne de confiance de l'image

**Q : Comment prouver qu'une image déployée correspond exactement à un commit donné ?**

<details>
<summary><strong>Réponse</strong></summary>

En utilisant le SHA du commit comme tag d'image (`image:abc1234`) au lieu d'un numéro de run ou de `latest`. Le SHA est immuable et traçable directement dans GitHub.

Pour aller plus loin, signer l'image avec Cosign lie cryptographiquement l'identité GitHub Actions (OIDC) à l'image exacte, rendant toute falsification détectable.

</details>

---

### Sécurité Kubernetes

**Q : Que se passe-t-il si la clé SSH du pipeline est compromise ?**

<details>
<summary><strong>Réponse</strong></summary>

L'attaquant obtient un accès root à la machine qui héberge le cluster. Il peut alors :
- Modifier les workloads en cours d'exécution
- Lire tous les secrets Kubernetes
- Accéder au kubeconfig admin et contrôler le cluster entier
- Modifier le code applicatif sur le nœud

La solution est d'utiliser une identité Kubernetes dédiée avec les permissions minimales pour les déploiements, et de ne jamais passer par SSH en production.

</details>

---

# PARTIE 4 — Pipeline complet : 11 jobs de la build à la production

## Objectif

Construire le pipeline de sécurité final avec 11 jobs couvrant l'intégralité de la chaîne — analyse statique, dépendances, build, lint Dockerfile, scan manifeste Kubernetes, vulnérabilités image, SBOM, signature, smoke test, conformité politique, et notification Discord.

**Le déploiement Kubernetes ne fait pas partie du pipeline.** Les manifestes sont appliqués manuellement en Partie 8 — le pipeline s'arrête après avoir publié et signé une image de confiance.

---

## Vue d'ensemble des 11 jobs

```
sast ──────────────────────────────────────────────┐
sca  ──────────────────────────────────────────────┤
hadolint ──────────────────────────────────────────┤
kubesec ───────────────────────────────────────────┤── build ── trivy ──┐
checkov ───────────────────────────────────────────┘                            │
                                                                 sbom ──────────┤── sign ── notify
                                                                 smoke-test ────┘
```

| # | Job | Dépendances | Ce qu'il fait |
|---|---|---|---|
| 01 | `sast` | — | Bandit + Semgrep — code Python |
| 02 | `sca` | — | Safety — `requirements.txt` |
| 03 | `hadolint` | — | Lint sécurité du Dockerfile |
| 04 | `kubesec` | — | Score sécurité du manifeste K8s |
| 05 | `checkov` | — | Politique K8s multi-règles |
| 06 | `build` | 01 02 03 04 05 | Build Docker multi-stage + artefact |
| 07 | `trivy` | 06 | Scan CVE — bloque si HIGH/CRITICAL |
| 08 | `trivy-deps` | 06 | Analyse dépendances dans l'image (Trivy) |
| 09 | `sbom` | 06 | Inventaire CycloneDX + SPDX (90 j) |
| 10 | `smoke-test` | 06 | Run conteneur + test tous les endpoints |
| 11 | `sign` | 07 08 09 10 | Signature Cosign keyless OIDC |
| 12 | `notify` | 11 | Notification Discord embed |

> Le push vers Docker Hub se fait **dans le job `sign`** après signature, garantissant que seules les images signées sont publiées.

---

## Étape 4.1 — Créer le webhook Discord et configurer les secrets

**Objectif :** configurer les notifications Discord pour être alerté en temps réel du résultat de chaque pipeline.

### Créer un webhook Discord

Discord permet de recevoir des notifications automatiques depuis le pipeline GitHub Actions.

1. Ouvre **Discord** → serveur de ton choix (ou crées-en un)
2. Clic droit sur un canal texte → **Modifier le canal**
3. Onglet **Intégrations** → **Webhooks** → **Nouveau webhook**
4. Donne un nom : `CyberWatch CI` (et une icône optionnelle)
5. Clique **Copier l'URL du webhook** — elle ressemble à :
   ```
   https://discord.com/api/webhooks/123456789/AbCdEfGhIjKlMnOpQrStUvWxYz...
   ```
6. Clique **Enregistrer**

> L'URL du webhook est un secret — ne jamais la committer dans le code.

### Ajouter dans **GitHub → Settings → Secrets and variables → Actions**

**Secrets :**

| Nom | Valeur |
|---|---|
| `DISCORD_WEBHOOK_URL` | URL du webhook Discord copiée ci-dessus |

**Variables** (pas des secrets — visibles) :

| Nom | Valeur |
|---|---|
| `DISCORD_NOTIFICATIONS` | `true` |

> Pour désactiver les notifications Discord temporairement, passer `DISCORD_NOTIFICATIONS` à `false` — le job 12 sera skippé sans erreur.

---

## Étape 4.2 — Pipeline complet (`.github/workflows/pipeline.yaml`)

**Objectif :** remplacer le pipeline insécurisé par la chaîne de contrôle complète — SAST, scan image, gate, push, notification.

Remplace **entièrement** le contenu de `.github/workflows/pipeline.yaml` :

<details>
<summary><strong>Pipeline complet — 12 jobs (cliquer pour afficher)</strong></summary>

> **Pipeline sécurisé 12 jobs** — dans `hafedh049/recons` : `recons/.github/workflows/pipeline.yaml`

</details>

---

## Étape 4.3 — Commiter le pipeline complet sur dev

**Objectif :** pousser le pipeline sécurisé sur dev et déclencher la première exécution complète.

```bash
git add .github/workflows/pipeline.yaml
```

```bash
git commit -m "ci: full 12-job security pipeline — SAST+SCA+Hadolint+Kubesec+Checkov+Build+Trivy+SBOM+Smoke+Sign+Discord"
```

```bash
git push origin dev
```

---

## Étape 4.4 — Observer l'exécution dans GitHub Actions

**Objectif :** suivre l'exécution de chaque job du pipeline et comprendre le rôle de chaque étape.

Va dans **GitHub → Actions → CyberWatch — Security Pipeline**.

Le graphe d'exécution montre :

```
01 SAST ─────────────────────────────────────────────┐
02 SCA  ─────────────────────────────────────────────┤
03 Hadolint ──────────────────────────────────────────┤─► 06 Build ─► 07 Trivy ──────────┐
04 Kubesec ───────────────────────────────────────────┤              08 Trivy dep ─────┤─► 11 Sign ─► 12 Discord
05 Checkov ───────────────────────────────────────────┘              09 SBOM  ──────────┤
                                                                     10 Smoke ──────────┘
```

Les jobs 01 à 05 s'exécutent **en parallèle** — le build ne démarre que lorsqu'ils sont tous verts.
Les jobs 07 à 10 s'exécutent **en parallèle** après le build.
Le job 11 (Sign) attend que les quatre soient verts.

<details open>
<summary><strong>Point de contrôle — Temps d'exécution attendu</strong></summary>

| Phase | Jobs | Durée estimée |
|---|---|---|
| Parallèle 1 | 01+02+03+04+05 | 2 à 4 minutes |
| Build | 06 | 1 à 2 minutes |
| Parallèle 2 | 07+08+09+10 | 3 à 5 minutes |
| Sign | 11 | 1 minute |
| Notify | 12 | 10 secondes |
| **Total** | | **7 à 12 minutes** |

Si un job de la phase 1 échoue, le build ne démarre jamais — économisant temps et ressources.
Si Trivy détecte un HIGH/CRITICAL, Sign ne s'exécute jamais — l'image n'est jamais publiée.

</details>

# PARTIE 8 — Sécurité Kubernetes en profondeur

## Objectif

Sécuriser ce qui se passe après le déploiement. Le cluster doit pouvoir rejeter les workloads non conformes, limiter le mouvement latéral, et isoler les identités des workloads.

---

## Étape 8.1 — Déployer l'application manuellement (première fois)

**Objectif :** réaliser le premier déploiement Kubernetes de l'application pour valider le manifeste.

Sur l'instance EC2, crée le namespace :

```bash
kubectl create namespace production
```

Complète et applique le manifest de déploiement. **Remplis les `________` :**

```bash
kubectl apply -f - << 'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cyberwatch
  namespace: production
  labels:
    app: cyberwatch
spec:
  replicas: 1
  selector:
    matchLabels:
      app: cyberwatch
  template:
    metadata:
      labels:
        app: cyberwatch
    spec:
      automountServiceAccountToken: ________   # CyberWatch a-t-il besoin de l'API Kubernetes ?
      containers:
        - name: cyberwatch
          image: <DOCKERHUB_USERNAME>/cyberwatch:________   # quel tag utiliser ?
          ports:
            - containerPort: 8080
          livenessProbe:
            httpGet:
              path: ________   # quel endpoint de santé avons-nous créé ?
              port: 8080
            initialDelaySeconds: 15
            periodSeconds: 20
          readinessProbe:
            httpGet:
              path: ________   # même logique
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 10
---
apiVersion: v1
kind: Service
metadata:
  name: cyberwatch
  namespace: production
spec:
  selector:
    app: cyberwatch
  ports:
    - port: 80
      targetPort: 8080
      nodePort: 30080
  type: ________   # quel type de service pour exposer sur un port du nœud ?
YAML
```

> **Indices :** `automountServiceAccountToken: false` (pas d'accès API), tag `latest` à éviter en production, endpoint `/health`, type `NodePort`.

Vérifie les pods :

```bash
kubectl get pods -n production
```

Vérifie le service NodePort :

```bash
kubectl get svc -n production
```

Accède au dashboard sur `http://<IP_EC2>:30080`.

---

## Étape 8.2 — ServiceAccount dédié (moindre privilège)

**Objectif :** remplacer le ServiceAccount `default` par un SA dédié avec les droits minimaux.

CyberWatch n'a pas besoin d'accéder à l'API Kubernetes. Lui créer un ServiceAccount sans permissions :

```bash
kubectl apply -f - << 'YAML'
apiVersion: v1
kind: ServiceAccount
metadata:
  name: cyberwatch-sa
  namespace: production
automountServiceAccountToken: false
YAML
```

Mets à jour le Deployment pour utiliser ce ServiceAccount :

```bash
kubectl patch deployment cyberwatch -n production \
  --patch '{"spec":{"template":{"spec":{"serviceAccountName":"cyberwatch-sa"}}}}'
```

Vérifie que le SA ne peut pas lire les pods :

```bash
kubectl auth can-i get pods \
  --as=system:serviceaccount:production:cyberwatch-sa \
  -n production
```

> Attendu : `no`

Vérifie que le SA ne peut pas lire les secrets :

```bash
kubectl auth can-i list secrets \
  --as=system:serviceaccount:production:cyberwatch-sa \
  -n production
```

> Attendu : `no`

<details open>
<summary><strong>Point de contrôle</strong></summary>

Les deux commandes doivent retourner `no`.

CyberWatch est une application Flask qui ne parle qu'à ses propres endpoints HTTP. Elle n'a aucune raison légitime d'interroger l'API Kubernetes. En cas de compromission du pod, l'attaquant obtient un ServiceAccount qui ne peut rien faire sur le cluster.

</details>

---

## Étape 8.3 — NetworkPolicies : isolation réseau

**Objectif :** isoler l'application avec des NetworkPolicies Zero Trust — default-deny puis autorisation explicite.

CyberWatch est une application single-service. Elle expose un port HTTP et n'a pas besoin de parler à d'autres pods.

```bash
kubectl apply -f - << 'YAML'
# Bloquer tout le trafic entrant par défaut dans le namespace production
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-all-ingress
  namespace: production
spec:
  podSelector: {}
  policyTypes:
    - Ingress
---
# Autoriser uniquement le trafic externe vers CyberWatch sur le port 8080
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-external-to-cyberwatch
  namespace: production
spec:
  podSelector:
    matchLabels:
      app: cyberwatch
  policyTypes:
    - Ingress
  ingress:
    - ports:
        - protocol: TCP
          port: 8080
YAML
```

Teste l'isolation :

Lance un pod sans le label `app: cyberwatch` :

```bash
kubectl run test-isolation \
  --image=curlimages/curl:8.11.0 \
  --restart=Never \
  -n production \
  -- sh -c "curl -s --max-time 5 http://cyberwatch/health && echo OK || echo BLOQUE"
```

Attends 10 secondes puis lis les logs :

```bash
sleep 10
kubectl logs test-isolation -n production
```

> Attendu : `BLOQUE` — la NetworkPolicy `deny-all-ingress` bloque le trafic pod-à-pod.

Nettoie :

```bash
kubectl delete pod test-isolation -n production
```

<details open>
<summary><strong>Point de contrôle</strong></summary>

Le pod `test-isolation` n'a pas le label `app: cyberwatch`. La NetworkPolicy `allow-external-to-cyberwatch` n'autorise que le trafic entrant sur le port 8080 — sans restriction de source pour le NodePort (le trafic externe passe via le Service Kubernetes, pas directement entre pods).

Un curl d'un pod vers un autre pod dans le même namespace doit **échouer** grâce à `deny-all-ingress`, prouvant que les NetworkPolicies sont actives.

Si le curl réussit, vérifie que Flannel est configuré pour enforcer les NetworkPolicies (les versions récentes le supportent). Sinon, envisage de passer à Calico.

</details>

---

## Étape 8.4 — OPA Gatekeeper : contrôle d'admission

**Objectif :** déployer Gatekeeper et des politiques d'admission pour bloquer les workloads non conformes au niveau du cluster.

### Installer Gatekeeper

```bash
kubectl apply -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/release-3.14/deploy/gatekeeper.yaml

# Attendre que Gatekeeper soit Ready
kubectl get pods -n gatekeeper-system -w
```

### Politique 1 — Bloquer le tag `latest`

Crée le fichier `gatekeeper/disallow-latest.yaml`. **Complète la logique Rego :**

```yaml
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8sdisallowlatest
spec:
  crd:
    spec:
      names:
        kind: K8sDisallowLatest
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8sdisallowlatest
        violation[{"msg": msg}] {
          container := input.review.object.spec.containers[_]
          ________   # quelle fonction vérifie si une string se termine par ":latest" ?
          msg := sprintf(
            "Conteneur '%v' utilise :latest — tag versionné ou digest requis.",
            [container.name]
          )
        }
```

```yaml
---
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sDisallowLatest
metadata:
  name: disallow-latest-tag
spec:
  match:
    kinds:
      - apiGroups: ["apps"]
        kinds: ["Deployment"]
```

```bash
kubectl apply -f gatekeeper/disallow-latest.yaml
```

> **Indice Rego :** `endswith(container.image, ":latest")`

### Politique 2 — Exiger des conteneurs non-root

Crée `gatekeeper/require-nonroot.yaml`. **Complète le chemin Rego vers le securityContext :**

```yaml
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8snonroot
spec:
  crd:
    spec:
      names:
        kind: K8sNonRoot
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8snonroot
        violation[{"msg": msg}] {
          not input.review.object.spec.________.runAsNonRoot
          # quel champ du spec contient le contexte de sécurité du pod ?
          msg := "Le pod doit définir spec.securityContext.runAsNonRoot: true"
        }
```

```yaml
---
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sNonRoot
metadata:
  name: require-non-root
spec:
  match:
    kinds:
      - apiGroups: ["apps"]
        kinds: ["Deployment"]
```

```bash
kubectl apply -f gatekeeper/require-nonroot.yaml
```

> **Indice :** `spec.securityContext.runAsNonRoot`

### Politique 3 — Exiger des limites de ressources

```bash
kubectl apply -f - << 'YAML'
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8srequiredresources
spec:
  crd:
    spec:
      names:
        kind: K8sRequiredResources
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8srequiredresources
        violation[{"msg": msg}] {
          container := input.review.object.spec.containers[_]
          not container.resources.limits.cpu
          msg := sprintf("Conteneur '%v' : resources.limits.cpu obligatoire", [container.name])
        }
        violation[{"msg": msg}] {
          container := input.review.object.spec.containers[_]
          not container.resources.limits.memory
          msg := sprintf("Conteneur '%v' : resources.limits.memory obligatoire", [container.name])
        }
---
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sRequiredResources
metadata:
  name: require-resource-limits
spec:
  match:
    kinds:
      - apiGroups: ["apps"]
        kinds: ["Deployment"]
YAML
```

### Tester les politiques

```bash
# Ce déploiement doit être REJETÉ par les 3 politiques
kubectl apply -f - << 'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: bad-deploy
  namespace: production
spec:
  selector:
    matchLabels:
      app: bad
  template:
    metadata:
      labels:
        app: bad
    spec:
      containers:
        - name: bad
          image: nginx:latest
          command: ["sleep", "3600"]
YAML
```

<details open>
<summary><strong>Point de contrôle — Résultat attendu</strong></summary>

```
Error from server (Forbidden):
admission webhook "validation.gatekeeper.sh" denied the request:
[disallow-latest-tag] Conteneur 'bad' utilise :latest. Utiliser un tag versionné ou un digest sha256.
[require-non-root] Le pod doit définir spec.securityContext.runAsNonRoot: true
[require-resource-limits] Conteneur 'bad' : resources.limits.cpu obligatoire
[require-resource-limits] Conteneur 'bad' : resources.limits.memory obligatoire
```

Gatekeeper a bloqué le déploiement **avant** qu'il n'atteigne un nœud. Quatre violations simultanées ont été détectées et rapportées en une seule réponse.

C'est la démonstration du contrôle d'admission : même en cas de contournement du pipeline CI/CD, le cluster refuse les workloads non conformes.

</details>

### Mettre à jour le Deployment CyberWatch pour respecter les politiques

```bash
kubectl apply -f - << 'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cyberwatch
  namespace: production
  labels:
    app: cyberwatch
spec:
  replicas: 1
  selector:
    matchLabels:
      app: cyberwatch
  template:
    metadata:
      labels:
        app: cyberwatch
    spec:
      serviceAccountName: cyberwatch-sa
      automountServiceAccountToken: false
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        runAsGroup: 1000
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: cyberwatch
          image: <DOCKERHUB_USERNAME>/cyberwatch:latest
          ports:
            - containerPort: 8080
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities:
              drop: ["ALL"]
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "300m"
              memory: "256Mi"
          env:
            - name: PORT
              value: "8080"
          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 15
            periodSeconds: 20
          readinessProbe:
            httpGet:
              path: /ready
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 10
          volumeMounts:
            - name: tmp
              mountPath: /tmp
      volumes:
        - name: tmp
          emptyDir: {}
YAML
```

> `readOnlyRootFilesystem: true` nécessite le volume `emptyDir` pour `/tmp` car Gunicorn utilise ce répertoire.

---

# PARTIE 9 — Pull Request : fusion dev → main avec validation complète du pipeline

## Objectif

Démontrer le flux de validation complet : le code développé sur `dev` ne peut fusionner vers `main` — et donc être déployé en production — que si l'intégralité du pipeline de sécurité est vert.

---

## Étape 9.1 — Protéger la branche main

**Objectif :** configurer la protection de branche sur `main` pour que tout merge nécessite une PR avec CI verte.

Dans GitHub : **Settings → Branches → Add branch protection rule**

- **Branch name pattern** : `main`
- Coche **Require a pull request before merging**
- Coche **Require status checks to pass before merging**
- Cherche et ajoute les status checks :
  - `SAST — Bandit + Semgrep`
  - `SCA — Safety`
  - `Build Image`
  - `Image Scan — Trivy`
  - `Push to Docker Hub`
- Coche **Require branches to be up to date before merging**
- Coche **Do not allow bypassing the above settings**
- **Create**

<details>
<summary><strong>Pourquoi cette configuration est critique</strong></summary>

Sans protection de branche :
- N'importe qui avec accès au dépôt peut pousser directement sur `main`
- Le pipeline de sécurité peut être contourné
- Des images non scannées peuvent atteindre la production

Avec la protection :
- Impossible de merger sans PR
- La PR ne se merge que si tous les jobs CI passent
- Chaque déploiement production est traçable à une PR approuvée avec ses résultats de sécurité
- L'historique des décisions de sécurité est dans les PR

</details>

---

## Étape 9.2 — Mettre à jour le Dockerfile pour le hardening

**Objectif :** durcir le Dockerfile — base Alpine, utilisateur non-root — pour réduire la surface d'attaque de l'image.

Mets à jour `Dockerfile` pour refléter les bonnes pratiques :

```dockerfile
# ─── Build stage ──────────────────────────────────────────────────────────
FROM python:3.12-alpine AS builder
WORKDIR /build
RUN apk upgrade --no-cache
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ─── Runtime stage ────────────────────────────────────────────────────────
FROM python:3.12-alpine AS runtime

LABEL org.opencontainers.image.title="CyberWatch"
LABEL org.opencontainers.image.description="Threat Intelligence Dashboard — DevSecOps lab"

RUN apk upgrade --no-cache && \
    addgroup -S appgroup && \
    adduser -S appuser -G appgroup

WORKDIR /app

COPY --from=builder /install /usr/local
COPY --chown=appuser:appgroup app.py ./
COPY --chown=appuser:appgroup templates/ ./templates/

USER appuser

EXPOSE 8080

ENV PORT=8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://localhost:8080/health || exit 1

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", \
     "--threads", "2", "--timeout", "60", \
     "--access-logfile", "-", "--error-logfile", "-", "app:app"]
```

---

## Étape 9.3 — Pousser toutes les corrections sur dev

**Objectif :** pousser l'ensemble des corrections sur dev et déclencher la validation par le pipeline.

```bash
git add .
git commit -m "fix: harden Dockerfile + k8s manifests — non-root, resource limits, securityContext"
git push origin dev
```

---

## Étape 9.4 — Attendre que le pipeline dev soit entièrement vert

**Objectif :** confirmer que toutes les étapes du pipeline (SAST, scan, gate, push) passent avant de créer la PR.

Dans **GitHub → Actions**, observe la progression :

```
✅ SAST — Bandit + Semgrep
✅ SCA — Safety
✅ Build Image
✅ Image Scan — Trivy
✅ Push to Docker Hub
```

Si un job échoue, corrige le problème sur `dev` et repousse. Le pipeline doit être vert avant de créer la PR.

<details>
<summary><strong>Dépannage courant</strong></summary>

**Trivy bloque sur HIGH/CRITICAL** : mets à jour `requirements.txt` vers des versions plus récentes de Flask et Gunicorn. Ajoute `RUN apk upgrade --no-cache` dans le Dockerfile pour mettre à jour les packages Alpine.


**Le build échoue avec `ModuleNotFoundError`** : vérifie que `requirements.txt` est à la racine du projet et contient `flask` et `gunicorn`.

</details>

---

## Étape 9.5 — Créer la Pull Request

**Objectif :** ouvrir la PR dev → main qui déclenchera la validation automatique avant merge en production.

Dans GitHub : **Pull requests → New pull request**

- **base** : `main`
- **compare** : `dev`

**Titre** : `feat: CyberWatch — pipeline DevSecOps complet avec hardening K8s`

**Description** :

```markdown
## Résumé des changements de sécurité

### Pipeline CI/CD
- Restructuration en 5 jobs séparés avec permissions `contents: read`
- Gate SAST (Bandit + Semgrep) : analyse statique du code Python
- Gate SCA (Safety) : vulnérabilités dans requirements.txt
- Gate Scan image (Trivy) : aucun HIGH/CRITICAL autorisé
- Tag d'image par SHA de commit (traçabilité complète)
- Pas de CD dans le pipeline — déploiement manuel avec `kubectl set image` + SHA exact

### Dockerfile
- Build multi-étapes (builder + runtime)
- Image de base python:3.12-alpine (surface minimale)
- apk upgrade pour éliminer les CVE packages OS
- Utilisateur non-root (appuser:appgroup)
- HEALTHCHECK intégré

### Kubernetes
- ServiceAccount dédié `cyberwatch-sa` sans automount
- securityContext : runAsNonRoot, readOnlyRootFilesystem, drop ALL caps
- Resources limits : CPU 300m, Memory 256Mi
- NetworkPolicy deny-all + autorisation explicite port 8080
- OPA Gatekeeper : 3 politiques actives (latest, non-root, limits)

### Vérification
- [ ] Pipeline dev entièrement vert
- [ ] Dashboard CyberWatch accessible sur :30080
- [ ] kubectl auth can-i retourne 'no' pour cyberwatch-sa
- [ ] Gatekeeper rejette le déploiement bad-deploy
- [ ] NetworkPolicy bloque les communications inter-pods
```

Clique **Create pull request**.

---

## Étape 9.6 — Observer la validation automatique de la PR

**Objectif :** observer les status checks GitHub Actions qui bloquent ou autorisent le merge de la PR.

GitHub exécute automatiquement le pipeline sur la PR. L'interface affiche l'état de chaque check en temps réel.

Une fois tous les checks verts, le bouton **Merge pull request** devient actif.

Clique **Merge pull request → Confirm merge**.

---

## Étape 9.7 — Déployer manuellement en production

**Objectif :** après merge, déployer la version validée en production sur le cluster Kubernetes.

Après le merge, le pipeline a produit une image signée et publiée sur Docker Hub. Le déploiement est volontairement manuel — c'est une décision humaine consciente, pas une automatisation aveugle.

Sur l'instance EC2 :

Récupère le SHA du commit mergé (visible dans GitHub → commits → main) :

```bash
SHA=<sha-du-commit-merge>
```

Mets à jour l'image dans le déploiement :

```bash
kubectl set image deployment/cyberwatch \
  cyberwatch=<DOCKERHUB_USERNAME>/cyberwatch:${SHA} \
  -n production
```

Suis le rollout :

```bash
kubectl rollout status deployment/cyberwatch -n production
```

L'image doit afficher le SHA exact du commit mergé — pas `:latest`.

```bash
# Vérifier le dashboard CyberWatch en production
curl http://localhost:30080/health
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[0].address}')
echo "Dashboard : http://${NODE_IP}:30080"
```

<details open>
<summary><strong>Point de contrôle final</strong></summary>

Ce déploiement en production s'est produit uniquement parce que :

1. Le code Python a passé Bandit et Semgrep — aucune vulnérabilité bloquante
2. Les dépendances ont passé Safety — aucun HIGH/CRITICAL
3. Le Dockerfile a passé Hadolint — aucune mauvaise pratique critique
4. Le manifeste K8s a un score Kubesec positif et a passé Checkov
5. L'image a passé Trivy — aucun HIGH/CRITICAL dans les CVE
6. Le smoke test a validé tous les endpoints en conditions réelles
7. L'image a été signée par Cosign keyless — identité GitHub Actions prouvée
8. La Pull Request a été créée et tous les status checks étaient verts
9. La protection de branche a empêché tout merge sans validation
10. Le déploiement a été appliqué manuellement avec le SHA exact du commit

En parallèle, le cluster Kubernetes enforce :
- L'identité minimale (ServiceAccount `cyberwatch-sa` sans binding RBAC)
- L'isolation réseau (NetworkPolicies deny-all)
- La conformité des workloads (Gatekeeper — 3 politiques d'admission)
- Le profil de sécurité runtime (runAsNonRoot, readOnlyRootFilesystem, drop ALL caps)

La chaîne de confiance complète est documentée dans l'historique GitHub — chaque déploiement production est traçable à un commit précis, une PR documentée, 12 checks de sécurité avec leurs résultats archivés, et une signature cryptographique vérifiable.

</details>

---

# Récapitulatif : matrice de couverture de sécurité

| Menace | Outil | Job | Phase |
|---|---|---|---|
| Code Python vulnérable | Bandit | 01 SAST | Avant build |
| Secrets hardcodés | Semgrep | 01 SAST | Avant build |
| Dépendances Python avec CVE | Safety | 02 SCA | Avant build |
| Mauvaises pratiques Dockerfile | Hadolint | 03 | Avant build |
| Manifeste K8s non sécurisé | Kubesec | 04 | Avant build |
| Politique K8s non respectée | Checkov | 05 | Avant build |
| CVE dans l'image (OS + libs) | Trivy | 07 | Après build |
| CVE dans les dépendances image | Trivy container | 08 | Après build |
| Inventaire inconnu des composants | Syft SBOM | 09 | Après build |
| Comportement runtime incorrect | Smoke test | 10 | Après build |
| Authenticité de l'image | Cosign keyless | 11 | Avant push |
| Merge non validé | Protection branche | PR | Avant main |
| Tag `:latest` en production | Gatekeeper | Admission | Runtime K8s |
| Pod root | Gatekeeper + PSA | Admission | Runtime K8s |
| Pas de limits (DoS) | Gatekeeper | Admission | Runtime K8s |
| Mouvement latéral | NetworkPolicy deny-all | — | Runtime K8s |
| Token API Kubernetes exposé | ServiceAccount automount=false | — | Runtime K8s |
| Escalade RBAC | Aucun Role créé | — | Runtime K8s |
| Exécution en root | runAsNonRoot + UID 1000 | — | Runtime K8s |
| Filesystem modifiable | readOnlyRootFilesystem | — | Runtime K8s |
| Syscalls dangereux | seccompProfile RuntimeDefault | — | Runtime K8s |
| Capabilities Linux | capabilities.drop ALL | — | Runtime K8s |

## Flux final validé — 12 jobs

```
Push sur dev
    │
    ├── 01 SAST (Bandit + Semgrep) ──────────────────────────────────┐
    ├── 02 SCA (Safety deps) ─────────────────────────────────┤
    ├── 03 Hadolint (Dockerfile) ───────────────────────────────────┤
    ├── 04 Kubesec (K8s score) ────────────────────────────────────┤
    └── 05 Checkov (K8s + Dockerfile policy) ─────────────────────┤
                                                                    ▼
                                                          06 Build multi-stage
                                                                    │
                              ┌─────────────────────────────────────┤
                              ▼                 ▼                   ▼                   ▼
                    07 Trivy          08 Trivy deps      09 SBOM (Syft)    10 Smoke Test
                  [bloque H/C]                              [90 jours]      [6 endpoints]
                              └─────────────────────────────────────┘
                                                  │
                                                  ▼
                                     11 Push Docker Hub + Cosign Sign
                                      [image:SHA signée + vérifiée]
                                                  │
                                                  ▼
                                         12 Discord Notify
                                                  │
                                   Pull Request dev → main
                                  [status checks requis]
                                                  │
                                          Merge approuvé
                                                  │
                              kubectl set image (manuel sur EC2)
                                                  │
                              Runtime K8s : Gatekeeper + NetworkPolicy
                                           + ServiceAccount + securityContext
```

---

## Points clés

- Le flux `dev → PR → main` garantit que rien n'atteint la production sans validation
- Chaque gate protège contre une classe de menaces différente — aucune gate ne peut en remplacer une autre
- Gatekeeper protège le cluster même si le pipeline est entièrement contourné
- Le principe `deny-all` en réseau signifie qu'une nouvelle communication doit être explicitement autorisée
- Un ServiceAccount sans binding RBAC rend inutile tout token volé depuis un pod
## Nettoyage

```bash
# Les ressources Kubernetes de ce lab sont dans le cluster — garder si tu continues vers le module 04
# Pour nettoyer complètement :
kubectl delete namespace cyberwatch 2>/dev/null || true
kubectl delete -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/v3.14.0/deploy/gatekeeper.yaml 2>/dev/null || true
```


- La traçabilité SHA → image → PR → déploiement permet de répondre à tout incident en retrouvant exactement ce qui a été déployé et par qui
