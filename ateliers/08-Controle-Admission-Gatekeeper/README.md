# Atelier 08 : Contrôleurs d'admission, imposer les règles avec Gatekeeper

### Objectifs Pédagogiques :
* **Situer** les contrôleurs d'admission dans le trajet d'une requête vers l'API server (authentification, autorisation, mutation, validation, etcd).
* **Installer** OPA Gatekeeper par Helm (version épinglée) en exemptant les namespaces système.
* **Appliquer** trois politiques utiles au Campus : tag `latest` interdit, requests/limits obligatoires, registres autorisés.
* **Écrire** vous-même une Constraint et la **tester** par un rejet (`kubectl apply`, puis `--dry-run=server`).
* **Conduire** le déploiement d'une politique sans casse : `dryrun` → audit des violations existantes → `warn` → `deny`.

> Programme Dawan CYB102776-F : Module 3 « Renforcer la sécurité d'un cluster Kubernetes » (contrôleurs d'admission) · Objectifs 2 et 3 · Durée : 45 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`. Helm v3.16.4 et `yq` sont installés.
* **Atelier autonome :** l'étape 0 redéploie le Campus « tel qu'en production » (`campus-depart.yaml`) dans le namespace `campus` et vérifie qu'aucun Gatekeeper ne traîne d'un essai précédent.
* **Accès Internet** depuis `lab` : le chart Helm de Gatekeeper et ses images sont téléchargés.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **PC (PowerShell)** ou **Terminal `lab`**.

</div>

---

## Contexte Métier

À l'atelier 07, l'équipe de l'Université Horizon a posé Pod Security Admission et des NetworkPolicies. Mais lundi dernier, un développeur pressé a poussé en production un `campus-backend:latest` reconstruit la veille, avec une dépendance différente de celle testée en recette ; un autre a copié un exemple trouvé sur un forum, qui tirait une image d'un compte Docker Hub inconnu au nom presque identique à `regaieg`. Ni le scan CI ni PSA ne regardent **d'où vient l'image** ni **son tag**.

L'équipe décide d'ajouter au cluster un **contrôleur d'admission programmable** : OPA Gatekeeper. Les robots d'attaque pilotés par IA publient chaque jour des images piégées aux noms trompeurs (*typosquatting*) : la règle doit être appliquée par le cluster lui-même, quel que soit le chemin du déploiement (pipeline Bitbucket, `kubectl` d'un poste, Helm).

```text
 kubectl / Helm / runner Bitbucket
            │  kubectl apply -f deployment.yaml
            ▼
 ┌──────────────────────────── API server k3s ────────────────────────────┐
 │ Authentification → Autorisation (RBAC) → Mutating → Validating ──────► etcd
 │                                                       │   ▲            (SQLite
 │                                                       ▼   │ refus 403   sur k3s)
 │                                              Gatekeeper (webhook)       │
 └────────────────────────────────────────────────────────────────────────┘
