# Atelier 03 bis : Kubernetes et Helm, version allégée

### Objectifs Pédagogiques :
* **Écrire** un chart Helm pour l'application.
* **Paramétrer** les valeurs du chart.
* **Déployer** l'application et **vérifier** son bon fonctionnement.

> Programme MG7080 : chapitre 4 « Orchestration de conteneurs avec Kubernetes et Helm » · Objectif 3. Version allégée de l'[Atelier 03](../03-Kubernetes-Helm/README.md) : les trois mises en situation du programme, sans les parties facultatives (lecture des manifestes bruts, suppression d'un pod, livraison défectueuse, retour arrière, calcul du coût).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) : AWS CloudShell, `ssh bootstrap`, cluster `k8s-control`, `k8s-worker-1`, `k8s-worker-2` à l'état `Ready`. `kubectl` et `helm` sont prêts sur `bootstrap`.
* **Fournis par le formateur :** votre identifiant GitLab.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab.
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `pratique-4.2-depart`.
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**.

</div>

---

## Contexte Métier

À l'Atelier 02, Padel365 tournait avec Docker Compose sur **un seul hôte** : si la machine tombe, Padel365 tombe, et personne ne relance un conteneur arrêté. L'équipe passe sur le cluster Kubernetes, et emballe l'application dans un **chart Helm** : le même chart sert pour `dev` et pour la production, seules les **valeurs** changent.

| Terme Helm | Ce que c'est pour Padel365 |
| :--- | :--- |
| **Chart** | Le dossier `charts/padel365` : les manifestes de Padel365, écrits sous forme de **templates** |
| **Template** | Un manifeste Kubernetes où certaines valeurs sont remplacées par des expressions `{{ … }}` |
| **Values** | Les réglages injectés dans les templates : répliques, images, type de Service |
| **Release** | Une installation du chart dans le cluster, ici `padel365` dans le namespace `padel365-dev` |

**En résumé :** un chart, c'est des templates + des valeurs ; Helm les assemble et installe le résultat dans le cluster.

Votre mission en trois temps : compléter le template de l'API, écrire vos valeurs, puis déployer et vérifier.

```text
helm upgrade --install  ->  Deployment padel365-api (2 répliques) + Service
                            Deployment padel365-web (1 réplique)  + Service NodePort 30365
                            StatefulSet padel365-db (PostgreSQL)  + Service + volume
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez.
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter (`Ctrl+C` / `Ctrl+V` pour copier-coller). Dans CloudShell, collez avec `Ctrl+Maj+V`.

</div>

---

## Étape 0 : Préparer le terminal `bootstrap`

**À faire :** ouvrez le terminal `bootstrap` depuis CloudShell.

**AWS CloudShell**

```bash
# Ouvre un terminal sur la machine bootstrap (sortie : exit)
ssh bootstrap
```

**À faire :** vérifiez que le cluster est prêt, récupérez Padel365 sur la branche de départ, puis placez-vous dans le chart.

**Terminal `bootstrap`**

```bash
# Vérifie que les 3 nœuds du cluster sont Ready
kubectl get nodes
# Clone le dépôt Padel365 (identifiants enregistrés à l'Atelier 01 ; sinon : identifiant GitLab, puis jeton)
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365-k8s
# Bascule sur la branche de départ de l'atelier
git -C ~/padel365-k8s switch pratique-4.2-depart
# Se place dans le chart (toutes les commandes suivantes partent d'ici)
cd ~/padel365-k8s/charts/padel365
```

Les 3 nœuds doivent être `Ready`. Si `git clone` répond `already exists`, le dépôt est déjà là : passez à la commande suivante.

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** supprimez la release, le namespace et le clone de l'atelier précédent.

**Terminal `bootstrap`**

```bash
# Désinstalle la release Helm
helm uninstall padel365 -n padel365-dev
# Supprime le namespace et ce qui reste dedans (volume de la base)
kubectl delete namespace padel365-dev
# Supprime le clone local
rm -rf ~/padel365-k8s
```

Puis reprenez l'étape 0.

</details>

---

## Exercice 1 : Écrire le chart Helm

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un chart est un dossier : `Chart.yaml` (son identité), `values.yaml` (les valeurs par défaut), `templates/` (les manifestes).
* Dans un template, `{{ .Values.api.replicas }}` est remplacé, au déploiement, par la valeur `api.replicas` lue dans les fichiers de valeurs.

</div>

### Étape 1 : Découvrir le chart

**À faire :** listez le contenu du chart, puis lisez son identité et ses valeurs par défaut.

**Terminal `bootstrap`**

```bash
# Liste les fichiers du chart et ses templates
ls . templates
# Affiche l'identité du chart : nom, version, appVersion
cat Chart.yaml
# Affiche les valeurs par défaut, injectées dans les templates
cat values.yaml
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Combien de répliques de l'API `values.yaml` prévoit-il ? Sous quelle clé ?
2. Dans `values.yaml`, sous quelles clés se trouvent le dépôt (`repo`) et l'étiquette (`tag`) de l'image de l'API ?

