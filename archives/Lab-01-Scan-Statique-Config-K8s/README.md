# Lab 01 — Analyse statique des configurations Kubernetes

## Objectif

Un pipeline CI/CD qui pousse des images sans analyser les manifestes Kubernetes, c'est comme vérifier le contenu d'un colis sans contrôler l'adresse de livraison. L'image peut être parfaitement sécurisée — si le manifeste configure `privileged: true` ou monte `/etc/kubernetes` en hostPath, le déploiement est compromis dès le départ.

L'analyse statique des configurations Kubernetes détecte ces erreurs **avant** qu'elles n'atteignent le cluster. Kubesec et Checkov comparent chaque manifeste à une base de règles de sécurité et signalent chaque déviation.

Tu vas :
- Créer des manifestes de test (sécurisé et non sécurisé)
- Installer et utiliser Kubesec pour scorer les manifestes
- Utiliser Checkov pour une analyse multi-règles
- Intégrer les deux dans un pipeline GitHub Actions avec gate bloquant

La règle : **aucun manifeste ne doit atteindre le cluster sans avoir passé une analyse statique.**

---

## Étape 1 — Préparer l'environnement de travail

**Objectif :** créer les manifestes Kubernetes volontairement mal configurés qui serviront de cibles pour les scanners.

Crée le répertoire de travail :

```bash
mkdir -p /tmp/k8s-scan-lab && cd /tmp/k8s-scan-lab
```

Crée un manifeste **intentionnellement non sécurisé** — il servira de cible pour les scanners :

```bash
cat > deployment-bad.yaml << 'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: default
spec:
  replicas: 1
  selector:
    matchLabels:
      app: webapp
  template:
    metadata:
      labels:
        app: webapp
    spec:
      containers:
      - name: webapp
        image: nginx:latest
        securityContext:
          privileged: true
        ports:
        - containerPort: 80
YAML
```

> `privileged: true` supprime toute isolation kernel — le conteneur a accès aux périphériques de l'hôte. `nginx:latest` est un tag mutable et non reproductible.

Crée un manifeste **sécurisé de référence** — il passera le gate CI :

```bash
cat > deployment-good.yaml << 'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp-secure
  namespace: default
spec:
  replicas: 1
  selector:
    matchLabels:
      app: webapp-secure
  template:
    metadata:
      labels:
        app: webapp-secure
    spec:
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        seccompProfile:
          type: RuntimeDefault
      containers:
      - name: webapp
        image: nginx:1.25-alpine
        securityContext:
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: true
          capabilities:
            drop: ["ALL"]
        resources:
          limits:
            cpu: "200m"
            memory: "128Mi"
YAML
```

Vérifie que les deux fichiers sont présents :

```bash
ls -lh /tmp/k8s-scan-lab/
```

---

## Étape 2 — Installer Kubesec

**Objectif :** installer Kubesec, l'outil de scoring de sécurité pour les manifestes Kubernetes.

Télécharge l'archive depuis GitHub releases :

```bash
curl -sSL \
  https://github.com/controlplaneio/kubesec/releases/latest/download/kubesec_linux_amd64.tar.gz \
  -o /tmp/kubesec.tar.gz
```

Extrait l'archive :

```bash
tar xzf /tmp/kubesec.tar.gz -C /tmp/
```

Installe le binaire :

```bash
sudo mv /tmp/kubesec /usr/local/bin/kubesec
sudo chmod +x /usr/local/bin/kubesec
```

Vérifie l'installation :

```bash
kubesec version
```

---

## Étape 3 — Scanner avec Kubesec

**Objectif :** utiliser Kubesec pour obtenir un score de sécurité sur les manifestes et identifier les contrôles manquants.

Place-toi dans le répertoire de travail :

```bash
cd /tmp/k8s-scan-lab
```

Scanne le manifeste non sécurisé et observe le score brut :

```bash
kubesec scan deployment-bad.yaml
```

> Résultat attendu : un **score négatif** — `privileged: true` pénalise fortement.

Extrait le score et les points critiques pour les lire clairement :

```bash
kubesec scan deployment-bad.yaml | python3 -c "
import json, sys
data = json.load(sys.stdin)
d = data[0] if isinstance(data, list) else data
print(f'Score: {d.get(\"score\")}')
for r in d.get('scoring', {}).get('critical', []):
    print(f'  CRITIQUE: {r.get(\"selector\")} — {r.get(\"reason\")}')
"
```