```

| Politique | Risque évité | Mode à la fin de l'atelier |
| :--- | :--- | :--- |
| 1. Tag explicite, `latest` interdit | Image différente de celle testée, rollback impossible, CVE inconnue | `deny` |
| 2. Registres autorisés | Image piégée (typosquatting, compte Docker Hub inconnu) : attaque de la chaîne d'approvisionnement | `deny` (vous l'écrivez) |
| 3. Requests/limits obligatoires | Un conteneur affame le nœud unique : déni de service de tout le cluster | `warn` (les manifests ne sont pas encore corrigés) |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **Tout est donné** pour l'installation et les politiques 1 et 3 : lancez les commandes, puis lisez les tableaux qui expliquent chaque ligne.
* **C'est vous qui écrivez** à l'exercice 4 : une liste vous dit ce qu'il faut obtenir ; les encadrés **« Indice »** (repliés) donnent une piste, jamais la réponse. Cherchez d'abord.
* Les encadrés **« Résultat attendu »** montrent ce que votre terminal doit afficher : ouvrez-les **après** avoir lancé les commandes.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer le cluster

**À faire :** connectez-vous à `lab`.

**PC (PowerShell)**

```bash
# Ouvre un terminal sur la machine de lab
ssh lab
```

**À faire :** vérifiez le cluster, redéployez le Campus de départ et assurez-vous que Gatekeeper n'est pas déjà installé.

**Terminal `lab`**

```bash
# Le nœud doit être Ready
kubectl get nodes
# Déploie (ou remet à l'identique) le Campus « tel qu'en production », volontairement non sécurisé
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Attend que les trois Deployments soient disponibles (le backend met environ une minute)
kubectl -n campus wait deploy --all --for=condition=Available --timeout=180s
# Aucune release Gatekeeper ne doit apparaître
helm list -A | grep -i gatekeeper || echo "Gatekeeper absent : départ propre"
# Dossier de travail de l'atelier
mkdir -p ~/gatekeeper && cd ~/gatekeeper
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME   STATUS   ROLES                  AGE   VERSION
lab    Ready    control-plane,master   1d    v1.32.3+k3s1
...
deployment.apps/campus-backend condition met
deployment.apps/campus-frontend condition met
deployment.apps/campus-postgres condition met
Gatekeeper absent : départ propre
```

</details>

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé, ou Gatekeeper présent)</strong></summary>

**À faire :** supprimez les politiques, désinstallez Gatekeeper et ses CRD, puis reprenez l'étape 0.

**Terminal `lab`**

```bash
# Supprime les templates (et donc les types de Constraints qu'ils ont créés)
kubectl delete constrainttemplates --all --ignore-not-found
# Désinstalle la release Helm
helm uninstall gatekeeper -n gatekeeper-system --ignore-not-found
# Supprime les CRD de Gatekeeper (Helm ne les supprime pas)
kubectl delete crd -l gatekeeper.sh/system=yes --ignore-not-found
# Supprime le namespace
kubectl delete namespace gatekeeper-system --ignore-not-found
# Supprime le dossier de travail
rm -rf ~/gatekeeper
```

</details>

---

## Exercice 1 : Installer Gatekeeper

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Où un contrôleur d'admission intervient, et pourquoi il voit **toutes** les requêtes, quel que soit l'outil qui les envoie.
* Gatekeeper est un **webhook de validation** : l'API server lui demande son avis avant d'écrire dans etcd.
* Un contrôleur d'admission mal réglé peut bloquer le cluster lui-même : on **exempte** les namespaces système.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : le trajet d'une requête dans l'API server</strong></p>

```text
 kubectl apply ──► ① Authentification ─► ② Autorisation ─► ③ Admission MUTATING ─► ④ Validation ─► ⑤ Admission VALIDATING ─► ⑥ etcd
                   « qui êtes-vous ? »    « avez-vous le     modifie l'objet         du schéma       accepte ou refuse          (SQLite
                   certificat, jeton      droit ? » (RBAC)   (valeurs par défaut,    (champs connus)  l'objet FINAL              sur k3s)
                   de ServiceAccount                         LimitRange, injection)                   (PSA, Gatekeeper…)
                         │ 401                 │ 403                                                       │ 403
```

| Étape | Question posée | Exemples | Vu à l'atelier |
| :--- | :--- | :--- | :--- |
| ① Authentification | Qui envoie la requête ? | certificat client du kubeconfig, jeton de ServiceAccount | 06 |
| ② Autorisation | Cette identité a-t-elle le droit de faire ce **verbe** sur cette **ressource** ? | RBAC (`Role`, `RoleBinding`) | 06 |
| ③ Admission *mutating* | Faut-il **compléter** l'objet ? | `LimitRange` (valeurs par défaut), `ServiceAccount` par défaut, webhooks de mutation | — |
| ⑤ Admission *validating* | L'objet **final** respecte-t-il les règles ? | Pod Security Admission (intégré), **Gatekeeper**, Kyverno (webhooks) | 07, **08** |
| ⑥ Persistance | L'objet est écrit, les contrôleurs le voient | etcd / SQLite | 06 |

Deux points de sécurité :

* RBAC répond à « **qui** a le droit de créer un Deployment ? ». L'admission répond à « **ce** Deployment-là est-il acceptable ? ». Un administrateur légitime peut tout à fait créer un pod dangereux : seule l'admission l'en empêche.
* La mutation passe **avant** la validation : Gatekeeper juge l'objet tel qu'il sera écrit, valeurs par défaut comprises.

Gatekeeper fonctionne avec deux objets :

| Objet | Rôle | Analogie |
| :--- | :--- | :--- |
| `ConstraintTemplate` | La **logique**, écrite en Rego (le langage d'OPA), et la déclaration d'un **nouveau type** d'objet | Le texte d'une loi |
| Constraint (du type créé par le template) | **Où** et **comment** appliquer la logique : types d'objets, namespaces, paramètres, `enforcementAction` | Le décret d'application |

</div>

### Étape 1 : Installer le chart Helm

**À faire :** ajoutez le dépôt Helm de Gatekeeper et installez la version **3.20.1**, réduite à une seule réplique (nœud unique).

**Terminal `lab`**

```bash
# Déclare le dépôt officiel des charts Gatekeeper
helm repo add gatekeeper https://open-policy-agent.github.io/gatekeeper/charts
# Met à jour l'index des charts
helm repo update gatekeeper
# Installe Gatekeeper 3.20.1 dans son propre namespace
helm install gatekeeper gatekeeper/gatekeeper \
  --namespace gatekeeper-system --create-namespace \
  --version 3.20.1 \
  --set replicas=1 \
  --set auditInterval=30