</div>

### Étape 2 : Compléter le template de l'API

Le template `templates/web-deployment.yaml` est complet : il vous sert de **modèle**. Dans `templates/api-deployment.yaml`, cinq parties ont été remplacées par `???`.

**À faire :** affichez les expressions du modèle `web`, puis ouvrez le template de l'API.

**Terminal `bootstrap`**

```bash
# Affiche les expressions Helm du template web, avec leur numéro de ligne
grep -n "{{" templates/web-deployment.yaml
# Ouvre le template de l'API dans l'éditeur
micro templates/api-deployment.yaml
```

Remplacez chaque `???` en vous inspirant du modèle `web`, où il suffit le plus souvent de remplacer `web` par `api` :

| Ligne avec `???` | Ce qu'il faut écrire |
| :--- | :--- |
| `replicas:` | le nombre de répliques de l'API, lu dans les valeurs |
| `image:` | `repo`, deux-points, `tag` de l'image de l'API, lus dans les valeurs, le tout entre guillemets |
| `ports:` | le nom `http` et le port `8080` |
| `SPRING_DATASOURCE_USERNAME` | l'utilisateur de la base (clé `db.user`), entre guillemets : expression donnée sous le tableau |
| `resources:` | tout le bloc `resources` de l'API, recopié depuis les valeurs (même ligne que dans `web`, avec `api`) |

**En résumé :** chaque `???` devient une lecture de valeur ; seul le port est écrit en dur.

Pour l'utilisateur de la base, écrivez `value: {{ .Values.db.user | quote }}` : `quote` entoure la valeur de guillemets, pour qu'elle reste du texte.

<details class="tip" markdown>
<summary><strong>Indice : à quoi ressemble une ligne complétée ?</strong></summary>

Pour les répliques, le modèle `web` contient `replicas: {{ .Values.web.replicas }}` : pour l'API, visez `.Values.api.replicas`. Faites de même pour `image` et `resources`. L'indentation des lignes ne doit pas changer.

</details>

### Étape 3 : Vérifier le rendu sans rien déployer

`helm lint` contrôle la structure du chart ; `helm template` remplit les templates et affiche les manifestes obtenus, **sans** contacter le cluster.

**À faire :** vérifiez qu'il ne reste aucun `???`, que le chart est valide, puis affichez le Deployment de l'API tel que Helm le génère.

**Terminal `bootstrap`**

```bash
# Compte les ??? restants : doit afficher 0 (helm lint ne repère pas un ??? isolé)
grep -c "???" templates/api-deployment.yaml
# Vérifie la structure et la syntaxe du chart
helm lint .
# Génère le seul Deployment de l'API, sans rien installer
helm template padel365 . --show-only templates/api-deployment.yaml
```

Résultat attendu : `0`, puis `1 chart(s) linted, 0 chart(s) failed`, puis un manifeste avec `replicas: 1`, l'image `registry.usine.local/padel365/padel365/api:1.4.0` (adresse d'exemple du chart) et les mémoires `256Mi` / `512Mi`.

<details class="tip" markdown>
<summary><strong>Indice : <code>helm lint</code> échoue, ou le rendu est faux</strong></summary>

* `error converting YAML to JSON` : une ligne remplacée n'a plus la bonne indentation. Comparez avec `web-deployment.yaml`.
* `nil pointer evaluating …` : faute de frappe dans le chemin d'une valeur (par exemple `resource` sans `s`).

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans le manifeste généré, qu'est devenue l'expression de la ligne `image:` ?
2. Un `replicas: ???` oublié est-il du YAML valide ? Pourquoi compter les `???` avec `grep` en plus de `helm lint` ?

</div>

---

## Exercice 2 : Paramétrer les valeurs du chart

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* On ne modifie jamais le chart pour un cas particulier : on ajoute un **fichier de valeurs**.
* Plusieurs fichiers `-f` se superposent : le **dernier** l'emporte, clé par clé.

</div>

### Étape 1 : Écrire vos valeurs

`values-dev.yaml` contient les réglages communs aux environnements de développement (dont le tag `1.4.0` des images). Votre fichier y ajoute ce qui est propre à votre cluster :

