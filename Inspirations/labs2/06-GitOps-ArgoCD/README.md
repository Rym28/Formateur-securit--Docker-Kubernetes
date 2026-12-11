# Atelier 06 : Déploiement continu GitOps avec Argo CD

### Objectifs Pédagogiques :
* **Connecter** Argo CD au dépôt Git de l'application.
* **Déclencher** une synchronisation.
* **Observer** la réconciliation automatique de l'état de l'application.

> Programme MG7080 : chapitre 7 « Déploiement continu GitOps avec Argo CD » · Objectif 6. **Tout est donné** : les fichiers s'écrivent seuls ; vous lancez les commandes et vous observez.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) : `ssh bootstrap` fonctionne, le cluster répond, le CLI `argocd` est installé. **Argo CD est déjà installé dans votre cluster** : vous n'avez rien à installer.
* **Fournis par le formateur :** votre identifiant GitLab.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab.
* **Branche de départ :** `main`, dans le dépôt **`padel365/gitops`**. Ce dépôt contient le chart de Padel365 (`charts/padel365`) et un dossier par stagiaire (`envs/<prenom>`).
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**.

</div>

---

## Contexte Métier

Jusqu'ici, Padel365 était déployé à la main, avec `helm upgrade`. L'équipe adopte **GitOps** : le dépôt Git décrit l'application voulue, et **Argo CD**, installé dans le cluster, fait en sorte que le cluster lui ressemble, en permanence.

```text
Vous -> git push -> dépôt gitops  <- Argo CD (dans le cluster) lit Git, compare, applique -> namespace padel365-dev
```

| Mot | Ce qu'il veut dire |
| :--- | :--- |
| **Application** | l'objet Argo CD qui relie **un dossier Git** (où lire) à **un namespace** (où appliquer) |
| **Synced / OutOfSync** | le cluster est conforme à Git, ou non |
| **Healthy** | les pods déployés fonctionnent |
| **Réconciliation** | Argo CD compare Git et le cluster, et corrige l'écart |

**En résumé :** Git dit ce qu'on veut, Argo CD le fait exister, et le remet en place si quelqu'un y touche.

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Remplacez `<prenom>` par votre prénom en minuscules, sans accent, **une seule fois** : à l'étape 0. Ensuite, la variable `PRENOM` s'en charge.
* Les fichiers YAML ne sont **pas** à remplir : une commande les écrit pour vous, avec les bonnes adresses. Vous les lisez, et on vous explique chaque ligne.
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer le terminal

**À faire :** ouvrez un terminal sur `bootstrap`.

**AWS CloudShell**

```bash
# Ouvre une session SSH sur bootstrap
ssh bootstrap
```

**À faire :** donnez votre prénom au terminal, une fois pour toutes.

**Terminal `bootstrap`**

```bash
# Votre prénom, en minuscules, sans accent (exemple : PRENOM=lea)
PRENOM=<prenom>
# Vérifie : doit afficher votre prénom
echo $PRENOM
```

**À faire :** préparez un namespace vide pour l'application, et donnez au cluster le droit de télécharger les images de l'usine.

**Terminal `bootstrap`**

```bash
# Supprime Padel365 s'il a été installé à la main (Atelier 03) ; sans effet sinon
kubectl delete namespace padel365-dev --ignore-not-found
# Recrée le namespace de l'application
kubectl create namespace padel365-dev
# Range votre jeton GitLab dans JETON : collez-le, puis Entrée (rien ne s'affiche, c'est voulu)
read -s JETON
# Crée le secret d'accès au registre de l'usine (identifiant GitLab + jeton)
kubectl create secret docker-registry gitlab-registry -n padel365-dev \
  --docker-server=$REGISTRE --docker-username=<votre identifiant GitLab> --docker-password="$JETON"
```

**À faire :** récupérez le dépôt GitOps et placez-vous sur sa branche de départ, `main`.

**Terminal `bootstrap`**