# Attend que le contrôleur (webhook) et l'audit soient prêts
kubectl -n gatekeeper-system rollout status deploy/gatekeeper-controller-manager --timeout=180s
kubectl -n gatekeeper-system rollout status deploy/gatekeeper-audit --timeout=180s
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `--version 3.20.1` | épingle la version du chart (et donc de Gatekeeper) : la même installation demain qu'aujourd'hui |
| `--set replicas=1` | une seule copie du webhook au lieu de 3 : suffisant sur un nœud unique (en production, gardez au moins 2 répliques : voir les questions) |
| `--set auditInterval=30` | l'audit repasse sur les objets existants toutes les 30 s au lieu de 60 s, pour l'atelier |
| `gatekeeper-controller-manager` | le **webhook** : répond à l'API server à chaque création ou modification |
| `gatekeeper-audit` | l'**audit** : relit périodiquement les objets déjà présents et range les violations dans la Constraint |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME: gatekeeper
NAMESPACE: gatekeeper-system
STATUS: deployed
REVISION: 1
deployment "gatekeeper-controller-manager" successfully rolled out
deployment "gatekeeper-audit" successfully rolled out
```

</details>

### Étape 2 : Exempter les namespaces système

**À faire :** affichez puis appliquez la configuration d'exemption.

**Terminal `lab`**

```bash
# Raccourci vers les manifests de l'atelier
M=~/formation/ateliers/08-Controle-Admission-Gatekeeper/manifests
# Affiche la configuration d'exemption
cat $M/config-exemptions.yaml
# L'applique
kubectl apply -f $M/config-exemptions.yaml
# Regarde comment l'API server appelle Gatekeeper : politique en cas de panne et délai
kubectl get validatingwebhookconfiguration gatekeeper-validating-webhook-configuration \
  -o jsonpath='{range .webhooks[*]}{.name}{"  failurePolicy="}{.failurePolicy}{"  timeout="}{.timeoutSeconds}{"s"}{"\n"}{end}'
```

| Ligne | Ce qu'elle fait |
| :--- | :--- |
| `kind: Config`, `name: config` | l'objet de configuration globale de Gatekeeper (le nom `config` est imposé) |
| `excludedNamespaces: ["kube-system", "gatekeeper-system"]` | ni contrôle ni audit dans ces namespaces : CoreDNS, Traefik, metrics-server et les jobs `helm-install` de k3s doivent pouvoir redémarrer quoi qu'il arrive |
| `processes: ["*"]` | l'exemption vaut pour l'admission (`webhook`), l'`audit`, la synchronisation et la mutation |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
config.config.gatekeeper.sh/config created
validation.gatekeeper.sh  failurePolicy=Ignore  timeout=3s
check-ignore-label.gatekeeper.sh  failurePolicy=Fail  timeout=3s
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. `failurePolicy=Ignore` : que se passe-t-il pour un `kubectl apply` si le pod Gatekeeper est en panne ou ne répond pas en 3 s ? Est-ce *fail-open* ou *fail-close* ?
2. Pourquoi ne pas passer simplement à `Fail` ? Pensez au nœud unique, au redémarrage de k3s et au fait que Gatekeeper est lui-même un pod.
3. Dans votre cluster k3s de production, qui a le droit de modifier la `ValidatingWebhookConfiguration` ou de supprimer le namespace `gatekeeper-system` ? Que faut-il en conclure pour le RBAC ?

</div>

---

## Exercice 2 : Politique 1, interdire `latest` et l'absence de tag

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un template ne bloque rien seul : c'est la Constraint qui l'active.
* Un rejet d'admission empêche l'objet d'exister : rien n'est écrit dans etcd, aucun pod n'est planifié.
* `--dry-run=server` fait passer la requête par **toute** la chaîne d'admission sans rien écrire : l'outil idéal pour tester une politique (et pour la CI).

</div>

### Étape 1 : Appliquer le template et la Constraint

**À faire :** lisez le template, appliquez-le, attendez que Gatekeeper ait créé le nouveau type d'objet, puis appliquez la Constraint.

**Terminal `lab`**

```bash
# Affiche la logique Rego de la politique 1
cat $M/template-tag-obligatoire.yaml
# Crée le template
kubectl apply -f $M/template-tag-obligatoire.yaml
# Attend que Gatekeeper ait créé le type CampusTagObligatoire (quelques secondes)
until kubectl get crd campustagobligatoire.constraints.gatekeeper.sh >/dev/null 2>&1; do sleep 2; done; echo "type créé"
# Affiche puis applique la Constraint, en mode deny
cat $M/contrainte-tag-obligatoire.yaml
kubectl apply -f $M/contrainte-tag-obligatoire.yaml
# Liste toutes les Constraints, tous types confondus
kubectl get constraints
```

| Ligne du template | Ce qu'elle fait |
| :--- | :--- |
| `kind: CampusTagObligatoire` | le nom du **nouveau type** d'objet ; le `metadata.name` du template doit être ce nom en minuscules |
| `conteneurs[c] { … }` (4 lignes) | rassemble les conteneurs, que l'objet soit un **Pod** (`spec.containers`) ou un **Deployment** (`spec.template.spec.containers`), init-conteneurs compris |
| `violation[{"msg": msg}] { … }` | une règle Rego : si **toutes** ses lignes sont vraies, une violation est émise avec ce message |
| `endswith(c.image, ":latest")` | règle 1 : le tag est `latest` |
| `split(c.image, "/")` … `not contains(dernier, ":")` | règle 2 : pas de tag. On teste le **dernier segment** : `lab:5000/campus/backend` contient un `:` (le port du registre) mais n'a pas de tag |

| Ligne de la Constraint | Ce qu'elle fait |
| :--- | :--- |
| `enforcementAction: deny` | refuse la requête (les autres valeurs, `dryrun` et `warn`, sont vues à l'exercice 3) |
| `kinds: Pod` + `Deployment`, `StatefulSet`, `DaemonSet` | contrôle le Deployment (réponse immédiate à `kubectl apply`) **et** le Pod (filet de sécurité : un ReplicaSet ou un Job créé directement) |
| pas de `namespaces:` | tout le cluster, sauf les namespaces exemptés par la Config |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
constrainttemplate.templates.gatekeeper.sh/campustagobligatoire created
type créé
campustagobligatoire.constraints.gatekeeper.sh/tag-obligatoire created
NAME              ENFORCEMENT-ACTION   TOTAL-VIOLATIONS
tag-obligatoire   deny
```

