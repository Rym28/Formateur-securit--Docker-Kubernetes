# Énoncé corrigé — Atelier 08bis : RBAC, réseau et Gatekeeper (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Concevoir** un modèle de droits (qui fait quoi, où) et de flux réseau (qui parle à qui) pour un cluster partagé.
* **Appliquer** ce modèle, puis le **prouver** par un script de 14 contrôles.
* **Imposer** vos propres règles à l'entrée du cluster avec le contrôleur d'admission Gatekeeper, et **déployer** une règle sans casser la production.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 08</strong></p>

Mêmes objectifs que l'Atelier 08, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* Dans les fichiers YAML, remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* **Livrable :** `~/livrables/MODELE-RBAC-NETPOL.md`. Votre travail : lire les fichiers du modèle, remplir le livrable et le justifier.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/08bis-Modele-RBAC-NetPol-Gatekeeper/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

L'Université Horizon passe à un **cluster partagé** : une recette, une production, une supervision. Cinq profils y travaillent. La direction veut un modèle écrit, appliqué et vérifiable : qui a le droit de faire quoi, et quels flux réseau sont permis. Elle veut aussi qu'aucune image `latest` n'entre plus en production, même par erreur.

| Persona | Compte de test | Doit pouvoir | Ne doit **pas** pouvoir |
| :--- | :--- | :--- | :--- |
| **Développeur** | `personas/developpeur` | en recette : tout ; en production : lire objets et journaux | en production : lire les Secrets, modifier, `exec` |
| **Astreinte** | `personas/astreinte` | en production : tout lire sauf les Secrets, **redémarrer** un Deployment | `exec`, lire les Secrets |
| **Runner Bitbucket** | `runner-bitbucket`, un par environnement | mettre à jour les Deployments de **son** namespace | toucher à l'autre environnement, Secrets, `exec`, droits |
| **Auditeur** | `personas/auditeur` | lire **tout** le cluster | lire les Secrets, modifier |
| **Prometheus** | `monitoring/prometheus` | découvrir pods, services et endpoints | lire les Secrets |

```text
 kubectl apply ──► authentification ──► autorisation (RBAC) ──► ADMISSION (PSA, Gatekeeper) ──► base de k3s
                   « qui ? »             « a-t-il le droit ? »    « l'objet est-il acceptable ? »
```

---

## Étape 0 : Préparer le cluster partagé

**Objectif :** créer le cluster partagé (namespaces et comptes, **sans aucun droit**) et préparer le livrable.

**Terminal `lab`**

```bash
# Copie les fichiers de l'atelier dans ~/atelier08 (un essai précédent est remplacé), puis s'y place (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
rm -rf ~/atelier08
cp -r ~/formation/ateliers/08bis-Modele-RBAC-NetPol-Gatekeeper ~/atelier08
cd ~/atelier08

# Crée campus-recette, campus-prod, monitoring et les comptes des personas
bash ~/formation/ateliers/08bis-Modele-RBAC-NetPol-Gatekeeper/scripts/preparer-cluster.sh

# Crée le dossier des livrables (s'il n'existe pas)
mkdir -p ~/livrables

# Copie le modèle de livrable (sans écraser un livrable déjà commencé) (`--update=none` : ne remplace pas un fichier déjà là)
cp --update=none starter/MODELE-RBAC-NETPOL.md ~/livrables/
```

Le script `preparer-cluster.sh` supprime le namespace `campus` des ateliers précédents (pour libérer la mémoire), crée `campus-recette` et `campus-prod` avec le Campus de départ dans chacun, `monitoring` avec un pod factice qui a l'identité de Prometheus, `personas` avec les comptes des personas **sans aucun droit**, puis attend que les deux Campus soient prêts.

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `==` pour chaque étape, des `✔`, puis `Cluster partagé prêt. Aucun droit, aucun cloisonnement : à vous de proposer le modèle.` Un `✘` arrête le script en disant quoi faire.

</div>

