# Atelier 08 : Proposer un modèle de RBAC et de NetworkPolicies pour un cluster d'entreprise, et l'imposer avec Gatekeeper

### Objectifs Pédagogiques :
* **Concevoir** un modèle de droits (qui fait quoi, où) et de flux réseau (qui parle à qui) pour un cluster partagé.
* **Appliquer** ce modèle, puis le **prouver** par un script de 14 contrôles.
* **Imposer** vos propres règles à l'entrée du cluster avec le contrôleur d'admission Gatekeeper, et **déployer** une règle sans casser la production.

> **Programme Dawan CYB102776-F, module 3** « Renforcer la sécurité d'un cluster Kubernetes » · **atelier fil rouge du module** · Durée : 70 min
>
> Points traités : modèle de RBAC et de Network Policies d'entreprise · règles imposées par un contrôleur d'admission (Gatekeeper).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00).
* **Tout est donné.** Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* **Livrable :** `~/livrables/MODELE-RBAC-NETPOL.md`. Votre travail : lire les fichiers du modèle, remplir le livrable et le justifier.

</div>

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

## Étape 0 : Préparer le cluster partagé (5 min)

**Résumé :** vous créez le cluster partagé (namespaces et comptes, **sans aucun droit**), puis vous copiez le modèle de livrable.

**Terminal `lab`**

```bash
# Se place dans le dossier de l'atelier
cd ~/formation/ateliers/08-Modele-RBAC-NetPol-Gatekeeper

# Crée campus-recette, campus-prod, monitoring et les comptes des personas
bash scripts/preparer-cluster.sh

# Crée le dossier des livrables (s'il n'existe pas)
mkdir -p ~/livrables

# Copie le modèle de livrable (sans écraser un livrable déjà commencé)
cp --update=none starter/MODELE-RBAC-NETPOL.md ~/livrables/
```

**Résumé :** vous lancez le script de vérification pour voir le point de départ.

**Terminal `lab`**

```bash
# Lance les 14 contrôles et affiche les 3 dernières lignes
bash scripts/verifier-modele.sh | tail -3
```

Résultat attendu : un score bas (`Score : …/14`) : aucun droit, aucun flux n'est encore posé.

---

## Exercice 1 : Concevoir avant d'appliquer (15 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* On conçoit le modèle **sur papier** : une matrice des droits, une matrice des flux. Les fichiers YAML ne font que la traduire.
* On réutilise les rôles prédéfinis de Kubernetes (`view`, `edit`) avant d'en écrire.

</div>

**Résumé :** vous lisez les trois fichiers du modèle et un rôle prédéfini.

**Terminal `lab`**

```bash
# Affiche les droits : un bloc commenté par persona
cat manifests/rbac.yaml

# Affiche les flux d'un environnement (servira en recette et en production)
cat manifests/netpol-campus.yaml

# Affiche le profil Pod Security de chaque namespace
cat manifests/namespaces.yaml

# Affiche le début du rôle prédéfini view
kubectl describe clusterrole view | head -20
```

**À faire :** remplissez les parties 2, 3 et 4 du livrable : `micro ~/livrables/MODELE-RBAC-NETPOL.md`.

| Pour remplir… | Cherchez dans les fichiers… |
| :--- | :--- |
| la matrice RBAC | `roleRef` (quel rôle), `subjects` (qui), `namespace` (où) |
| la matrice des flux | chaque `from`, `to` et `port` |
| les profils PSA | les labels `pod-security.kubernetes.io/…` |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le rôle prédéfini `view` ne donne pas accès aux Secrets, mais `edit` si. Qui a `edit`, et où ? Est-ce acceptable ?
2. Pourquoi l'astreinte a-t-elle un rôle sur mesure (`redemarrage`) plutôt que `edit` ?

</div>

---

## Exercice 2 : Appliquer le modèle et le prouver (15 min)

**Résumé :** vous appliquez les droits et les profils PSA, d'abord en simulation.

**Terminal `lab`**

```bash
# Simulation côté serveur : rien n'est modifié, les erreurs s'affichent
kubectl apply --dry-run=server -f manifests/rbac.yaml -f manifests/namespaces.yaml

# Application réelle
kubectl apply -f manifests/rbac.yaml -f manifests/namespaces.yaml
```

**Résumé :** vous appliquez les flux réseau : en recette, en production, puis pour la supervision.

**Terminal `lab`**