Scanne le manifeste sécurisé et observe la différence :

```bash
kubesec scan deployment-good.yaml | python3 -c "
import json, sys
data = json.load(sys.stdin)
d = data[0] if isinstance(data, list) else data
print(f'Score: {d.get(\"score\")}')
print('Passed' if d.get('score', 0) > 0 else 'Failed')
"
```

<details open>
<summary><strong>Point de contrôle — Qu'indique un score négatif dans Kubesec ?</strong></summary>

Choisir la bonne réponse :

- A) Le manifeste a des erreurs de syntaxe YAML
- B) Le manifeste contient des configurations activement dangereuses — les pénalités l'emportent sur les points positifs
- C) Le manifeste utilise des fonctionnalités dépréciées

<details>
<summary>Réponse</summary>

**B — configurations activement dangereuses.**

Kubesec attribue des points positifs pour chaque bonne pratique (`runAsNonRoot`, `readOnlyRootFilesystem`...) et des points **négatifs** pour les configurations dangereuses (`privileged: true`, `hostPID`, `hostNetwork`). Un score négatif signifie que les risques l'emportent — ce manifeste ne doit pas partir en production.

</details>
</details>

---

## Étape 4 — Scanner avec Checkov

**Objectif :** utiliser Checkov pour un audit complet des manifestes Kubernetes selon les best practices de sécurité.

Installe Checkov :

```bash
pip3 install checkov
```

Scanne le manifeste non sécurisé et observe chaque check :

```bash
cd /tmp/k8s-scan-lab
checkov -f deployment-bad.yaml --framework kubernetes --compact
```

> Checkov liste chaque check avec `PASSED` ou `FAILED`, le nom de la règle, et la ligne concernée dans le YAML.

Compare les deux manifestes côte à côte :

```bash
checkov -d . --framework kubernetes --compact 2>/dev/null | tail -15
```

<details open>
<summary><strong>Point de contrôle — Quelle est la différence entre Kubesec et Checkov ?</strong></summary>

Choisir la bonne réponse :

- A) Kubesec est plus récent et remplace Checkov
- B) Kubesec produit un score numérique Kubernetes ; Checkov couvre Kubernetes, Terraform, Dockerfile et d'autres formats IaC
- C) Checkov ne supporte que les pipelines GitHub Actions

<details>
<summary>Réponse</summary>

**B — Checkov couvre de multiples formats IaC.**

Kubesec est spécialisé Kubernetes et produit un score numérique — utile comme gate CI avec un seuil. Checkov est un scanner IaC multi-format qui analyse Kubernetes, Terraform, CloudFormation, Dockerfile en un seul outil. Les deux sont complémentaires dans un pipeline.

</details>
</details>

---

## Étape 5 — Créer le dépôt et intégrer dans un pipeline CI/CD

**Objectif :** créer un dépôt GitHub, y placer les manifestes Kubernetes, configurer le workflow CI avec gate Kubesec, pousser, et observer le résultat dans GitHub Actions.

### Créer le dépôt GitHub