Le script `scripts/verifier-modele.sh` ne modifie rien : il **teste** votre modèle en 14 contrôles (RBAC, Pod Security Admission, réseau). Vous le lancerez à l'exercice 2, une fois le modèle appliqué.

---

## Exercice 1 : Concevoir avant d'appliquer

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* On conçoit le modèle **sur papier** : une matrice des droits, une matrice des flux. Les fichiers YAML ne font que la traduire.
* On réutilise les rôles prédéfinis de Kubernetes (`view`, `edit`) avant d'en écrire.

</div>

**Objectif :** traduire la conception en fichiers : compléter les droits, les profils PSA et le seul flux entre namespaces.

Les flux **à l'intérieur** d'un environnement sont ceux de l'Atelier 07 (refus par défaut, DNS, Traefik → frontend → backend → base) : ils vous sont donnés dans `netpol-campus.yaml`, appliqués tels quels en recette et en production. Ce qui est nouveau ici : les droits, les profils PSA, et le seul flux **entre** namespaces, la supervision qui lit le backend. Quelques choix sont à écrire :

| Fichier, ligne | Remplacez `???` par |
| :--- | :--- |
| `rbac.yaml` : `name: ???` du RoleBinding `lecture` | le rôle prédéfini qui donne la **lecture** de presque tout, **sans les Secrets** |
| `rbac.yaml` : `verbs: ["???"]` du Role `redemarrage` | le seul verbe dont `kubectl rollout restart` a besoin : il modifie le Deployment (une annotation) |
| `namespaces.yaml` : `enforce: ???` de `campus-prod` | le profil PSA qui bloque les pods dangereux **sans** casser le backend actuel, qui tourne en root |
| `namespaces.yaml` : `enforce: ???` de `monitoring` | le profil le plus strict : rien n'y tourne en root |
| `netpol-supervision.yaml` : `kubernetes.io/metadata.name: ???` | le namespace d'où vient la supervision |
| `netpol-supervision.yaml` : `app.kubernetes.io/name: ???` | l'étiquette du pod Prometheus (tableau du Contexte Métier : son compte s'appelle comme lui) |
| `netpol-supervision.yaml` : `port: ???` | le port sur lequel le backend répond (le même que pour le frontend) |

**À faire :** dans `micro` (commande ci-dessous), remplacez chaque `???` comme le dit le tableau, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

<details class="tip" markdown>
<summary><strong>Indice : les squelettes des fichiers</strong></summary>

`manifests/rbac.yaml` (début)

```yaml
# Atelier 08 : modèle RBAC
# 1. Développeur : tout en recette (edit), lecture sans Secrets en production (view)
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: developpeur-edition
  namespace: campus-recette
subjects:
  - { kind: ServiceAccount, name: developpeur, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: edit }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: lecture
  namespace: campus-prod
subjects:
  - { kind: ServiceAccount, name: developpeur, namespace: personas }
  - { kind: ServiceAccount, name: astreinte, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: view }
---
# 2. Astreinte : la lecture ci-dessus, plus « patch » pour kubectl rollout restart
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: redemarrage
  namespace: campus-prod
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    resourceNames: ["campus-frontend", "campus-backend", "campus-postgres"]
    verbs: ["patch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: astreinte-redemarrage
  namespace: campus-prod
subjects:
  - { kind: ServiceAccount, name: astreinte, namespace: personas }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: Role, name: redemarrage }
…
```

`manifests/namespaces.yaml`

```yaml
# Atelier 08 : profils PSA par namespace
# Le Campus de départ tourne en root (backend) : « restricted » bloquerait ses pods
# au prochain redémarrage. On impose baseline, on prépare restricted avec warn et audit.
apiVersion: v1
kind: Namespace
metadata:
  name: campus-prod
  labels:
    pod-security.kubernetes.io/enforce: baseline
    pod-security.kubernetes.io/warn: restricted
    pod-security.kubernetes.io/audit: restricted
---
apiVersion: v1
kind: Namespace
metadata:
  name: campus-recette
  labels:
    pod-security.kubernetes.io/enforce: baseline
    pod-security.kubernetes.io/warn: restricted
    pod-security.kubernetes.io/audit: restricted
---
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
  labels:
    pod-security.kubernetes.io/enforce: restricted
```