| Besoin | Valeur |
| :--- | :--- |
| Accès au registre privé | le secret `gitlab-registry`, créé à l'étape 2 |
| API | 2 répliques ; image `<REGISTRE>/padel365/padel365/api` |
| Frontend | image `<REGISTRE>/padel365/padel365/web` ; Service `NodePort` sur le port `30365` |

**En résumé :** votre fichier ne contient que ce qui change pour votre cluster ; le reste vient du chart.

**À faire :** affichez l'adresse du registre, puis créez `~/mes-valeurs.yaml` (hors du chart) en complétant le squelette ci-dessous.

**Terminal `bootstrap`**

```bash
# Affiche l'adresse du registre de l'usine : c'est elle qui remplace <REGISTRE>
echo $REGISTRE
# Crée et ouvre votre fichier de valeurs, dans votre dossier personnel
micro ~/mes-valeurs.yaml
```

Squelette à recopier, puis à compléter (remplacez chaque `???`) :

```yaml
imagePullSecrets:
  - name: ???
api:
  replicas: ???
  image:
    repo: ???
web:
  image:
    repo: ???
  service:
    type: ???
    nodePort: ???
```

Dans un fichier YAML, `$REGISTRE` n'est pas remplacé : recopiez l'adresse affichée. Avec le registre `registry.44-217-239-104.sslip.io`, la ligne de l'API s'écrit `repo: registry.44-217-239-104.sslip.io/padel365/padel365/api`. Pas de `:1.4.0` à la fin : le tag vient de `values-dev.yaml`.

### Étape 2 : Donner au cluster l'accès au registre

Le registre de l'usine est **privé** : sans identifiants, les nœuds ne peuvent pas télécharger les images (`ImagePullBackOff`). Kubernetes lit ces identifiants dans un **Secret**, que le chart cite par `imagePullSecrets`.

**À faire :** créez le namespace, puis le secret d'accès au registre, sans écrire votre jeton en clair dans l'historique.

**Terminal `bootstrap`**

```bash
# Crée le namespace de l'application
kubectl create namespace padel365-dev
# Range votre jeton GitLab dans la variable JETON : collez-le, puis Entrée (rien ne s'affiche, c'est voulu)
read -s JETON
# Enregistre vos identifiants du registre dans un Secret du namespace (remplacez <identifiant GitLab>)
kubectl create secret docker-registry gitlab-registry -n padel365-dev --docker-server=$REGISTRE --docker-username=<identifiant GitLab> --docker-password="$JETON"
```

Résultat attendu : `namespace/padel365-dev created`, puis `secret/gitlab-registry created`.

### Étape 3 : Vérifier la fusion des valeurs

**À faire :** **sans rien installer**, générez le chart avec `values-dev.yaml` puis vos valeurs, et contrôlez le Deployment de l'API et les Services.

**Terminal `bootstrap`**

```bash
# Génère le Deployment de l'API avec les deux fichiers de valeurs : le dernier -f l'emporte
helm template padel365 . -f values-dev.yaml -f ~/mes-valeurs.yaml --show-only templates/api-deployment.yaml
# Génère les Services : repérez le type et le nodePort de padel365-web
helm template padel365 . -f values-dev.yaml -f ~/mes-valeurs.yaml --show-only templates/services.yaml
```

Résultat attendu : `replicas: 2`, l'image de l'API à l'adresse de **votre** registre avec le tag `1.4.0`, et le Service `padel365-web` en `NodePort` sur `30365`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vous n'avez pas écrit de `tag` dans `mes-valeurs.yaml`. D'où vient le `1.4.0` des images ?
2. Que se passerait-il pour `api.replicas` si vous inversiez l'ordre : `-f ~/mes-valeurs.yaml -f values-dev.yaml` ?

</div>

---

## Exercice 3 : Déployer et vérifier

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* `helm upgrade --install` installe la release si elle n'existe pas, la met à jour sinon : la même commande sert à chaque livraison.
* Un déploiement se vérifie à trois niveaux : la release (Helm), les pods (Kubernetes), la réponse de l'application.

</div>

### Étape 1 : Installer la release

**À faire :** installez la release `padel365` dans le namespace `padel365-dev`, avec vos deux fichiers de valeurs, puis suivez le démarrage des pods.

**Terminal `bootstrap`**

```bash
# Installe (ou met à jour) la release padel365 avec les valeurs dev, puis les vôtres
helm upgrade --install padel365 . -n padel365-dev -f values-dev.yaml -f ~/mes-valeurs.yaml
# Suit en continu les pods du namespace (Ctrl+C pour arrêter)
kubectl get pods -n padel365-dev --watch
```