`TOTAL-VIOLATIONS` reste vide jusqu'au premier passage de l'audit (30 s au plus).

</details>

### Étape 2 : Tester les rejets

Attendez une dizaine de secondes que le webhook ait chargé la Constraint.

**À faire :** essayez de créer un pod en `latest`, puis testez les autres cas **sans rien créer** avec `--dry-run=server`.

**Terminal `lab`**

```bash
# Vraie création d'un pod en nginx:latest : doit être REFUSÉE
kubectl -n campus run test-latest --image=nginx:latest
# Même chose sans tag, en simulation côté serveur (passe par Gatekeeper, n'écrit rien)
kubectl -n campus run test-sans-tag --image=nginx --dry-run=server
# Un Deployment en latest est refusé dès le Deployment, pas seulement au niveau des pods
kubectl -n campus create deployment test-deploy --image=nginx:latest --dry-run=server
# Un tag explicite passe
kubectl -n campus run test-ok --image=nginx:1.27-alpine --dry-run=server
# kube-system est exempté : la même image latest y passe
kubectl -n kube-system run test-exempt --image=nginx:latest --dry-run=server
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Error from server (Forbidden): admission webhook "validation.gatekeeper.sh" denied the request: [tag-obligatoire] Conteneur 'test-latest' : le tag 'latest' est interdit (image 'nginx:latest'). Utilisez une version explicite ou un digest @sha256.
Error from server (Forbidden): admission webhook "validation.gatekeeper.sh" denied the request: [tag-obligatoire] Conteneur 'test-sans-tag' : l'image 'nginx' n'a pas de tag (Docker prendra 'latest'). Indiquez une version explicite.
error: failed to create deployment: admission webhook "validation.gatekeeper.sh" denied the request: [tag-obligatoire] Conteneur 'nginx' : le tag 'latest' est interdit (image 'nginx:latest'). ...
pod/test-ok created (server dry run)
pod/test-exempt created (server dry run)
```

`kubectl -n campus get pods` ne montre aucun `test-…` : rien n'a été créé.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le pod `test-latest` a-t-il été planifié, l'image a-t-elle été téléchargée ? À quelle étape du schéma de l'exercice 1 la requête s'est-elle arrêtée ?
2. Un tag explicite comme `backend-1.0.0` garantit-il que l'image ne changera jamais ? Que faudrait-il exiger pour une garantie totale ?
3. Une première version de cette politique testait seulement `not contains(c.image, ":")`. Quelle image légitime du Campus aurait-elle laissée passer **sans tag** ?

</div>

---

## Exercice 3 : Politique 3, déployer une règle sans casser la production

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une nouvelle règle concerne aussi ce qui **tourne déjà** : avant de bloquer, on mesure avec l'**audit**.
* Le cycle `dryrun` (mesurer en silence) → `warn` (prévenir les équipes) → `deny` (bloquer) évite de casser la production.
* En `deny`, une règle peut empêcher le **redémarrage** d'une application existante non conforme.

</div>

### Étape 1 : Mesurer en `dryrun` et lire l'audit

**À faire :** appliquez le template et la Constraint (en `dryrun`), attendez un passage de l'audit, puis lisez les violations.

**Terminal `lab`**