</details>

**Terminal `lab`**

```bash
# Ouvre les droits : remplacez les deux ???, puis Ctrl+S et Ctrl+Q
micro manifests/rbac.yaml

# Ouvre les profils Pod Security : remplacez les deux ???, puis Ctrl+S et Ctrl+Q
micro manifests/namespaces.yaml

# Ouvre le flux entre namespaces : remplacez les trois ???, puis Ctrl+S et Ctrl+Q
micro manifests/netpol-supervision.yaml

# Vérifie qu'il ne reste aucun ??? (trois fois 0)
grep -c '???' manifests/rbac.yaml manifests/namespaces.yaml manifests/netpol-supervision.yaml
```

Rappel (Atelier 06, exercice 1) : le rôle prédéfini `view` donne la lecture (`get`, `list`, `watch`) de presque tout, **sans les Secrets**. C'est pourquoi il convient pour lire la production sans voir les mots de passe.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Kubernetes fournit des rôles prédéfinis : `view` (lire), `edit` (modifier, Secrets compris), `admin`. Lequel ne montre pas les Secrets ?
* `kubectl rollout restart` pose une annotation sur le Deployment : c'est une modification partielle, dont le verbe RBAC est cité dans le commentaire du Role.
* Les deux profils PSA du cours : le profil de base bloque `privileged` et `hostPath` mais tolère root ; le profil strict refuse root.
* `netpol-supervision.yaml` : `namespaceSelector` et `podSelector` sont sous **le même tiret** : les deux conditions à la fois (ET), donc Prometheus, et seulement depuis `monitoring`. Ne les séparez pas : deux tirets voudraient dire l'un **ou** l'autre (slide « La logique booléenne du réseau »).

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi l'astreinte a-t-elle un rôle sur mesure (`redemarrage`) plutôt que `edit` ?
2. Dans `netpol-supervision.yaml`, si `podSelector` avait son propre tiret, qui d'autre joindrait le backend de production ?

</div>

---

## Exercice 2 : Appliquer le modèle et le prouver

**a) Objectif :** appliquer tout le modèle : droits, profils PSA et flux réseau.

**Terminal `lab`**

```bash
# Droits et profils Pod Security (`-f` : un fichier à appliquer, on peut en donner plusieurs)
kubectl apply -f manifests/rbac.yaml -f manifests/namespaces.yaml

# Flux de la recette : ceux de l'Atelier 07 (donnés) et votre règle de supervision (`-n` : le namespace)
kubectl apply -n campus-recette -f manifests/netpol-campus.yaml -f manifests/netpol-supervision.yaml

# Les mêmes flux en production
kubectl apply -n campus-prod -f manifests/netpol-campus.yaml -f manifests/netpol-supervision.yaml

# Sortie de la supervision vers les deux backends (donnée)
kubectl apply -f manifests/netpol-monitoring.yaml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `created` pour les rôles et liaisons, `configured` pour les trois namespaces (ils reçoivent leurs étiquettes Pod Security), puis les NetworkPolicies `created` en recette, en production et dans `monitoring`. Une erreur : corrigez le fichier cité, puis relancez la commande.

</div>

**b) Objectif :** prouver trois interdictions du modèle, en se faisant passer pour chaque compte, puis lancer les 14 contrôles.

**Mission :** prouvez trois interdictions de votre modèle, **en vous faisant passer pour chaque compte** (`--as`). Écrivez vous-même les trois commandes :

| N° | Compte | Ce qu'il ne doit **pas** pouvoir faire | Réponse attendue |
| :---: | :--- | :--- | :--- |
| 1 | `developpeur` (namespace `personas`) | lire les Secrets de `campus-prod` | `no` |
| 2 | `astreinte` (namespace `personas`) | ouvrir un shell dans un pod de `campus-prod` (`pods/exec`) | `no` |
| 3 | `runner-bitbucket` (namespace `campus-recette`) | modifier un Deployment de `campus-prod` | `no` |

**Terminal `lab`** : une commande par ligne du tableau.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le modèle : `kubectl auth can-i <verbe> <ressource> -n campus-prod --as=system:serviceaccount:<namespace>:<compte>` (cours, « Vérifier un droit : kubectl auth can-i »).
* Les verbes : lire = `get` ; ouvrir un shell = `create` sur `pods/exec` ; modifier = `patch`.

</details>

**Prédire, puis vérifier :** **avant** de lancer les 14 contrôles, prédisez votre score, et lequel risque d'échouer. Puis mesurez.

**Terminal `lab`**

```bash
# Lance les 14 contrôles : droits, flux réseau et profils
bash scripts/verifier-modele.sh
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`no` trois fois, puis une ligne `✔` par contrôle respecté et `Score : 14/14`. Sous chaque `✘` éventuel, le script dit ce qui manque ; pour le réseau, il lance un petit pod de test (`sonde-verif`), essaie les connexions, puis le supprime.