```bash
# Flux du Campus en recette
kubectl apply -n campus-recette -f manifests/netpol-campus.yaml

# Les mêmes flux en production
kubectl apply -n campus-prod -f manifests/netpol-campus.yaml

# Flux de la supervision (Prometheus)
kubectl apply -f manifests/netpol-monitoring.yaml
```

**Résumé :** vous posez trois questions à RBAC avec `kubectl auth can-i`, en vous faisant passer pour un compte (`--as`).

**Terminal `lab`**

```bash
# Le développeur peut-il lire les Secrets de production ?
kubectl auth can-i get secrets -n campus-prod --as=system:serviceaccount:personas:developpeur

# L'astreinte peut-elle ouvrir un shell dans un pod de production ?
kubectl auth can-i create pods/exec -n campus-prod --as=system:serviceaccount:personas:astreinte

# Le runner de recette peut-il modifier un Deployment de production ?
kubectl auth can-i patch deployments -n campus-prod --as=system:serviceaccount:campus-recette:runner-bitbucket
```

Résultat attendu : `no` trois fois.

**Résumé :** vous relancez les 14 contrôles : droits, flux réseau et profils.

**Terminal `lab`**

```bash
# Lance les 14 contrôles
bash scripts/verifier-modele.sh
```

Résultat attendu : `Score : 14/14`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Choisissez **un** contrôle du script et expliquez quel risque il couvre (Atelier 03).
2. Partie 5 du livrable : quel choix du modèle est le plus discutable ? Quel risque reste ?

</div>

---