```bash
# Crée le template « requests/limits obligatoires »
kubectl apply -f $M/template-ressources-obligatoires.yaml
# Attend la création du type CampusRessourcesObligatoires
until kubectl get crd campusressourcesobligatoires.constraints.gatekeeper.sh >/dev/null 2>&1; do sleep 2; done; echo "type créé"
# Affiche puis applique la Constraint, en mode dryrun, limitée au namespace campus
cat $M/contrainte-ressources-obligatoires.yaml
kubectl apply -f $M/contrainte-ressources-obligatoires.yaml
# Attend deux passages de l'audit
sleep 60
# Le résumé : nombre total de violations
kubectl get campusressourcesobligatoires
# Le détail, rangé par l'audit dans status.violations
kubectl get campusressourcesobligatoires ressources-obligatoires -o yaml | yq '.status.totalViolations, .status.violations[0:4]'
# Une ligne par violation : type, nom, message
kubectl get campusressourcesobligatoires ressources-obligatoires -o yaml | yq '.status.violations[] | .kind + "/" + .name + " : " + .message'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME                      ENFORCEMENT-ACTION   TOTAL-VIOLATIONS
ressources-obligatoires   dryrun               24
24
- enforcementAction: dryrun
  group: apps
  kind: Deployment
  message: 'Conteneur ''backend'' : resources.requests.cpu est obligatoire.'
  name: campus-backend
  namespace: campus
  version: v1
...
Deployment/campus-backend : Conteneur 'backend' : resources.requests.cpu est obligatoire.
Pod/campus-frontend-7d9c…-x2x7q : Conteneur 'frontend' : resources.limits.memory est obligatoire.
...
```

24 violations (3 Deployments + 3 Pods, 4 valeurs manquantes chacun), mais la liste n'en détaille que **20** : c'est la limite par défaut du chart (`constraintViolationsLimit`). Si `TOTAL-VIOLATIONS` est vide, attendez 30 s de plus.

</details>

### Étape 2 : Prévenir en `warn`

**À faire :** passez la Constraint en `warn`, puis rejouez le déploiement du Campus en simulation.

**Terminal `lab`**

```bash
# Change le mode de la Constraint, sans réécrire le fichier
kubectl patch campusressourcesobligatoires ressources-obligatoires --type merge -p '{"spec":{"enforcementAction":"warn"}}'
# Rejoue le manifest du Campus en simulation : il passe, mais avec des avertissements
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml --dry-run=server
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Warning: [ressources-obligatoires] Conteneur 'postgres' : resources.requests.cpu est obligatoire.
Warning: [ressources-obligatoires] Conteneur 'postgres' : resources.limits.memory est obligatoire.
...
deployment.apps/campus-postgres configured (server dry run)
...
```

Le même avertissement s'affiche dans le journal d'un pipeline Bitbucket qui fait `kubectl apply` : les équipes voient le problème avant qu'il ne les bloque.

</details>

### Étape 3 : Bloquer en `deny`… et voir ce qui casse

**À faire :** passez en `deny`, puis simulez la perte du pod frontend (redémarrage du nœud, éviction, OOM).

**Terminal `lab`**

```bash
# Passe en mode bloquant
kubectl patch campusressourcesobligatoires ressources-obligatoires --type merge -p '{"spec":{"enforcementAction":"deny"}}'
sleep 10
# Le pod frontend « meurt »
kubectl -n campus delete pod -l app.kubernetes.io/name=campus-frontend
# Le ReplicaSet tente de le recréer
sleep 5
kubectl -n campus get deploy campus-frontend
# Pourquoi ? Les événements du namespace
kubectl -n campus get events --field-selector reason=FailedCreate | tail -n 2
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
NAME              READY   UP-TO-DATE   AVAILABLE   AGE
campus-frontend   0/1     0            0           25m
...  Warning  FailedCreate  replicaset/campus-frontend-7d9c…  Error creating: admission webhook "validation.gatekeeper.sh" denied the request: [ressources-obligatoires] Conteneur 'frontend' : resources.limits.cpu est obligatoire. ...
```

Le Campus n'a plus de frontend : **la politique a provoqué une panne**.

</details>

**À faire :** revenez en `warn` et relancez le frontend.

**Terminal `lab`**