</div>

![Terminal lab : trois vérifications auth can-i, puis le script de contrôle du modèle : 14 sur 14](images/atelier08-01-modele-rbac-14-sur-14.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Choisissez **un** contrôle du script et expliquez quel risque il couvre (Atelier 03).

</div>

---

## Exercice 3 : Interdire l'image `latest` avec Gatekeeper

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Pod Security ne regarde que la sécurité des pods : il accepte une image `latest`, et ne voit pas les autres objets (Services, Ingress…). Gatekeeper ajoute **vos** règles, sur n'importe quel objet.
* Une règle = un **modèle** (`ConstraintTemplate`, la logique en Rego) + une **contrainte** (où et comment l'appliquer).

</div>

**a) Objectif :** installer Gatekeeper (une seule copie, nœud unique) et exempter les namespaces système.

**Terminal `lab`**

```bash
# Ajoute le dépôt Helm de Gatekeeper
helm repo add gatekeeper https://open-policy-agent.github.io/gatekeeper/charts

# Met à jour la liste des versions de ce dépôt
helm repo update gatekeeper

# Installe Gatekeeper 3.20.1 : une copie, audit toutes les 30 secondes (`-n` : le namespace ; `--create-namespace` : crée le namespace s'il n'existe pas ; `--version` : une version figée du chart, la même pour tous ; `--set` : change une valeur du chart)
helm install gatekeeper gatekeeper/gatekeeper -n gatekeeper-system --create-namespace --version 3.20.1 --set replicas=1 --set auditInterval=30

# Attend que Gatekeeper soit prêt (`--timeout` : abandonne après ce délai)
kubectl rollout status deploy/gatekeeper-controller-manager -n gatekeeper-system --timeout=180s

# Exempte kube-system et gatekeeper-system
kubectl apply -f manifests/gatekeeper/config-exemptions.yaml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

Helm affiche `STATUS: deployed`, puis `deployment "gatekeeper-controller-manager" successfully rolled out`, puis `config.config.gatekeeper.sh/config created`. L'exemption évite que Gatekeeper bloque les composants de Kubernetes lui-même (`kube-system`) ou se bloque lui-même (`gatekeeper-system`).

</div>

**b) Objectif :** installer la règle « tag obligatoire », puis l'activer en mode bloquant.

Gatekeeper sépare deux fichiers : le **template**, la règle écrite en Rego (**quoi** vérifier), et la **contrainte**, qui l'active (**où** et **comment**). Le template est fourni et commenté (`manifests/gatekeeper/template-tag-obligatoire.yaml`) ; vous complétez la contrainte.

| Fichier, ligne | Remplacez `???` par |
| :--- | :--- |
| `contrainte-tag-obligatoire.yaml` : `enforcementAction: ???` | le mode qui **refuse** l'objet, parmi les trois cités en commentaire |

**À faire :** à la commande `micro` ci-dessous, remplacez le `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Le template (Rego) dit **quoi** vérifier ; la contrainte dit **où** et **comment** : `dryrun` ne fait que compter, `warn` avertit, le troisième mode bloque.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 08 — Politique 1 : activation (Constraint)
# Constraint = OÙ et COMMENT appliquer la logique du template.
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: CampusTagObligatoire
metadata:
  name: tag-obligatoire
spec:
  enforcementAction: deny              # dryrun | warn | deny
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Pod"]
      - apiGroups: ["apps"]
        kinds: ["Deployment", "StatefulSet", "DaemonSet"]
    # Pas de « namespaces: » : la règle vaut pour tout le cluster,
    # sauf les namespaces exclus par la Config (kube-system, gatekeeper-system).
```

</details>

**Terminal `lab`**

```bash
# Installe la règle (le template)
kubectl apply -f manifests/gatekeeper/template-tag-obligatoire.yaml

# Attend que Gatekeeper crée le nouveau type d'objet CampusTagObligatoire (`--for=create` : attend que l'objet existe ; `--timeout` : abandonne après ce délai)
kubectl wait --for=create crd/campustagobligatoire.constraints.gatekeeper.sh --timeout=60s

# Ouvre la contrainte : remplacez le ???, puis Ctrl+S et Ctrl+Q
micro manifests/gatekeeper/contrainte-tag-obligatoire.yaml

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' manifests/gatekeeper/contrainte-tag-obligatoire.yaml

# Active la règle sur le cluster
kubectl apply -f manifests/gatekeeper/contrainte-tag-obligatoire.yaml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`constrainttemplate.templates.gatekeeper.sh/campustagobligatoire created`, puis `… condition met` (le type `CampusTagObligatoire` existe), puis `0`, puis la contrainte `tag-obligatoire` `created` : la règle est active, en mode bloquant.

</div>

Si la dernière commande affiche `no matches for kind`, attendez 5 secondes et relancez-la.

**c) Objectif :** tester la règle « tag obligatoire » sur trois images, en simulation.

