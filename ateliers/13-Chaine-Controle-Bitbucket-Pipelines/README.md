# Atelier 13 : Définir une chaîne de contrôle de sécurité, de la build à la production (Bitbucket Pipelines)

### Objectifs Pédagogiques :
* **Relier** Bitbucket à votre machine par un runner auto-hébergé, sans exposer l'API du cluster.
* **Lancer** une chaîne dont chaque contrôle bloque : secrets, Dockerfiles, configurations, image.
* **Corriger** ce que la chaîne refuse, et **encadrer** ce qui reste par des exceptions datées.
* **Livrer** en production par **digest**, après un clic humain, avec un compte Kubernetes limité.

> **Programme Dawan CYB102776-F, module 4** « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · **atelier fil rouge du module** · Durée : 90 min
>
> Points traités : chaîne de contrôle de sécurité de la build à la production · scans d'images et de configuration dans la CI/CD (Bitbucket Pipelines, l'outil des stagiaires ; version GitHub Actions en annexe).

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00). Gardez aussi **Bitbucket** ouvert dans votre navigateur.
* **À créer avant l'atelier :** un compte **Bitbucket Cloud** gratuit, avec un espace de travail (*workspace*) personnel, **et la vérification en deux étapes activée** (avatar → *Personal Bitbucket settings* → *Two-step verification*). Sans elle, Bitbucket refuse d'activer Pipelines.
    1. Choisissez **Authenticator app**, puis scannez le QR code avec Google Authenticator, Microsoft Authenticator ou Authy et saisissez le code à 6 chiffres.

        ![Page Two-step verification methods : les choix Authenticator app et Security key](images/atelier13-01-2fa-choix-methode.png)

    2. Vérifiez que la page **Méthodes de validation en deux étapes** affiche **App d'authentification : Activé**. Conservez la **clé de récupération** donnée à l'activation, hors de la machine `lab` (ne versionnez jamais cette clé).

        ![Méthodes de validation en deux étapes : App d'authentification marquée Activé, clé de récupération disponible](images/atelier13-02-2fa-activee.png)
* **Tout est donné** : le pipeline et les corrections. Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper. Remplacez seulement les valeurs entre `< >`.
* **Livrable :** `~/livrables/CHAINE-CONTROLE.md`.

</div>

---

## Contexte Métier

L'équipe de l'Université Horizon livre le Campus avec **Bitbucket Pipelines**. Son pipeline tient en trois lignes : construire, pousser, déployer. Tout part en production, y compris un mot de passe oublié ou une bibliothèque vulnérable. Vous allez le remplacer par une **chaîne de contrôle**.

```text
   dev ──push──►  ┌─ 1. secrets (gitleaks) ─────────┐
                  ├─ 2. Dockerfiles (hadolint) ─────┤   un seul échec : rien n'est publié
   main ─merge─►  ├─ 3. configurations (trivy) ─────┤
                  └─ 4. image : build, scan, SBOM ──┘
                                  │  main seulement
                                  ▼
                  5. publier ──► registre 127.0.0.1:5000 ──► 6. déployer en production
                                 (digest sha256:…)           (clic humain, compte limité)
```

Le pipeline s'exécute sur **votre machine `lab`**, grâce à un **runner auto-hébergé** : c'est lui qui appelle Bitbucket, aucun port n'est ouvert vers votre cluster. En contrepartie, il exécute le code de toute branche poussée : c'est une machine sensible.

---

## Étape 0 : Préparer la machine `lab` (5 min)

**Résumé :** vous lancez le script de préparation (environ 5 minutes). Il installe gitleaks et Java, démarre un registre local, déploie le Campus et crée le compte limité du pipeline, `bitbucket-deployer`.

**Terminal `lab`**

```bash
# Retire le registre de l'atelier 05 (même port) ; sans effet si vous ne l'avez pas fait
bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh

# Prépare la machine pour cet atelier
bash ~/formation/ateliers/13-Chaine-Controle-Bitbucket-Pipelines/scripts/preparer-atelier.sh

# Copie les fichiers de l'atelier dans ~/atelier13
cp -r ~/formation/ateliers/13-Chaine-Controle-Bitbucket-Pipelines/starter ~/atelier13
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Les lignes `[OK]` s'enchaînent de `1/8` à `8/8`, puis :

```text
==> Vérifications finales
    [OK] bbrunner peut utiliser Docker
    [OK] le déployeur peut patcher campus-backend
    [OK] le déployeur ne peut PAS lire les Secrets
    [OK] le Campus répond sur le NodePort 30080

Préparation terminée. Reprenez l'énoncé à l'exercice 1.
```

</details>

Le script a créé l'utilisateur `bbrunner` (le runner tournera sous ce compte, pas sous le vôtre) et le fichier `/home/bbrunner/.kube/campus-deployer.yaml` : la clé du compte `bitbucket-deployer`, valable **8 heures**, rangée hors du dépôt.

<details class="warning" markdown>
<summary><strong>Le script s'arrête sur Gatekeeper</strong></summary>

Gatekeeper (Atelier 08) refuserait l'image du registre local.

**Résumé :** vous désinstallez Gatekeeper et repartez d'un namespace `campus` neuf, puis vous relancez le script de préparation.

**Terminal `lab`**

```bash
# Supprime les règles de Gatekeeper
kubectl delete constrainttemplates --all

# Désinstalle Gatekeeper
helm uninstall gatekeeper -n gatekeeper-system

# Supprime ses types d'objets (CRD)
kubectl delete crd -l gatekeeper.sh/system=yes

# Supprime son namespace
kubectl delete namespace gatekeeper-system --ignore-not-found

# Supprime le namespace campus et ses NetworkPolicies (le script le recrée)
kubectl delete namespace campus --ignore-not-found
```

Le jeton du déployeur a expiré (après une nuit, par exemple) ? Relancer le script de préparation en crée un nouveau.

</details>

---

## Exercice 1 : Relier Bitbucket à `lab` (25 min)

### Étape 1 : Créer le dépôt et y pousser le Campus

**Résumé :** vous créez un dépôt vide dans Bitbucket.

**Navigateur (Bitbucket)**

1. **Create** → **Repository**. Project : créez `campus` si on vous en demande un.
2. Repository name : `campus-portal`. Laissez **Private repository** coché.
3. Include a README : **No** ; Include .gitignore : **No** ; Default branch name : `main`. Validez.

**Résumé :** vous créez une clé SSH sur `lab`, réservée à Bitbucket, puis vous affichez sa partie publique.

**Terminal `lab`**

```bash
# Crée une paire de clés (sans phrase secrète : machine de lab, détruite après la formation)
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket

# Indique à SSH d'utiliser cette clé pour ssh.bitbucket.org (l'adresse SSH de Bitbucket)
cat ~/atelier13/ssh-config-bitbucket >> ~/.ssh/config

# Protège le fichier de configuration SSH
chmod 600 ~/.ssh/config

# Affiche la clé publique, à copier
cat ~/.ssh/bitbucket.pub
```

**Résumé :** vous donnez cette clé publique à Bitbucket.

**Navigateur (Bitbucket)**

1. Roue dentée → **Personal Bitbucket settings** → **SSH keys** → **Add key** (*Ajouter une clé*).
2. Name : `lab-formation`. Collez la clé (la ligne `ssh-ed25519 …`), laissez **Aucune expiration**, puis validez.

    ![Fenêtre Ajouter une clé SSH : nom lab-formation, clé publique collée, aucune expiration](images/atelier13-03-cle-ssh-ajout.png)

3. La clé `lab-formation` apparaît dans la liste.

    ![Page SSH keys : la clé lab-formation est enregistrée](images/atelier13-04-cle-ssh-liste.png)

**Résumé :** vous préparez le dossier du dépôt avec les trois parties du Campus et la liste des fichiers à ne jamais versionner.

**Terminal `lab`**

```bash
# Crée le dossier du dépôt et s'y place
mkdir ~/campus-portal
cd ~/campus-portal

# Copie le backend, le frontend et le chart Helm du Campus
cp -r ~/formation/campus-app/backend .
cp -r ~/formation/campus-app/frontend .
cp -r ~/formation/campus-app/campus-chart .

# Copie la liste des fichiers à ne jamais versionner (clés, kubeconfig…)
cp ~/atelier13/gitignore .gitignore
```

**Résumé :** vous créez le dépôt Git et son premier commit. Remplacez `<prenom>`.

**Terminal `lab`**

```bash
# Crée le dépôt Git, avec main comme branche
git init -b main

# Indique votre nom et votre adresse (factice) pour les commits
git config user.name "<prenom>"
git config user.email "<prenom>@example.com"

# Ajoute tous les fichiers, puis crée le premier commit
git add .
git commit -m "Campus Summer Portal : version de départ"
```

**Résumé :** vous reliez le dépôt local à Bitbucket, puis vous poussez. Remplacez `<espace>` par le nom de votre workspace.

**Terminal `lab`**

```bash
# Déclare le dépôt Bitbucket comme destination « origin »
git remote add origin git@ssh.bitbucket.org:<espace>/campus-portal.git

# Pousse la branche main (répondez yes à la première connexion)
git push -u origin main
```

Résultat attendu : dans **Bitbucket**, l'onglet **Source** montre `backend`, `frontend` et `campus-chart`.

![Onglet Source du dépôt campus-portal : dossiers backend, campus-chart et frontend](images/atelier13-05-depot-source.png)

### Étape 2 : Démarrer le runner

**Résumé :** vous déclarez un runner « Linux Shell » dans Bitbucket.

**Navigateur (Bitbucket, dépôt `campus-portal`)**

1. **Repository settings** → **Pipelines** → **Settings** : activez **Enable Pipelines**.
2. **Repository settings** → **Pipelines** → **Runners** → **Add runner** (runner **du dépôt**, pas du workspace).
3. System and architecture : **Linux Shell** ; Runner name : `lab`. Les étiquettes `self.hosted` et `linux.shell` se remplissent seules. Cliquez sur **Next**.

    ![Runner installation, étape Configure : Linux Shell, nom lab, étiquettes self.hosted et linux.shell](images/atelier13-06-runner-configuration.png)
4. **Gardez cette page ouverte** : elle affiche les commandes à lancer, et le secret n'est montré qu'une fois.

**Résumé :** vous ouvrez un terminal qui survit à la déconnexion (tmux), puis vous devenez l'utilisateur `bbrunner`.

**Terminal `lab`**

```bash
# Ouvre une session tmux nommée « runner »
tmux new -s runner

# Dans tmux : prend l'identité de l'utilisateur dédié au runner
sudo -iu bbrunner
```

**Résumé :** vous collez les commandes affichées par Bitbucket, **une par une** : téléchargement, extraction, démarrage. Mettez une **espace devant** la dernière (`./start.sh …`) : le secret n'entrera pas dans l'historique.

1. Attendez la ligne `ONLINE` dans le journal du runner.
2. Détachez la session tmux : `Ctrl+B`, puis `D`. Le runner continue de tourner (`tmux attach -t runner` pour y revenir).

Résultat attendu : dans **Bitbucket**, page **Runners**, le runner `lab` est **ONLINE**, avec les étiquettes `self.hosted` et `linux.shell`.

![Page Runners : le runner de dépôt lab, étiquettes self.hosted et linux.shell, statut ONLINE](images/atelier13-07-runner-online.png)

<details class="tip" markdown>
<summary><strong>Indice : le runner reste OFFLINE</strong></summary>

* `UnsupportedClassVersionError` : Java est trop ancien. `java -version` doit afficher 25.
* `Permission denied` : vérifiez que vous êtes bien `bbrunner` (`whoami`).
* Page Bitbucket fermée trop tôt : supprimez le runner dans **Runners** et recommencez l'ajout.

</details>

### Étape 3 : Vérifier les droits du pipeline

**Résumé :** depuis votre session `ubuntu` (hors tmux), vous devenez `bbrunner` et vous demandez au cluster ce que le compte du pipeline a le droit de faire.

**Terminal `lab`**

```bash
# Prend l'identité de bbrunner
sudo -iu bbrunner

# Le pipeline peut-il modifier campus-backend ?
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i patch deployment/campus-backend -n campus

# Peut-il lire les Secrets ?
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i get secrets -n campus

# Peut-il agir dans un autre namespace ?
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i list pods -n kube-system

# Revient à l'utilisateur ubuntu
exit
```

Résultat attendu : `yes`, puis `no`, puis `no`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un collègue pousse sur une branche `test` un pipeline contenant `- cat ~/.kube/campus-deployer.yaml`. Que se passe-t-il ? Qui doit donc pouvoir écrire dans ce dépôt ?
2. Le jeton du déployeur est volé. Que peut faire l'attaquant avec ce **seul** jeton, et pendant combien de temps ?

</div>

---

## Exercice 2 : Lancer la chaîne : le pipeline rouge (15 min)

**Résumé :** vous créez la branche `dev`, vous y copiez le pipeline fourni, puis vous le lisez.

**Terminal `lab`**

```bash
# Se place dans le dépôt
cd ~/campus-portal

# Crée la branche dev et s'y place
git switch -c dev

# Copie le pipeline fourni
cp ~/atelier13/bitbucket-pipelines.yml .

# Affiche le pipeline (chaque partie est commentée)
cat bitbucket-pipelines.yml
```

Les points clés du pipeline :

| Dans le pipeline | Ce que ça fait |
| :--- | :--- |
| `--exit-code 1` (gitleaks, trivy) | le step **échoue** au premier problème : c'est ce qui en fait une barrière |
| `--severity HIGH,CRITICAL --ignore-unfixed` | seules les failles graves **et corrigeables** bloquent |
| `docker inspect … RepoDigests` | l'empreinte exacte (digest) de l'image publiée, transmise au déploiement |
| `trigger: manual` | le déploiement attend un **clic humain** |
| `rollout status … \|\| rollout undo` | en cas d'échec, retour automatique à la version précédente |

**Résumé :** vous poussez le pipeline sur `dev`, **sans rien corriger** du Campus.

**Terminal `lab`**

```bash
# Ajoute le pipeline au dépôt
git add bitbucket-pipelines.yml

# Crée le commit
git commit -m "ci: chaine de controle"

# Pousse la branche dev vers Bitbucket
git push -u origin dev
```

**Résumé :** pendant que le pipeline **#1** tourne (3 à 6 minutes, page **Pipelines** de Bitbucket), vous ouvrez le livrable.

**Terminal `lab`**

```bash
# Crée le dossier des livrables
mkdir -p ~/livrables

# Copie le modèle du livrable (sans écraser un livrable déjà commencé)
cp --update=none ~/atelier13/CHAINE-CONTROLE.md ~/livrables/

# Ouvre le livrable dans micro
micro ~/livrables/CHAINE-CONTROLE.md
```

<details class="example" markdown>
<summary><strong>Résultat attendu : le pipeline #1 échoue, à deux endroits</strong></summary>

| Step | Verdict | Ce que dit le journal |
| :--- | :---: | :--- |
| 1. Secrets | vert | `no leaks found` |
| 2. Dockerfiles | vert | rien |
| 3. Configurations | **rouge** | `DS-0002 (HIGH)` sur les deux Dockerfiles (pas de `USER`) ; `KSV-0014` et `KSV-0118` sur le chart |
| 4. Image | **rouge** | une cinquantaine de failles, presque toutes dans les bibliothèques Java |

Aucun step 5 ni 6 : `dev` ne publie pas.

![Step 3 en échec : trivy config signale des erreurs de configuration dans les Dockerfiles et le chart](images/atelier13-08-pipeline-rouge-step3.png)

![Step 4 en échec : trivy image trouve 4 failles dans Ubuntu et 45 dans app.jar](images/atelier13-09-pipeline-rouge-step4.png)

</details>

<details class="tip" markdown>
<summary><strong>Indice : le pipeline échoue pour une autre raison</strong></summary>

* **Aucun runner** : `tmux attach -t runner` ; le runner est-il `ONLINE` ?
* **`permission denied` sur le socket Docker** : dans tmux, arrêtez le runner (`Ctrl+C`), tapez `exit`, puis `sudo -iu bbrunner` et relancez `./start.sh …`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. hadolint (step 2) est vert, alors que le backend tourne en root. Quel step l'a vu ? Qu'en déduisez-vous sur le choix des outils ?
2. D'où viennent la plupart des failles de l'image : du système, ou de l'application ?

</div>

---

## Exercice 3 : Corriger et revérifier : le pipeline vert (20 min)

On **corrige** ce qui peut l'être, on **date** ce qui ne peut pas l'être aujourd'hui, on ne **désactive** jamais un contrôle.

**Résumé :** vous remplacez les deux Dockerfiles par leur version corrigée (utilisateur non-root, correctifs Ubuntu).

**Terminal `lab`**

```bash
# Montre les différences du Dockerfile du backend
diff backend/Dockerfile ~/atelier13/correctifs/backend.Dockerfile

# Remplace le Dockerfile du backend
cp ~/atelier13/correctifs/backend.Dockerfile backend/Dockerfile

# Remplace le Dockerfile du frontend
cp ~/atelier13/correctifs/frontend.Dockerfile frontend/Dockerfile
```

Résultat attendu : le `diff` montre l'ajout de `apt-get upgrade` et de `USER 10001:10001`.

**Résumé :** vous appliquez la montée de version Spring Boot `3.2.4` → `4.2.0`, préparée par l'équipe de développement : elle corrige les bibliothèques Java.

**Terminal `lab`**

```bash
# Applique le correctif fourni
git apply ~/atelier13/spring-boot-4.2.patch

# Liste les fichiers modifiés par le correctif
git diff --stat backend/
```

**Résumé :** le chart Helm n'est pas déployé par ce pipeline : vous acceptez ses deux alertes **par écrit**, jusqu'à une date limite.

**Terminal `lab`**

```bash
# Affiche la date dans 30 jours (à recopier)
date -d "+30 days" +%F

# Copie le fichier d'exceptions à la racine du dépôt
cp ~/atelier13/correctifs/trivyignore .trivyignore

# Ouvre le fichier : remplacez les deux ECHEANCE par cette date, puis Ctrl+S et Ctrl+Q
micro .trivyignore
```

Résultat attendu : deux lignes du type `KSV-0014 exp:2027-01-11`, chacune sous sa justification. À cette date, Trivy signalera de nouveau le problème : l'exception ne s'oublie pas.

**Résumé :** vous enregistrez les corrections et vous poussez : le pipeline **#2** démarre.

**Terminal `lab`**

```bash
# Ajoute toutes les modifications
git add -A

# Crée le commit
git commit -m "fix: conteneurs non root, Spring Boot 4.2.0, exceptions datees du chart"

# Pousse sur dev
git push
```

Pendant le pipeline **#2**, remplissez les parties 2, 3 et 4 du livrable.

<details class="example" markdown>
<summary><strong>Résultat attendu : le pipeline #2 est vert</strong></summary>

Les quatre steps sont verts. Le scan du step 4 n'affiche plus que le tableau `Report Summary`, avec `0` partout, et l'onglet **Artifacts** propose `sbom-backend.cdx.json`.

![Pipeline vert : le scan du step 4 affiche 0 faille pour Ubuntu et pour app.jar](images/atelier13-10-pipeline-vert-scan.png)

![Onglet Artefacts du step 4 : le fichier sbom-backend.cdx.json](images/atelier13-11-pipeline-vert-sbom.png)

</details>

<details class="warning" markdown>
<summary><strong>Le step 4 reste rouge : une faille est parue depuis la préparation de l'atelier</strong></summary>

C'est la vie normale d'une chaîne de contrôle. Prévenez le formateur, puis : **corrigez** si une version corrigée existe (colonne `Fixed Version`) ; **sinon**, ajoutez la CVE à `.trivyignore` avec sa justification et une échéance de **7 jours**. Ne baissez pas le seuil et ne retirez pas `--exit-code`.

</details>

---

## Exercice 4 : Protéger `main`, livrer en production, terminer le livrable (25 min)

### Étape 1 : Interdire le push direct sur `main`

**Résumé :** vous ajoutez une restriction sur la branche `main`.

**Navigateur (Bitbucket)**

1. **Repository settings** → **Branch restrictions** → **Add a branch restriction**, branche `main`.
2. **Write access** : personne. **Merge via pull request** : vous.
3. Décochez **Allow rewriting branch history** et **Allow deleting this branch**.
4. Onglet **Merge settings** (ou *Merge checks*) : au moins **1 successful build**. Enregistrez.

**Résumé :** vous tentez un push direct sur `main` (il doit être refusé), puis vous annulez ce commit d'essai.

**Terminal `lab`**

```bash
# Passe sur la branche main et crée un commit vide
git switch main
git commit --allow-empty -m "push direct"

# Tente de le pousser directement sur main : doit être refusé
git push origin main

# Supprime le commit vide, puis revient sur la branche dev
git reset --hard origin/main
git switch dev
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
remote: Permission denied to update branch main.
To ssh.bitbucket.org:<espace>/campus-portal.git
 ! [remote rejected] main -> main (pre-receive hook declined)
error: failed to push some refs to 'ssh.bitbucket.org:<espace>/campus-portal.git'
```

</details>

Si le push passe, la restriction n'est pas enregistrée.

![Branch restrictions sur main : écriture interdite à tous, merge via pull request, au moins 1 build réussi](images/atelier13-12-restriction-main.png)

En plan gratuit, les *merge checks* ne font qu'**avertir** : la vraie barrière est la chaîne elle-même, car `main` rejoue tous les contrôles avant de publier.

### Étape 2 : Fusionner et déployer

**Résumé :** vous fusionnez `dev` dans `main` par une pull request, puis vous approuvez le déploiement.

**Navigateur (Bitbucket)**

1. **Pull requests** → **Create** : de `dev` vers `main`. Relisez les différences, puis **Merge**.
2. Le pipeline **#3** démarre sur `main` : quatre contrôles, puis **5. Publier**. Il s'arrête et attend.
3. Avant de cliquer, demandez-vous : qu'est-ce que je vérifie pour approuver ? Puis lancez le step 6 avec **Deploy**.

    ![Pipeline de main : step 5 vert avec le digest sha256 de l'image, step 6 en attente du bouton Deploy](images/atelier13-13-main-digest-attente.png)

    La fenêtre de confirmation liste les commits et les différences qui partent en production : c'est ce que vous approuvez.

    ![Fenêtre Deploy build to Production environment : commits et différences à approuver, bouton Deploy](images/atelier13-14-deploy-confirmation.png)

4. Le step 6 devient vert : le Deployment utilise l'image désignée par son digest, celui publié au step 5.

    ![Step 6 vert : kubectl get deployment affiche l'image 127.0.0.1:5000/campus/backend@sha256:…](images/atelier13-15-deploy-reussi.png)

    ![Liste des pipelines : échecs sur dev, puis succès sur dev et sur main](images/atelier13-16-liste-pipelines.png)

**Résumé :** une fois le step 6 vert, vous contrôlez ce qui tourne vraiment.

**Terminal `lab`**

```bash
# Affiche le Deployment : la colonne IMAGES montre une empreinte (digest), pas un tag
kubectl -n campus get deployment campus-backend -o wide

# Relie l'empreinte au commit : le tag porte les 7 premiers caractères du commit
docker images --digests 127.0.0.1:5000/campus/backend

# Affiche l'utilisateur du conteneur : ce n'est plus root (0)
kubectl -n campus exec deploy/campus-backend -- id -u

# Interroge le Campus à travers le frontend
curl -s http://127.0.0.1:30080/api/dashboard
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
$ kubectl -n campus get deployment campus-backend -o wide
NAME             READY   UP-TO-DATE   AVAILABLE   AGE   CONTAINERS   IMAGES                                                     …
campus-backend   1/1     1            1           23m   backend      127.0.0.1:5000/campus/backend@sha256:7d0ff793cd91…6b25eee   …

$ docker images --digests 127.0.0.1:5000/campus/backend
REPOSITORY                      TAG       DIGEST                     IMAGE ID       CREATED          SIZE
127.0.0.1:5000/campus/backend   49ff645   sha256:7d0ff793cd91…6b25eee   7d0ff793cd91   59 seconds ago   674MB

$ kubectl -n campus exec deploy/campus-backend -- id -u
10001

$ curl -s http://127.0.0.1:30080/api/dashboard
{"departments":3,"publishedOffers":3,"applications":2,"pendingApplications":1,"acceptedApplications":1}
```

Le digest de la colonne `IMAGES` est le même que celui de `docker images` (et que celui affiché au step 5) ; le tag `49ff645` est le début du commit fusionné sur `main`. Vos valeurs seront différentes, mais ces égalités doivent se vérifier.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le step 6 échoue</strong></summary>

* `Unauthorized` : le jeton a expiré (8 heures). Relancez le script de préparation (Étape 0), puis le step.
* `forbidden` : la commande touche autre chose que `campus-backend`.
* Délai dépassé : le retour arrière a déjà remis l'ancienne version ; regardez `kubectl -n campus get events`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Avec votre kubeconfig d'administrateur, vous remettez à la main l'image `regaieg/campus:backend-1.0.0`. Quel contrôle de la chaîne vous arrête ? Qu'est-ce qui pourrait le faire (Atelier 08) ?
2. Une faille critique paraît demain dans Tomcat. Personne ne pousse de code : qui prévient l'équipe ? (indice : **Pipelines** → **Schedules**)

</div>

### Étape 3 : Terminer le livrable

**Résumé :** vous terminez `~/livrables/CHAINE-CONTROLE.md` (parties 5 et 6, puis la grille de 14 critères : un point seulement si vous avez la preuve), et vous y joignez le pipeline et les exceptions.

**Terminal `lab`**

```bash
# Copie le pipeline dans les livrables
cp ~/campus-portal/bitbucket-pipelines.yml ~/livrables/

# Copie le fichier d'exceptions dans les livrables
cp ~/campus-portal/.trivyignore ~/livrables/trivyignore.txt

# Compte les ??? qui restent à remplir (objectif : 0)
grep -c '???' ~/livrables/CHAINE-CONTROLE.md
```

---

## À retenir

* Une chaîne de contrôle **bloque** : code de retour, seuil écrit, aucune étape « pour information ».
* On corrige, ou on accepte **par écrit et pour une durée limitée** : jamais en désactivant le contrôle.
* Ce qui est testé est ce qui est déployé : la même image, désignée par son **digest**.
* Le pipeline détient les clés de la production : compte limité à **un** Deployment, jeton court, runner isolé.

La chaîne ne voit que ce qui passe **par elle** : ni un `kubectl` lancé à la main (Atelier 08), ni un conteneur attaqué (Atelier 12), ni une image qui vieillit (Atelier 14).

---

## Critères de Validation (Checklist)

- [ ] Le runner `lab` est **ONLINE** et tourne sous `bbrunner`.
- [ ] Le pipeline **#1** (`dev`) est rouge aux steps 3 et 4 ; le **#2** est vert.
- [ ] `.trivyignore` contient deux exceptions commentées et datées.
- [ ] Un push direct sur `main` est refusé.
- [ ] Le step 6 a attendu un clic, et `campus-backend` utilise une image `127.0.0.1:5000/campus/backend@sha256:…`.
- [ ] **Livrable :** `~/livrables/CHAINE-CONTROLE.md` n'a plus de `???`, et la grille est notée sur 14.

---

## Nettoyage

**Résumé :** dans Bitbucket, vous supprimez le runner et la clé SSH. Le dépôt peut rester : il est privé et sans secret.

**Navigateur (Bitbucket)**

1. **Repository settings** → **Runners** → menu du runner `lab` → **Delete**.
2. **Personal Bitbucket settings** → **SSH keys** → supprimez la clé `lab-formation`.

**Résumé :** vous arrêtez le runner, puis vous supprimez le compte du pipeline et l'utilisateur `bbrunner`.

**Terminal `lab`**

```bash
# Arrête le runner (ferme la session tmux)
tmux kill-session -t runner

# Supprime le compte du pipeline : son jeton devient aussitôt invalide
kubectl delete -f ~/formation/ateliers/13-Chaine-Controle-Bitbucket-Pipelines/manifests/rbac-bitbucket-deployer.yaml

# Arrête les programmes encore lancés par bbrunner
sudo pkill -u bbrunner

# Supprime l'utilisateur bbrunner, son dossier et son kubeconfig
sudo userdel -r bbrunner
```

**Résumé :** vous remettez le Campus de départ, puis vous supprimez le registre local, la clé SSH et le dossier de l'atelier.

**Terminal `lab`**

```bash
# Revient au Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Supprime le registre local, puis ses données
docker rm -f campus-registry
docker volume rm campus-registry-data

# Supprime la clé SSH réservée à Bitbucket
rm -f ~/.ssh/bitbucket ~/.ssh/bitbucket.pub

# Supprime le dossier de l'atelier
rm -rf ~/atelier13
```

La déclaration `127.0.0.1:5000` dans `/etc/rancher/k3s/registries.yaml` peut rester : sans registre, elle est sans effet.

---

## Annexe : la même chaîne avec GitHub Actions

À lire **après** l'atelier : `starter/annexe-github-actions.yml` contient la chaîne traduite, avec un tableau de correspondance en tête. Les outils, les seuils et le compte Kubernetes ne changent pas : seul le vocabulaire change (`step` → `job`, ordre du fichier → `needs`, `trigger: manual` → *required reviewers*).