```bash
# Retour au mode avertissement
kubectl patch campusressourcesobligatoires ressources-obligatoires --type merge -p '{"spec":{"enforcementAction":"warn"}}'
sleep 10
# Relance le Deployment : un nouveau ReplicaSet crée le pod immédiatement (avec un avertissement)
kubectl -n campus rollout restart deploy/campus-frontend
kubectl -n campus rollout status deploy/campus-frontend --timeout=90s
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. En mode `deny`, `kubectl rollout restart deploy/campus-frontend` aurait-il fonctionné ? Pourquoi (quel objet est modifié par cette commande) ?
2. Quelles conditions faut-il réunir avant de passer cette politique en `deny` en production ? Qui doit être prévenu ?
3. Un `LimitRange` (mutation, étape ③) aurait-il évité la panne ? Quelle différence de philosophie avec Gatekeeper ?

</div>

---

## Exercice 4 : Politique 2, registres autorisés (c'est vous qui écrivez)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une liste de registres autorisés ferme la porte aux images piégées, même si un manifest malveillant arrive jusqu'au cluster.
* Un motif mal écrit (préfixe sans `/`, motif sans `^`) laisse passer des imitations.
* Un même template sert à plusieurs Constraints : seuls les **paramètres** changent.

</div>

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>L'attaque : typosquatting sur Docker Hub</strong></p>

Un attaquant publie `regaeig/campus:backend-1.0.0` (deux lettres inversées) : la même application, plus un cryptomineur. Il l'insère dans un exemple de `values.yaml` publié sur un forum, ou dans une *pull request* générée par un assistant IA. Le scan CI de l'atelier 05 ne trouve aucune CVE (le mineur n'en a pas) ; PSA voit un pod non root parfaitement conforme. Seul un contrôle **d'origine** de l'image l'arrête. Ici, aucune image piégée n'existe : vous testez uniquement en `--dry-run=server`, rien n'est téléchargé.

</div>

### Étape 1 : Appliquer le template

**Terminal `lab`**

```bash
# Affiche le template générique : la liste des motifs autorisés est un paramètre
cat $M/template-registres-autorises.yaml
# Le crée, puis attend le nouveau type CampusRegistresAutorises
kubectl apply -f $M/template-registres-autorises.yaml
until kubectl get crd campusregistresautorises.constraints.gatekeeper.sh >/dev/null 2>&1; do sleep 2; done; echo "type créé"
```

| Élément du template | Ce qu'il fait |
| :--- | :--- |
| `validation.openAPIV3Schema` … `motifs: array of string` | déclare le **paramètre** `motifs` que la Constraint devra fournir |
| `regex.match(motif, image)` | vrai si l'expression régulière `motif` trouve une correspondance dans le nom de l'image |
| `autorisee(image)` | vrai si **au moins un** motif correspond |
| `not autorisee(c.image)` | violation si **aucun** motif ne correspond |

### Étape 2 : Écrire la Constraint

**À faire :** créez `~/gatekeeper/contrainte-registres.yaml` (`micro contrainte-registres.yaml`), collez le squelette ci-dessous et remplacez chaque `???`.

```yaml
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: ???
metadata:
  name: registres-autorises
spec:
  enforcementAction: ???
  match:
    kinds:
      - apiGroups: [""]
        kinds: [???]
      - apiGroups: [???]
        kinds: ["Deployment", "StatefulSet", "DaemonSet"]
    namespaces: [???]
  parameters:
    motifs:
      - '???'      # les images du Campus publiées par regaieg
      - '???'      # l'image PostgreSQL officielle
      - '???'      # le registre privé de l'atelier 05