**Prédire, puis vérifier :** la règle est active. **Avant** de tester, prédisez pour chaque image : **acceptée** ou **refusée** ?

| Image | Votre prédiction |
| :--- | :--- |
| `nginx:latest` | … |
| `nginx` (sans tag) | … |
| `nginx:1.27-alpine` | … |

Puis testez-les en simulation (`--dry-run=server`) : rien n'est créé.

**Terminal `lab`**

```bash
# Image en latest (`--image` : l'image du pod)
kubectl run t1 -n campus-prod --image=nginx:latest --dry-run=server

# Image sans tag
kubectl run t2 -n campus-prod --image=nginx --dry-run=server

# Image avec un tag explicite
kubectl run t3 -n campus-prod --image=nginx:1.27-alpine --dry-run=server
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`denied the request: [tag-obligatoire] … le tag 'latest' est interdit`, puis `… n'a pas de tag`, puis `pod/t3 created (server dry run)`. Avant chaque réponse, une ligne `Warning: would violate PodSecurity "restricted:latest"` peut s'afficher : la production **avertit** au profil strict, sans bloquer (votre modèle).

</div>

![Terminal lab : Gatekeeper refuse nginx:latest et nginx sans tag, accepte nginx:1.27-alpine](images/atelier08-02-gatekeeper-tag-latest.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelle règle Gatekeeper ajouteriez-vous en premier dans votre cluster ? (registres autorisés, labels obligatoires, Ingress sans TLS interdit…)

</div>

---

## Exercice 4 : Déployer une règle sans casser la production

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une nouvelle règle se déploie en trois temps : **`dryrun`** (mesurer), **`warn`** (prévenir), **`deny`** (bloquer).
* La règle 2 vise un autre objet que les pods : les **Services**. Un `NodePort` ouvre un port sur chaque nœud et contourne l'Ingress ; Pod Security ne le voit pas.
* Le Campus de production en a deux, dont la base, publiée « pour pgAdmin » (risque relevé à l'Atelier 03). En `deny`, la règle bloquerait son prochain déploiement.

</div>

**a) Objectif :** déployer une règle nouvelle sans risque : rien n'est bloqué, l'audit compte les objets qui la violent.

Même démarche qu'à l'exercice 3 : un template fourni, une contrainte à compléter. Mais cette fois, la règle est nouvelle : on la pose d'abord sans rien bloquer.

| Fichier, ligne | Remplacez `???` par |
| :--- | :--- |
| `contrainte-nodeport-interdit.yaml` : `enforcementAction: ???` | le mode qui ne bloque **rien** et n'affiche **rien** : il laisse seulement l'audit compter les objets en faute |

**À faire :** à la commande `micro` ci-dessous, remplacez le `???`, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q).

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* On ne déploie jamais une règle nouvelle directement en blocage : on mesure d'abord. Le mode cherché est cité dans le commentaire du fichier, et dans l'objectif de ce bloc.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
# Atelier 08 — Politique 2 : activation, d'abord en mode « dryrun »
# dryrun : rien n'est bloqué, rien n'est affiché ; l'AUDIT liste les violations
#          des objets DÉJÀ présents dans le cluster (status.violations).
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: CampusNodePortInterdit
metadata:
  name: nodeport-interdit