```bash
# Revient dans le dossier personnel
cd ~
# Clone le dépôt GitOps (si Git répond « already exists », il est déjà cloné : passez à la ligne suivante)
git clone "$GITLAB_URL/padel365/gitops.git"
# Entre dans le dépôt
cd ~/gitops
# Récupère les branches à jour depuis GitLab
git fetch origin
# Se place sur la branche main (Git peut répondre « Already on 'main' » : c'est bon)
git switch main
# Met votre copie à jour avec la branche main de GitLab
git pull origin main
# Vérifie la branche : doit afficher main
git branch --show-current
```

**À faire :** connectez le CLI `argocd` à Argo CD, avec le compte `admin`.

**Terminal `bootstrap`**

```bash
# Les 7 composants d'Argo CD doivent être Running
kubectl get pods -n argocd
# Affiche les nœuds : relevez l'INTERNAL-IP de la ligne k8s-control
kubectl get nodes -o wide
# Range cette adresse dans NOEUD : remplacez 10.0.1.23 par la valeur lue
NOEUD=10.0.1.23
# Affiche le mot de passe d'admin, généré par Argo CD à son installation : copiez la première ligne
argocd admin initial-password -n argocd
# Connexion (--insecure : certificat auto-signé) ; au mot de passe, collez celui copié
argocd login $NOEUD:30443 --username admin --insecure
```

Résultat attendu : `'admin:login' logged in successfully`.

![Terminal bootstrap : adresses internes des nœuds, mot de passe initial (masqué), puis connexion du CLI argocd réussie](img/atelier06-argocd-acces.png)

**À faire :** ouvrez aussi l'**interface web** d'Argo CD, dans votre navigateur. Vous la garderez ouverte pendant tout l'atelier.

1. Relevez l'adresse **publique** de `k8s-control` : console AWS, **EC2** → **Instances**, ligne **`k8s-control`**, colonne **Adresse IPv4 publique**. (Le terminal utilise l'adresse **interne**, `NOEUD` ; votre navigateur, qui est sur Internet, utilise l'adresse **publique**.)
2. Ouvrez cette adresse, en **https**, sur le port **30443** :

    ```text
    https://<IP publique de k8s-control>:30443
    ```

3. Le navigateur affiche « Votre connexion n'est pas privée » : c'est normal, Argo CD utilise un certificat qu'il a fabriqué lui-même. Cliquez sur **Paramètres avancés** (*Advanced*), puis sur **Continuer vers … (non sécurisé)** (*Continue to … (unsafe)*).

    ![Avertissement de certificat du navigateur : le lien Continue to 184.195.150.247 (unsafe), encadré en rouge](img/atelier06bis-argocd-1-certificat.png)