```

Spécifications :

* le type est celui créé par le template de l'étape 1 ;
* la politique **bloque** ; elle s'applique aux Pods et aux Deployments, StatefulSets, DaemonSets du seul namespace `campus` ;
* sont autorisées :
    * les images du compte Docker Hub `regaieg`, écrites `regaieg/…` ou `docker.io/regaieg/…` ;
    * l'image officielle `postgres`, écrite `postgres:…`, `library/postgres:…` ou `docker.io/library/postgres:…` ;
    * les images du projet `campus` du registre privé de l'atelier 05, `lab:5000/campus/…` ;
* et **rien d'autre** : ni `regaieg-officiel/…`, ni `evil.example/library/postgres:…`.

<details class="tip" markdown>
<summary><strong>Indice : écrire un motif sûr</strong></summary>

* `^` ancre le motif au **début** du nom : sans lui, `postgres:` est trouvé aussi dans `evil.example/library/postgres:16`.
* Terminez un nom de compte par `/` : `^regaieg` est vrai pour `regaieg-officiel/…`.
* Dans une expression régulière, `.` signifie « n'importe quel caractère » : écrivez `\.` pour un point littéral. `( … )?` rend un morceau facultatif.
* Entre apostrophes `'…'`, YAML garde les `\` tels quels.

</details>

<details class="tip" markdown>
<summary><strong>Indice : vérifier la syntaxe avant d'appliquer</strong></summary>

`kubectl apply --dry-run=server -f contrainte-registres.yaml` : l'API server vérifie le type et le schéma des paramètres sans rien créer.

</details>

### Étape 3 : Tester avec le jeu d'essai

**À faire :** appliquez votre Constraint, attendez 10 s, puis passez le jeu d'essai **en simulation**. Corrigez vos motifs jusqu'à obtenir exactement 4 acceptés et 4 refusés, puis vérifiez que le Campus lui-même passe.

**Terminal `lab`**

```bash
# Applique votre Constraint
kubectl apply -f ~/gatekeeper/contrainte-registres.yaml
sleep 10
# Jeu d'essai : 4 images légitimes (ok-…), 4 images piégées ou hors liste (ko-…)
kubectl apply --dry-run=server -f ~/formation/ateliers/08-Controle-Admission-Gatekeeper/starter/pods-test-registres.yaml
# Le Campus de départ doit toujours passer (avertissements « ressources » mis à part)
kubectl apply --dry-run=server -f ~/formation/ateliers/commun/campus-depart.yaml 2>&1 | grep -v '^Warning'
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
pod/ok-1-frontend created (server dry run)
pod/ok-2-backend-nom-complet created (server dry run)
pod/ok-3-postgres-officiel created (server dry run)
pod/ok-4-registre-prive created (server dry run)
Error from server (Forbidden): error when creating "…/pods-test-registres.yaml": admission webhook "validation.gatekeeper.sh" denied the request: [registres-autorises] Conteneur 'app' : l'image 'regaeig/campus:backend-1.0.0' ne provient pas d'un registre autorisé [...]
Error from server (Forbidden): … 'regaieg-officiel/campus:backend-1.0.0' …
Error from server (Forbidden): … 'evil.example/library/postgres:16-alpine' …
Error from server (Forbidden): … 'nginx:1.27-alpine' …
```

Puis, pour le Campus : `namespace/campus configured (server dry run)`, `deployment.apps/… configured (server dry run)`, aucune ligne `Error`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Autoriser tout `regaieg/` suffit-il à garantir l'intégrité de l'image ? Que se passe-t-il si le compte Docker Hub `regaieg` est compromis ? Quel mécanisme complète la liste blanche (atelier 05, « Pour aller plus loin » du module 2) ?
2. Dans votre cluster k3s, où un attaquant pourrait-il quand même faire tourner une image hors liste ? (Pensez aux namespaces exemptés et au nœud lui-même.)

</div>

---

## Exercice 5 : Qui bloque quoi, à quel moment ?

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Aucun contrôle ne suffit seul : le scan CI, PSA et Gatekeeper se complètent.

</div>

**À faire :** recopiez le tableau dans vos notes et complétez les cases `?` (oui / non / partiellement, et un mot d'explication).

| Problème | Scan CI : Trivy, Checkov, kubesec (ateliers 05, 10, 12) | Pod Security Admission (atelier 07) | Gatekeeper (atelier 08) |
| :--- | :--- | :--- | :--- |
| **Moment** du contrôle | avant le cluster, dans le pipeline | admission, intégré à l'API server | admission, webhook |
| Contournable par un `kubectl apply` direct d'un poste ? | ? | non | non (sauf namespace exempté) |
| Pod `privileged`, `hostPath`, root | oui (Checkov, kubesec) | ? | oui, si on écrit la règle |
| Tag `latest` | ? | non | oui |
| Image venue d'un registre non autorisé | partiellement (si le pipeline la voit) | ? | ? |
| CVE critique dans l'image | ? | non | non (sauf intégration d'un scanner) |
| Requests/limits absentes | oui (Checkov, kubesec) | ? | oui |
| Objets **déjà** présents dans le cluster | non | partiellement (`audit`, `warn` sur le namespace) | ? |
| Coût de maintenance | faible | très faible (3 profils figés) | ? |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi garder le scan CI si Gatekeeper bloque déjà ? Et pourquoi garder Gatekeeper si le pipeline Bitbucket scanne déjà ?
2. Pour votre production k3s, quelles **deux** politiques Gatekeeper mettriez-vous en place en premier, et dans quel mode les démarreriez-vous ?

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* k3s active Pod Security Admission par défaut, mais n'installe **aucun** moteur de politiques : Gatekeeper (ou Kyverno) s'ajoute par Helm, comme ici. Versionnez templates et Constraints dans le dépôt GitOps, à côté des manifests.
* Ajoutez au pipeline Bitbucket une étape `kubectl apply --dry-run=server -f k8s/` exécutée par le runner : les refus Gatekeeper apparaissent **dans la pull request**, avant le déploiement.
* Surveillez la santé du webhook : avec `failurePolicy: Ignore`, un Gatekeeper tombé ne bloque plus rien, sans bruit. Une alerte « pods `gatekeeper-system` non prêts » (atelier 11) est indispensable.
* Exemptez `kube-system` (CoreDNS, Traefik, metrics-server, jobs `helm-install`), mais protégez-le par RBAC : c'est la porte de sortie d'un attaquant.

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : la même politique avec Kyverno</strong></summary>

Kyverno est l'autre moteur de politiques courant : les règles s'écrivent en **YAML** (motifs), sans Rego, et il sait aussi **muter** et **générer** des objets. Voici l'équivalent de la politique 1 (lisez-le, comparez à Rego) :

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: campus-tag-obligatoire
spec:
  background: true                    # équivalent de l'audit Gatekeeper (PolicyReports)
  rules:
    - name: tag-explicite-sans-latest
      match:
        any:
          - resources:
              kinds: ["Pod"]          # Kyverno génère tout seul les règles des Deployments, StatefulSets…
      exclude:
        any:
          - resources:
              namespaces: ["kube-system"]
      validate:
        failureAction: Enforce        # Audit = équivalent de dryrun/warn ; Enforce = deny
        message: "Image sans tag ou en :latest interdite : indiquez une version explicite."
        pattern:
          spec:
            containers:
              - image: "*:* & !*:latest"
```