spec:
  enforcementAction: dryrun
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Service"]
    namespaces: ["campus-prod"]
```

</details>

**Terminal `lab`**

```bash
# Installe la règle « NodePort interdit » (le template)
kubectl apply -f manifests/gatekeeper/template-nodeport-interdit.yaml

# Attend que Gatekeeper crée le type CampusNodePortInterdit
kubectl wait --for=create crd/campusnodeportinterdit.constraints.gatekeeper.sh --timeout=60s

# Ouvre la contrainte : remplacez le ???, puis Ctrl+S et Ctrl+Q
micro manifests/gatekeeper/contrainte-nodeport-interdit.yaml

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' manifests/gatekeeper/contrainte-nodeport-interdit.yaml

# Active la contrainte en mode dryrun
kubectl apply -f manifests/gatekeeper/contrainte-nodeport-interdit.yaml
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

le template `created`, `… condition met`, `0`, puis la contrainte `nodeport-interdit` `created`, en mode `dryrun` : rien n'est bloqué.

</div>

Si la dernière commande affiche `no matches for kind`, attendez 5 secondes et relancez-la.

**b) Objectif :** lire, après un passage de l'audit, le nombre d'objets en faute.

La contrainte est en `dryrun` : elle ne bloque rien, mais l'audit de Gatekeeper compte les objets en faute. Il passe toutes les 30 secondes : on attend un passage, puis on lit son bilan.

**Prédire, puis vérifier :** **avant** de lire l'audit, prédisez : combien de Services du Campus de production sont en faute ? Lesquels ? (`kubectl get svc -n campus-prod`, colonne `TYPE`)

**Terminal `lab`**

```bash
# Attend 60 secondes (l'audit passe toutes les 30 secondes)
sleep 60

# Affiche la contrainte : colonne TOTAL-VIOLATIONS
kubectl get campusnodeportinterdit
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`nodeport-interdit   dryrun   2` : les Services `campus-frontend` et `campus-postgres` de la production sont en `NodePort`.

Les colonnes : `NAME` (la contrainte), `ENFORCEMENT-ACTION` (son mode : ici `dryrun`, rien n'est bloqué) et `TOTAL-VIOLATIONS` (le nombre d'objets **déjà présents** dans le cluster qui ne respectent pas la règle). Ce nombre est la liste des corrections à faire **avant** de passer la règle en bloquant.

</div>

**c) Objectif :** passer la règle en avertissement, et voir un Service `NodePort` passer, avec un message.

Vous savez combien d'objets sont en faute. Étape suivante, avant de bloquer : prévenir les équipes, sans encore refuser. Le fichier `contrainte-nodeport-interdit-warn.yaml` est la même contrainte, à une ligne près : `enforcementAction: warn`.

**Prédire, puis vérifier :** **avant** de tester un Service `NodePort`, prédisez : sera-t-il créé ? Que verrez-vous de plus qu'en `dryrun` ?

**Terminal `lab`**

```bash
# Passe la contrainte en mode warn
kubectl apply -f manifests/gatekeeper/contrainte-nodeport-interdit-warn.yaml