4. Sur la page de connexion, saisissez **Username** `admin`, et dans **Password** le mot de passe copié avec `argocd admin initial-password`. Cliquez sur **SIGN IN**.

    ![Page de connexion d'Argo CD : Username admin, Password, et le bouton SIGN IN, encadrés en rouge](img/atelier06bis-argocd-2-connexion.png)

Vous arrivez sur la page **Applications**. Elle est vide pour l'instant : votre application apparaîtra à l'exercice 2.

**En résumé :** `https://<IP publique de k8s-control>:30443`, accepter le certificat, `admin` et le mot de passe initial.

<details class="warning" markdown>
<summary><strong>Nouveau terminal ?</strong></summary>

Les variables disparaissent avec le terminal : refaites `PRENOM=<prenom>`, `NOEUD=…` et `cd ~/gitops`.

</details>

---

## Exercice 1 : Connecter Argo CD au dépôt Git de l'application

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Votre environnement est **un fichier dans Git** : on déploie en écrivant dans Git, pas en tapant `helm`.
* Argo CD doit avoir le droit de **lire** le dépôt : on le lui donne une fois.

</div>

### Étape 1 : Décrire votre environnement dans Git

Le dépôt contient le **chart** (comment déployer Padel365, le même pour tous) et, pour chaque stagiaire, un fichier de **valeurs** (les réglages de son déploiement). Vous allez créer le vôtre.

**À faire :** créez votre dossier, puis laissez la commande suivante écrire votre fichier de valeurs. Elle remplace d'elle-même `$REGISTRE` par l'adresse du registre de l'usine.

**Terminal `bootstrap`**

```bash
# Votre dossier dans le dépôt
mkdir -p envs/$PRENOM
# Écrit le fichier envs/<prenom>/values.yaml (tout ce qui est entre les deux EOF)
cat > envs/$PRENOM/values.yaml <<EOF
imagePullSecrets:
  - name: gitlab-registry
api:
  replicas: 2
  image:
    repo: $REGISTRE/padel365/padel365/api
    tag: "1.4.0"
web:
  image:
    repo: $REGISTRE/padel365/padel365/web
    tag: "1.4.0"
  service:
    type: NodePort
    nodePort: 30365
EOF
# Affiche le fichier écrit
cat envs/$PRENOM/values.yaml
```

| Ligne | Ce qu'elle veut dire |
| :--- | :--- |
| `imagePullSecrets: gitlab-registry` | le **nom** du secret créé à l'étape 0, pour télécharger les images (le mot de passe, lui, n'est jamais dans Git) |
| `api.replicas: 2` | deux exemplaires de l'API |
| `image.repo` et `tag: "1.4.0"` | quelle image, dans quelle version : celles du registre de l'usine |
| `web.service: NodePort 30365` | le site sera joignable sur le port `30365` de chaque nœud |

**En résumé :** ce fichier décrit **votre** Padel365 : la version, le nombre d'exemplaires, l'adresse du site. Il ne contient aucun secret.

**À faire :** publiez votre fichier dans Git, sur la branche `main`.

**Terminal `bootstrap`**

```bash
# Prépare uniquement votre dossier
git add envs/$PRENOM
# Crée le commit
git commit -m "env($PRENOM): padel365 1.4.0"
# Intègre les commits de vos collègues, depuis la branche main de GitLab
git pull --rebase origin main
# Publie sur la branche main du dépôt gitops
git push origin main
```

Résultat attendu : `1 file changed`, puis le `push` vers `main`.

### Étape 2 : Donner à Argo CD l'accès au dépôt

Le dépôt est **privé** : Argo CD a besoin de vos identifiants pour le **lire**. On les lui donne une fois ; c'est lui qui viendra chercher les changements.

**Terminal `bootstrap`**

```bash
# Enregistre le dépôt et vos identifiants dans Argo CD (le jeton est dans JETON depuis l'étape 0)
argocd repo add "$GITLAB_URL/padel365/gitops.git" --username <votre identifiant GitLab> --password "$JETON"
# Liste les dépôts connus d'Argo CD : la colonne STATUS doit afficher Successful
argocd repo list
```

![Terminal bootstrap : dépôt gitops ajouté à Argo CD, statut Successful](img/atelier06-repo-list.png)

<details class="tip" markdown>
<summary><strong>Indice : JETON est vide (nouveau terminal)</strong></summary>

Refaites `read -s JETON`, collez votre jeton GitLab, puis relancez `argocd repo add`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans quel fichier, et sur quelle branche, se trouve maintenant la description de votre Padel365 ?
2. Qui va lire ce fichier : vous, ou Argo CD ?

</div>

---

## Exercice 2 : Déclencher une synchronisation

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une **Application** relie un dossier Git à un namespace.
* Sans automatisation, Argo CD **voit** l'écart, mais attend votre ordre pour le combler : c'est la **synchronisation**.

</div>

### Étape 1 : Créer l'Application

**À faire :** laissez la commande écrire votre fichier `~/application.yaml`, puis lisez l'explication.

**Terminal `bootstrap`**