## Exercice 3 : Interdire l'image `latest` avec Gatekeeper (15 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Pod Security ne sait pas tout exiger : il accepte une image `latest` ou un pod sans limites. Gatekeeper ajoute **vos** règles.
* Une règle = un **modèle** (`ConstraintTemplate`, la logique en Rego) + une **contrainte** (où et comment l'appliquer).

</div>

**Résumé :** vous installez Gatekeeper avec Helm (une seule copie, nœud unique), puis vous exemptez les namespaces système.

**Terminal `lab`**

```bash
# Ajoute le dépôt Helm de Gatekeeper
helm repo add gatekeeper https://open-policy-agent.github.io/gatekeeper/charts

# Met à jour la liste des versions de ce dépôt
helm repo update gatekeeper

# Installe Gatekeeper 3.20.1 : une copie, audit toutes les 30 secondes
helm install gatekeeper gatekeeper/gatekeeper -n gatekeeper-system --create-namespace --version 3.20.1 --set replicas=1 --set auditInterval=30

# Attend que Gatekeeper soit prêt
kubectl rollout status deploy/gatekeeper-controller-manager -n gatekeeper-system --timeout=180s

# Exempte kube-system et gatekeeper-system
kubectl apply -f manifests/gatekeeper/config-exemptions.yaml
```

**Résumé :** vous lisez la règle « tag obligatoire », vous l'installez, puis vous l'activez en mode `deny` (bloquer).

**Terminal `lab`**

```bash
# Affiche la règle, écrite en Rego (commentée)
cat manifests/gatekeeper/template-tag-obligatoire.yaml

# Installe la règle
kubectl apply -f manifests/gatekeeper/template-tag-obligatoire.yaml

# Attend que Gatekeeper crée le nouveau type d'objet CampusTagObligatoire
kubectl wait --for=create crd/campustagobligatoire.constraints.gatekeeper.sh --timeout=60s

# Active la règle sur campus-prod
kubectl apply -f manifests/gatekeeper/contrainte-tag-obligatoire.yaml
```

Si la dernière commande affiche `no matches for kind`, attendez 5 secondes et relancez-la.

**Résumé :** vous testez trois images, en simulation (`--dry-run=server`) : rien n'est créé.

**Terminal `lab`**

```bash
# Image en latest : refusée
kubectl run t1 -n campus-prod --image=nginx:latest --dry-run=server

# Image sans tag : refusée
kubectl run t2 -n campus-prod --image=nginx --dry-run=server

# Image avec un tag explicite : acceptée
kubectl run t3 -n campus-prod --image=nginx:1.27-alpine --dry-run=server
```

Résultat attendu : `denied the request: [tag-obligatoire] … le tag 'latest' est interdit`, puis `… n'a pas de tag`, puis `pod/t3 created (server dry run)`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelle règle Gatekeeper ajouteriez-vous en premier dans votre cluster ? (registres autorisés, labels obligatoires, pas de `hostPath`…)

</div>

---

## Exercice 4 : Déployer une règle sans casser la production (15 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une nouvelle règle se déploie en trois temps : **`dryrun`** (mesurer), **`warn`** (prévenir), **`deny`** (bloquer).
* La règle 2 exige `requests` et `limits` : le Campus de départ ne les a pas. En `deny`, elle le casserait.

</div>

**Résumé :** vous installez la règle 2 et l'activez en mode `dryrun` : rien n'est bloqué, l'audit compte les objets qui la violent.

**Terminal `lab`**

```bash
# Installe la règle « ressources obligatoires »
kubectl apply -f manifests/gatekeeper/template-ressources-obligatoires.yaml

# Attend que Gatekeeper crée le type CampusRessourcesObligatoires
kubectl wait --for=create crd/campusressourcesobligatoires.constraints.gatekeeper.sh --timeout=60s

# Affiche la contrainte : repérez enforcementAction: dryrun
cat manifests/gatekeeper/contrainte-ressources-obligatoires.yaml

# Active la contrainte en mode dryrun
kubectl apply -f manifests/gatekeeper/contrainte-ressources-obligatoires.yaml
```

**Résumé :** vous attendez un passage de l'audit, puis vous lisez le nombre de violations.

**Terminal `lab`**

```bash
# Attend 60 secondes (l'audit passe toutes les 30 secondes)
sleep 60

# Affiche la contrainte : colonne TOTAL-VIOLATIONS
kubectl get campusressourcesobligatoires
```

Résultat attendu : `ressources-obligatoires   dryrun   …` avec un nombre de violations non nul : les objets du Campus de production.

**Résumé :** vous passez la règle en mode `warn`, puis vous testez un pod sans limites : il passe, avec un avertissement.

**Terminal `lab`**

```bash
# Affiche la différence entre les deux fichiers : seule la ligne enforcementAction change
diff manifests/gatekeeper/contrainte-ressources-obligatoires.yaml manifests/gatekeeper/contrainte-ressources-obligatoires-warn.yaml

# Passe la contrainte en mode warn
kubectl apply -f manifests/gatekeeper/contrainte-ressources-obligatoires-warn.yaml

# Attend 10 secondes que Gatekeeper prenne le changement
sleep 10

# Teste un pod sans requests ni limits, en simulation
kubectl run t4 -n campus-prod --image=nginx:1.27-alpine --dry-run=server
```

Résultat attendu : des lignes `Warning: [ressources-obligatoires] …`, puis `pod/t4 created (server dry run)`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Que serait-il arrivé si la règle 2 avait été posée directement en `deny`, et que le nœud avait redémarré ?
2. Notez les deux règles dans la partie 5 du livrable : laquelle passeriez-vous en `deny`, et quand ?

</div>

**Résumé :** vous désinstallez Gatekeeper : il gênerait les ateliers suivants.

**Terminal `lab`**

```bash
# Supprime les règles (et leurs contraintes)
kubectl delete constrainttemplates --all

# Désinstalle Gatekeeper
helm uninstall gatekeeper -n gatekeeper-system

# Supprime les types d'objets de Gatekeeper
kubectl delete crd -l gatekeeper.sh/system=yes

# Supprime le namespace de Gatekeeper
kubectl delete namespace gatekeeper-system
```

---

## À retenir

* Un modèle se **conçoit** en deux matrices (droits, flux), se **traduit** en YAML, se **prouve** par des tests `can-i` et réseau.
* Rôles prédéfinis d'abord (`view`, `edit`), rôles sur mesure pour les besoins précis ; jamais de Secrets en lecture « par confort ».
* Gatekeeper ajoute vos règles à l'admission ; une règle se déploie en `dryrun`, puis `warn`, puis `deny`.

---

## Critères de Validation (Checklist)

- [ ] `verifier-modele.sh` affiche `14/14`.
- [ ] Gatekeeper a refusé une image `latest` et une image sans tag.
- [ ] Vous avez lu l'audit de la règle 2 en `dryrun`.
- [ ] **Livrable :** `~/livrables/MODELE-RBAC-NETPOL.md` a ses matrices remplies et justifiées.

---

## Nettoyage

**Résumé :** vous supprimez le modèle et le cluster partagé (Gatekeeper est déjà désinstallé).

**Terminal `lab`**

```bash
# Supprime les droits du modèle
kubectl delete -f manifests/rbac.yaml --ignore-not-found

# Supprime les namespaces du cluster partagé
kubectl delete namespace campus-prod campus-recette monitoring personas --ignore-not-found
```