- Aller sur [github.com/new](https://github.com/new)
- Nom : `k8s-security-scan`
- Visibilité : Public
- Initialiser avec un README
- Cliquer **Create repository**

### Configurer Git et les credentials

Configure ton identité Git :

```bash
git config --global user.name "ton-username"
git config --global user.email "ton-email@example.com"
```

Stocke ton Personal Access Token pour ne pas le retaper à chaque push. Va sur GitHub → **Settings → Developer settings → Personal access tokens → Tokens (classic)** → **Generate new token**, coche toutes les cases, copie le token, puis :

```bash
git config --global credential.helper store
```

Édite le fichier de credentials :

```bash
nano ~/.git-credentials
```

Ajoute cette ligne (remplace les valeurs) :

```
https://ton-username:ghp_tonTokenIci@github.com
```

### Cloner et structurer le dépôt

```bash
git clone https://github.com/<TON_USERNAME>/k8s-security-scan.git
cd k8s-security-scan
mkdir k8s
```

Copie les manifestes créés à l'étape 1 :

```bash
cp /tmp/k8s-scan-lab/deployment-bad.yaml k8s/deployment-bad.yaml
cp /tmp/k8s-scan-lab/deployment-good.yaml k8s/deployment-good.yaml
```

### Créer le workflow CI

```bash
mkdir -p .github/workflows
```

Crée `.github/workflows/k8s-scan.yml` avec le contenu suivant — le pipeline est complet et entièrement commenté :

```yaml
name: Scan sécurité manifestes K8s

on:
  push:
    branches: ["main"]

jobs:
  # Job 1 : Kubesec — score numérique par manifeste, gate bloquant si score < 1
  kubesec-scan:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Installer Kubesec
        run: |
          # Télécharge le binaire depuis GitHub releases et l'installe dans /usr/local/bin
          curl -sSL https://github.com/controlplaneio/kubesec/releases/latest/download/kubesec_linux_amd64.tar.gz \
            -o /tmp/kubesec.tar.gz
          tar xzf /tmp/kubesec.tar.gz -C /tmp/
          sudo mv /tmp/kubesec /usr/local/bin/kubesec

      - name: Scanner tous les manifestes — score minimum 1
        run: |
          EXIT=0
          # Parcourt tous les fichiers .yaml du répertoire k8s/
          for f in $(find k8s -name "*.yaml"); do
            # Extrait le score numérique via python3 — score négatif = manifeste dangereux
            score=$(kubesec scan "$f" | python3 -c "
import json,sys
d=json.load(sys.stdin)
d=d[0] if isinstance(d,list) else d
print(d.get('score',0))")
            echo "$f: score=$score"
            # Bloque si le score est inférieur à 1
            if [ "$score" -lt 1 ]; then
              echo "❌ ÉCHEC: score trop bas pour $f"
              EXIT=1
            fi
          done
          exit $EXIT

  # Job 2 : Checkov — analyse multi-règles, bloque sur toute violation
  checkov-scan:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Installer Checkov
        run: pip install checkov

      - name: Scanner le répertoire k8s/
        run: |
          # Analyse tous les manifestes du répertoire k8s/ selon le framework Kubernetes
          checkov -d k8s/ \
            --framework kubernetes
```

### Pousser et observer le pipeline

```bash
git add .
git commit -m "feat: add K8s manifests + CI security scan"
git push origin main
```

Va dans **GitHub → ton dépôt → onglet Actions** et observe les deux jobs s'exécuter.

> **Résultat attendu :** le job `kubesec-scan` **échoue** sur `deployment-bad.yaml` (score négatif à cause de `privileged: true`) et **réussit** sur `deployment-good.yaml`. Le gate fonctionne.

### Corriger `deployment-bad.yaml` et repousser

Supprime `privileged: true` et remplace-le par un `securityContext` minimal :

```bash
cat > k8s/deployment-bad.yaml << 'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: default
spec:
  replicas: 1
  selector:
    matchLabels:
      app: webapp
  template:
    metadata:
      labels:
        app: webapp
    spec:
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
      containers:
      - name: webapp
        image: nginx:1.25-alpine
        securityContext:
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: false
          capabilities:
            drop: ["ALL"]
        ports:
        - containerPort: 80
YAML
```

Pousse la correction et observe que les deux manifestes passent le gate :

```bash
git add k8s/deployment-bad.yaml
git commit -m "fix: remove privileged, add securityContext"
git push origin main
```

> **Résultat attendu :** les deux jobs passent au vert — `deployment-bad.yaml` a maintenant un score positif.

---

## Ce qui vient de se passer

Tu as installé Kubesec depuis GitHub releases, scanné deux manifestes avec des profils de sécurité opposés, interprété les scores, utilisé Checkov pour une analyse multi-règles, et écrit un workflow GitHub Actions qui bloque le pipeline si un manifeste est non conforme.

---

## Points clés

- Kubesec doit être **installé** (pas disponible par défaut) — télécharger depuis GitHub releases
- Score Kubesec négatif = configurations dangereuses actives = bloquant en production
- Checkov couvre Kubernetes, Terraform, Docker et d'autres formats IaC en un seul outil
- Le gate CI doit **bloquer** (exit 1) — un rapport sans blocage n'empêche rien
- Corriger les erreurs de configuration avant le déploiement coûte 100× moins cher qu'après un incident