Pour l'essayer, **désinstallez d'abord Gatekeeper** (section Nettoyage : deux webhooks de validation qui se contredisent rendent le diagnostic pénible), puis :

```bash
# Dépôt et installation de Kyverno (chart épinglé ; vérifiez la compatibilité avec k3s v1.32)
helm repo add kyverno https://kyverno.github.io/kyverno/
helm install kyverno kyverno/kyverno -n kyverno --create-namespace --version 3.4.4
# Applique la politique ci-dessus (enregistrée dans ~/gatekeeper/kyverno-tag.yaml), puis teste
kubectl apply -f ~/gatekeeper/kyverno-tag.yaml
kubectl -n campus run test-latest --image=nginx:latest --dry-run=server
# Nettoyage
kubectl delete clusterpolicy campus-tag-obligatoire
helm uninstall kyverno -n kyverno && kubectl delete namespace kyverno
```

Question : le motif `"*:*"` accepte-t-il `lab:5000/campus/backend` (sans tag) ? Comparez avec la règle 2 du template Rego.

</details>

---

## À retenir

* Les contrôleurs d'admission interviennent **après** l'authentification et RBAC, **avant** l'écriture dans etcd : ils jugent le **contenu** de l'objet, quel que soit l'outil ou l'identité qui l'envoie.
* Gatekeeper = `ConstraintTemplate` (logique Rego, nouveau type) + Constraint (où, comment, paramètres). Contrôler le Pod **et** le Deployment donne un retour immédiat et un filet de sécurité.
* Une nouvelle politique se déploie en `dryrun` (audit des violations existantes dans `status.violations`) → `warn` → `deny`, sinon elle peut empêcher une application existante de redémarrer.
* Une liste de registres autorisés s'écrit avec des motifs **ancrés** (`^`, `/` final, `\.`) : un préfixe naïf laisse passer le typosquatting.
* PSA (profils standard), Gatekeeper (règles métier) et le scan CI (CVE, configuration) se complètent ; exempter `kube-system` impose de le protéger par RBAC ; `failurePolicy: Ignore` impose de superviser Gatekeeper.

Le cluster refuse désormais les images douteuses, mais **qui** a le droit de déployer quoi, et quels pods peuvent se parler, reste à concevoir pour un cluster partagé entre recette et production : c'est l'atelier 09, fil rouge du module 3.

---

## Critères de Validation (Checklist)

- [ ] `helm list -n gatekeeper-system` montre la release `gatekeeper` en chart `gatekeeper-3.20.1`.
- [ ] `kubectl -n campus run test-latest --image=nginx:latest` est refusé par `[tag-obligatoire]` ; la même commande en `-n kube-system --dry-run=server` passe.
- [ ] `kubectl get campusressourcesobligatoires ressources-obligatoires -o yaml` montre un `status.totalViolations` non nul et la liste `status.violations` du Campus de départ.
- [ ] Vous savez expliquer la panne provoquée par le passage en `deny` et la façon de l'éviter.
- [ ] Votre `~/gatekeeper/contrainte-registres.yaml` donne exactement 4 acceptés et 4 refusés sur le jeu d'essai, et laisse passer `campus-depart.yaml`.
- [ ] Le tableau « qui bloque quoi » est complété.

---

## Nettoyage

Gatekeeper bloquerait des installations des ateliers suivants (Helm de supervision, images en `latest` de certains charts) : **désinstallez-le**, CRD comprises.

**Terminal `lab`**

```bash
# 1. Supprime les templates : Gatekeeper supprime alors les Constraints et leurs types
kubectl delete constrainttemplates --all
# 2. Supprime la configuration d'exemption
kubectl -n gatekeeper-system delete config config --ignore-not-found
# 3. Désinstalle la release Helm (webhooks et pods)
helm uninstall gatekeeper -n gatekeeper-system
# 4. Supprime les CRD de Gatekeeper : Helm 3 ne les supprime jamais
kubectl delete crd -l gatekeeper.sh/system=yes
# 5. Supprime le namespace
kubectl delete namespace gatekeeper-system
# Vérifie : plus aucun webhook ni CRD Gatekeeper
kubectl get validatingwebhookconfigurations,mutatingwebhookconfigurations | grep -i gatekeeper || echo "webhooks supprimés"
kubectl get crd | grep -i gatekeeper || echo "CRD supprimées"
# Supprime votre dossier de travail (gardez une copie de votre Constraint si vous le souhaitez)
rm -rf ~/gatekeeper
```

Le namespace `campus` est conservé : les ateliers suivants le redéploient de toute façon depuis `campus-depart.yaml`.