```bash
# Écrit ~/application.yaml (hors du dépôt), avec votre prénom et l'adresse de GitLab
cat > ~/application.yaml <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: padel365-$PRENOM
  namespace: argocd
spec:
  project: default
  source:
    repoURL: $GITLAB_URL/padel365/gitops.git
    targetRevision: main
    path: charts/padel365
    helm:
      valueFiles:
        - ../../envs/$PRENOM/values.yaml
  destination:
    server: https://kubernetes.default.svc
    namespace: padel365-dev
EOF
# Affiche le fichier écrit
cat ~/application.yaml
```

| Bloc | Ce qu'il veut dire |
| :--- | :--- |
| `kind: Application` | un objet d'Argo CD (ajouté à Kubernetes à son installation) ; il s'écrit comme un Deployment |
| `metadata` | son nom, `padel365-<prenom>`, et son rangement : le namespace `argocd` |
| `source` | **où lire** : le dépôt `gitops`, la branche `main`, le dossier du chart, et **votre** fichier de valeurs (chemin compté depuis le chart, d'où `../../`) |
| `destination` | **où appliquer** : ce cluster-ci, namespace `padel365-dev` |

**En résumé :** l'Application dit à Argo CD « lis ce dossier de Git, et fais-le exister dans ce namespace ».

**À faire :** créez l'Application, puis regardez son état, **sans rien synchroniser**.

**Terminal `bootstrap`**

```bash
# Crée l'objet Application dans le cluster
kubectl apply -f ~/application.yaml
# Affiche son état et la liste de ses objets (si c'est vide, attendez 10 secondes et relancez)
argocd app get padel365-$PRENOM
```

Résultat attendu, dans le terminal : `Sync Status: OutOfSync`, `Health Status: Missing`, et 7 objets `OutOfSync`.

**À faire :** voyez la même chose dans l'**interface web**.

1. Ouvrez la page des applications (ou rechargez-la) :

    ```text
    https://<IP publique de k8s-control>:30443/applications
    ```

    Votre application apparaît sous forme de **tuile**, `padel365-<prenom>`, avec la bordure **jaune** et l'état **Missing** et **OutOfSync**.

    ![Page Applications d'Argo CD : la tuile padel365-testeur, Status Missing et OutOfSync, encadrés en rouge](img/atelier06bis-argocd-3-tuile-outofsync.png)

2. Cliquez sur le **nom** de la tuile. Vous arrivez sur la page de l'application ; son adresse directe est :

    ```text
    https://<IP publique de k8s-control>:30443/applications/argocd/padel365-<prenom>
    ```

    ![Page de l'application padel365-testeur : SYNC STATUS OutOfSync en haut, la colonne des 7 objets à droite, et le filtre OutOfSync 7 à gauche, encadrés en rouge](img/atelier06bis-argocd-4-objets-outofsync.png)

| Où regarder | Ce que vous voyez | Ce que cela veut dire |
| :--- | :--- | :--- |
| en haut, **APP HEALTH** et **SYNC STATUS** | `Missing` et `OutOfSync` | l'application n'existe pas encore, et le cluster n'est pas conforme à Git |
| à droite, **l'arbre** | les 7 objets que Git décrit : `padel365-db` (`secret`), trois `svc` (Services), deux `deploy` (Deployments), et la base (`sts`, plus bas) | chaque objet porte deux petites icônes jaunes : le fantôme = `Missing`, la flèche = `OutOfSync` |
| à gauche, **SYNC STATUS** | `OutOfSync 7` | 7 objets ne sont pas encore dans le cluster |

**En résumé :** Argo CD a lu Git et connaît les 7 objets à créer, mais aucun n'existe encore : tout est jaune, en attente de votre ordre.

**Pourquoi ?** Git décrit 7 objets (Services, Deployments, base de données…) qui **n'existent pas encore** dans le cluster : Argo CD voit l'écart (`OutOfSync`) et les objets manquants (`Missing`). Mais il ne fait rien tout seul : il attend votre ordre.

### Étape 2 : Synchroniser

**À faire :** donnez l'ordre de synchroniser, attendez que tout soit prêt, puis vérifiez.

**Terminal `bootstrap`**

```bash
# Ordre de synchronisation : Argo CD crée dans le cluster ce que Git décrit
argocd app sync padel365-$PRENOM
# Attend que l'application soit saine (4 minutes au plus)
argocd app wait padel365-$PRENOM --health --timeout 240
# Les pods : 2 API, 1 site, 1 base, tous Running
kubectl get pods -n padel365-dev
# La version déployée, à travers le site
curl http://$NOEUD:30365/api/version
```

Résultat attendu : `Synced` et `Healthy`, 4 pods `Running`, et `"commit":"1.4.0"`. Un pod de l'API peut afficher `RESTARTS 1` : il a démarré avant la base de données, puis a redémarré tout seul ; c'est normal. Dans l'interface web, sur la même page (`…/applications/argocd/padel365-<prenom>`), tout passe au **vert** : **Healthy** et **Synced**, et l'arbre relie maintenant chaque Deployment à ses pods.

![Application dans Argo CD après synchronisation : Healthy, Synced ; chaque Deployment relié à son ReplicaSet puis à ses pods](img/atelier06-argocd-synced-healthy.png)

<details class="tip" markdown>
<summary><strong>Indice : l'application reste Progressing ou Degraded</strong></summary>

* `ImagePullBackOff` dans `kubectl get pods -n padel365-dev` : le secret `gitlab-registry` est faux ; refaites-le (étape 0) et relancez `argocd app sync`.
* `ComparisonError` dans `argocd app get` : votre fichier de valeurs n'a pas été poussé ; refaites le `git push origin main` de l'exercice 1.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

3. Avant `argocd app sync`, des pods tournaient-ils dans `padel365-dev` ? Pourquoi ?
4. Avez-vous tapé `helm` ou `kubectl apply` sur le chart ? Qui a créé les pods ?

</div>

---

## Exercice 3 : Observer la réconciliation automatique

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une modification faite à la main, hors de Git, s'appelle une **dérive** : Argo CD la voit.
* Avec la **réparation automatique**, il l'annule : Git reste la seule façon de changer le cluster.

</div>

### Étape 1 : Provoquer une dérive

**À faire :** modifiez le cluster **sans passer par Git** : passez l'API à 5 exemplaires. Puis demandez à Argo CD ce qu'il en pense.

**Terminal `bootstrap`**

```bash
# Modification à la main : 5 exemplaires de l'API au lieu de 2
kubectl scale deploy/padel365-api -n padel365-dev --replicas=5
# L'état de l'application : elle n'est plus conforme
argocd app get padel365-$PRENOM
# L'écart, ligne par ligne : < le cluster, > Git
argocd app diff padel365-$PRENOM
```

Résultat attendu : `OutOfSync`, et dans le `diff` : `<   replicas: 5` (le cluster) contre `>   replicas: 2` (Git). Argo CD a **vu** l'écart, mais ne l'a pas corrigé : la synchronisation est encore manuelle.

![Terminal bootstrap : API passée à 5 répliques, application OutOfSync, le diff montre replicas 5 dans le cluster et 2 dans Git](img/atelier06-derive.png)

### Étape 2 : Activer la réparation automatique

**À faire :** passez l'application en synchronisation **automatique**, avec réparation des dérives.

**Terminal `bootstrap`**

```bash
# Synchronisation automatique + réparation des dérives + suppression de ce qui disparaît de Git
argocd app set padel365-$PRENOM --sync-policy automated --self-heal --auto-prune
```

**En résumé :** Git devient la seule source de vérité. Ce qu'on ajoute dans Git est créé dans le cluster, ce qu'on y modifie est appliqué, ce qu'on en retire est supprimé, et toute modification faite à la main sur le cluster est annulée.

| Option | Ce qu'elle fait | Exemple |
| :--- | :--- | :--- |
| `--sync-policy automated` | Argo CD applique Git **tout seul**, sans attendre `argocd app sync` | un commit passe `replicas: 2` à `3` : le 3ᵉ pod de l'API apparaît sans aucune commande |
| `--self-heal` | il **annule** les modifications faites à la main (les dérives) | le `kubectl scale --replicas=5` de l'étape 1 est défait : l'API revient à 2 |
| `--auto-prune` | il **supprime** du cluster ce qui a disparu de Git | un Service retiré du chart puis commité disparaît aussi du cluster |

Sans `--self-heal`, Argo CD signalerait les modifications faites à la main sans les corriger. Sans `--auto-prune`, il créerait et modifierait des objets mais n'en supprimerait jamais.

**À faire :** observez l'API revenir à 2 exemplaires, puis supprimez le site à la main et regardez-le revenir.

**Terminal `bootstrap`**

```bash
# L'API : revient à 2/2 (si vous lisez encore 3/5 ou 5/5, attendez une minute et relancez)
kubectl get deploy padel365-api -n padel365-dev
# Supprime le site à la main
kubectl delete deploy padel365-web -n padel365-dev
# Le site : il est déjà revenu (colonne AGE : quelques secondes)
kubectl get deploy -n padel365-dev
```

Résultat attendu : `padel365-api 2/2`, et `padel365-web` recréé, avec un âge de quelques secondes.

![Terminal bootstrap : automatisation activée, l'API revient à 2 répliques, le frontend supprimé est recréé en quelques secondes](img/atelier06-self-heal.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

5. Combien d'exemplaires a l'API maintenant ? Qui a fait ce changement, et d'après quoi ?
6. Un collègue veut corriger la production en urgence avec `kubectl edit`. Que va-t-il se passer ? Que doit-il faire à la place ?

</div>

---

## Nettoyer, ou repartir de zéro

**À faire :** à la fin de l'atelier, ou pour le recommencer, retirez ce que vous avez créé.

**Terminal `bootstrap`**

```bash
# Supprime l'Application dans Argo CD
kubectl -n argocd delete application padel365-$PRENOM --ignore-not-found
# Supprime le namespace avec tout ce qu'il contient : pods, base, volume, secret
kubectl delete namespace padel365-dev --ignore-not-found
# Retire le dépôt déclaré dans Argo CD (« No resources found » : il n'y en avait pas)
kubectl -n argocd delete secret -l argocd.argoproj.io/secret-type=repository
# Retire votre dossier du dépôt GitOps
cd ~/gitops
git rm -r envs/$PRENOM
git commit -m "env($PRENOM): fin de l'atelier"
git pull --rebase origin main
git push origin main
# Supprime vos fichiers locaux
cd ~
rm -rf ~/gitops ~/application.yaml
```

**En résumé :** on efface l'Application, ses objets, la connexion au dépôt et votre dossier Git. Argo CD, lui, reste installé.

---

## À retenir

* En GitOps, **Git décrit l'état voulu** ; Argo CD, dans le cluster, le **lit** et le fait exister.
* **Connecter** le dépôt donne à Argo CD le droit de lire ; l'**Application** relie un dossier Git à un namespace.
* **Synchroniser**, c'est appliquer Git au cluster : à la main (`argocd app sync`) ou automatiquement.
* La **réconciliation** défait toute modification faite à la main : pour changer le cluster, on change Git.

---

## Critères de Validation (Checklist)

- [ ] `argocd repo list` affiche `Successful` pour le dépôt `gitops`.
- [ ] Avant la synchronisation, l'application est `OutOfSync` / `Missing` ; après, `Synced` / `Healthy`.
- [ ] `curl http://$NOEUD:30365/api/version` affiche `"commit":"1.4.0"`.
- [ ] Après `kubectl scale … --replicas=5`, `argocd app diff` montre l'écart avec Git.
- [ ] Avec l'automatisation, l'API revient seule à 2 exemplaires et le site supprimé réapparaît.