# Attend 10 secondes que Gatekeeper prenne le changement
sleep 10

# Teste un Service NodePort, en simulation (`create service nodeport` : crée un Service de ce type ; `--tcp=80` : son port)
kubectl create service nodeport t4 -n campus-prod --tcp=80 --dry-run=server
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`Warning: [nodeport-interdit] Service 't4' : le type NodePort l'expose hors du cluster…`, puis `service/t4 created (server dry run)`.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Que serait-il arrivé si la règle 2 avait été posée directement en `deny`, puis le Campus de production redéployé ?

</div>

**d) Objectif :** désinstaller Gatekeeper, qui gênerait les ateliers suivants.

Gatekeeper gênerait les ateliers suivants. On le retire complètement : règles, outil, types d'objets et namespace.

**Terminal `lab`**

```bash
# Supprime les règles (et leurs contraintes) (`--all` : tous les objets de ce type)
kubectl delete constrainttemplates --all

# Désinstalle Gatekeeper
helm uninstall gatekeeper -n gatekeeper-system

# Supprime les types d'objets de Gatekeeper
kubectl delete crd -l gatekeeper.sh/system=yes

# Supprime le namespace de Gatekeeper
kubectl delete namespace gatekeeper-system
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

des lignes `deleted` pour les règles, `release "gatekeeper" uninstalled`, la suppression des types d'objets de Gatekeeper, puis `namespace "gatekeeper-system" deleted`.

</div>

---

## Livrable : écrire le modèle

**Objectif :** consigner le modèle et ses choix dans `~/livrables/MODELE-RBAC-NETPOL.md`.

**À faire :** ouvrez le livrable (`micro ~/livrables/MODELE-RBAC-NETPOL.md`) et remplissez les parties 2, 3 et 4 en relisant vos trois fichiers : la matrice RBAC (dans `rbac.yaml` : `roleRef` dit quel rôle, `subjects` qui, `namespace` où), la matrice des flux (chaque `from`, `to` et `port` des NetworkPolicies) et les profils PSA (les labels `pod-security.kubernetes.io/…`). Dans la partie 5, notez le choix le plus discutable du modèle et le risque qui reste, puis les deux règles Gatekeeper : laquelle passeriez-vous en `deny`, et quand ?

---

## À retenir

* Un modèle se **conçoit** en deux matrices (droits, flux), se **traduit** en YAML, se **prouve** par des tests `can-i` et réseau.
* Rôles prédéfinis d'abord (`view`, `edit`), rôles sur mesure pour les besoins précis ; jamais de Secrets en lecture « par confort ».
* Pod Security ne voit que les pods ; Gatekeeper ajoute vos règles à l'admission, sur tout objet (ici des Services). Une règle se déploie en `dryrun`, puis `warn`, puis `deny`.

---

## Critères de Validation (Checklist)

- [ ] `verifier-modele.sh` affiche `14/14`.
- [ ] Gatekeeper a refusé une image `latest` et une image sans tag.
- [ ] Vous avez lu l'audit de la règle 2 en `dryrun`.
- [ ] **Livrable :** `~/livrables/MODELE-RBAC-NETPOL.md` a ses matrices remplies et justifiées.

---

## Nettoyage

**Objectif :** remettre la machine propre : le modèle, le cluster partagé et le dossier de l'atelier.

**Terminal `lab`**

```bash
# Supprime les droits du modèle (`--ignore-not-found` : pas d'erreur s'il n'existe pas)
kubectl delete -f manifests/rbac.yaml --ignore-not-found

# Supprime les namespaces du cluster partagé
kubectl delete namespace campus-prod campus-recette monitoring personas --ignore-not-found

# Supprime le dossier de l'atelier
rm -rf ~/atelier08
```