Attendez que les 4 pods soient `Running` et `READY 1/1` (en général moins d'une minute), puis `Ctrl+C`. Un ou deux redémarrages de l'API (`RESTARTS` à 1 ou 2) au début sont normaux : elle démarre avant que la base soit prête, et Kubernetes la relance.

<details class="tip" markdown>
<summary><strong>Indice : un pod ne démarre pas</strong></summary>

* `ErrImagePull` / `ImagePullBackOff` : `kubectl describe pod -n padel365-dev <pod>` affiche la raison en bas (`Events`). `not found` : adresse du registre erronée dans `~/mes-valeurs.yaml`. `unauthorized` : le secret `gitlab-registry` manque ou porte un mauvais jeton (exercice 2, étape 2).
* `padel365-api` reste en `0/1` plus de deux minutes : `kubectl logs -n padel365-dev deploy/padel365-api` en donne la raison.

</details>

### Étape 2 : Vérifier le déploiement

**À faire :** vérifiez la release et les Services, puis affichez l'adresse interne des nœuds.

**Terminal `bootstrap`**

```bash
# Affiche la release, sa révision et son statut
helm list -n padel365-dev
# Affiche les Services : le frontend est en NodePort 30365
kubectl get svc -n padel365-dev
# Affiche les nœuds avec leur adresse interne (colonne INTERNAL-IP)
kubectl get nodes -o wide
```

**À faire :** rangez l'adresse interne d'un nœud dans la variable `NOEUD`, puis demandez sa version à Padel365. Prenez n'importe quel nœud de la liste, control plane ou worker : un Service NodePort ouvre le port 30365 sur **tous** les nœuds du cluster, et chacun relaie la requête vers un pod du frontend, où qu'il tourne.

**Terminal `bootstrap`**

```bash
# Remplacez 10.0.1.23 par l'INTERNAL-IP de l'un des nœuds affichés ci-dessus (peu importe lequel)
NOEUD=10.0.1.23
# Demande la version déployée au frontend (NodePort 30365), qui relaie /api vers l'API
curl $NOEUD:30365/api/version
```

Résultat attendu : `{"application":"padel365-api","version":"1.4.0","commit":"1.4.0"}`.

Pour ouvrir Padel365 dans votre navigateur : `http://<IP publique d'un nœud>:30365`. Les IP publiques des nœuds se lisent dans la console AWS (**EC2** → **Instances**), comme dans l'annexe « Ouvrir une application du cluster dans votre navigateur » de l'Atelier 00.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quel statut et quel numéro de révision `helm list` affiche-t-il ?
2. Combien de pods de l'API tournent ? Quelle valeur, dans quel fichier, a fixé ce nombre ?
3. Pourquoi peut-on interroger le port `30365` de **n'importe quel** nœud, même celui qui n'héberge pas le frontend ?

</div>

### Étape 3 : Désinstaller la release

À l'Atelier 06, c'est **Argo CD** qui déploiera Padel365 dans `padel365-dev`. Libérez le namespace :

**À faire :** désinstallez la release, puis supprimez le namespace.

**Terminal `bootstrap`**

```bash
# Désinstalle la release et tous ses objets
helm uninstall padel365 -n padel365-dev
# Supprime le namespace et ce qui reste dedans (secret, volume de la base)
kubectl delete namespace padel365-dev
```

---

## À retenir

* Un **chart** Helm = `Chart.yaml` + des **templates** + des **values** : `{{ .Values.… }}` est remplacé par la valeur au déploiement.
* `helm lint` et `helm template` vérifient le chart **sans** toucher au cluster.
* On paramètre par des **fichiers de valeurs** superposés (`-f`), jamais en modifiant le chart : le dernier fichier l'emporte.
* `helm upgrade --install` crée ou met à jour une **release** ; on vérifie ensuite la release (`helm list`), les pods (`kubectl get pods`) et la réponse de l'application (`curl`).

Padel365 tourne désormais sur un cluster qui le relance tout seul. Reste un geste manuel à chaque version : construire les images, lancer les tests et pousser dans le registre à la main. L'Atelier 04 le confie à un **pipeline Jenkins**.

---

## Critères de Validation (Checklist)

- [ ] `grep -c "???" templates/api-deployment.yaml` affiche `0`, et `helm lint .` affiche `0 chart(s) failed`.
- [ ] `helm template padel365 . -f values-dev.yaml -f ~/mes-valeurs.yaml` montre 2 répliques de l'API et le Service web en `NodePort` sur `30365`.
- [ ] Avant la désinstallation, `helm list -n padel365-dev` affichait la release `padel365` à l'état `deployed`, et `kubectl get pods -n padel365-dev` 4 pods `Running` et `1/1`.
- [ ] `curl $NOEUD:30365/api/version` renvoyait la version `1.4.0`.
- [ ] La release est désinstallée et le namespace `padel365-dev` supprimé.
