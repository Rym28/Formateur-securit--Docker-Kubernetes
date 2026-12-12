# Atelier 12 : Définir une chaîne de contrôle de sécurité, de la build à la production (Bitbucket Pipelines)

### Objectifs Pédagogiques :
* **Installer** un runner Bitbucket auto-hébergé qui atteint k3s sans exposer l'API du cluster, et **mesurer** ses risques.
* **Écrire** un `bitbucket-pipelines.yml` dont chaque contrôle **bloque** : secrets, Dockerfiles, configurations, image.
* **Corriger** ce que la chaîne refuse, et encadrer ce qui reste par des exceptions justifiées et datées.
* **Livrer** en production par **digest**, après approbation humaine, avec un compte Kubernetes limité.
* **Formaliser** la chaîne dans un document, `CHAINE-CONTROLE.md`, réutilisable pour votre propre dépôt.

> Programme Dawan CYB102776-F : Module 4 « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · **Atelier fil rouge du module** · Objectifs 2 et 3 · Durée : 75 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **À créer avant l'atelier :** un compte **Bitbucket Cloud** gratuit (adresse e-mail validée) et un espace de travail (*workspace*). Une adresse personnelle convient ; n'utilisez pas le workspace de votre entreprise.
* **Atelier autonome :** l'étape 0 installe ce qui manque (gitleaks, Java, registre local) et redéploie le Campus de départ.
* **Livrables :** `bitbucket-pipelines.yml` dans votre dépôt, et `~/livrables/CHAINE-CONTROLE.md`.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **Terminal `lab`**, **Terminal `lab`, utilisateur `bbrunner`**, ou **Bitbucket** (navigateur).

</div>

---

## Contexte Métier

L'équipe de l'Université Horizon livre le Campus Summer Portal avec **Bitbucket Pipelines**. Son pipeline actuel tient en trois lignes : construire, pousser, déployer. Tout ce qui est poussé part en production, y compris un mot de passe oublié ou une bibliothèque vulnérable. Les attaquants l'ont compris : avec l'aide de l'IA, ils fouillent les dépôts à la recherche de secrets et visent les pipelines, qui détiennent les clés de la production.

Vous avez déjà manipulé les contrôles un par un. Il reste à les **enchaîner**, pour que personne ne puisse les oublier.

```text
   dev ──push──►  ┌─ 1. secrets (gitleaks) ─────────┐
                  ├─ 2. Dockerfiles (hadolint) ─────┤   un seul échec : tout s'arrête
   main ─merge─►  ├─ 3. configurations (trivy) ─────┤
                  └─ 4. image : build, scan, SBOM ──┘
                                  │  main seulement
                                  ▼
                  5. publier ──► registre 127.0.0.1:5000 ──► 6. déployer en production
                                 (digest sha256:…)           (clic humain, compte limité)
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* **C'est vous qui écrivez** le pipeline (exercice 2), les corrections (exercice 3) et le livrable (exercice 5). L'installation, elle, est donnée.
* Les encadrés **« Indice »** (repliés) donnent une piste, jamais la réponse. Ouvrez **« Résultat attendu »** après avoir agi.
* Les encadrés **« À vous de répondre »** contiennent les questions : notez vos réponses.
* Remplacez `<espace>` par l'identifiant de votre workspace Bitbucket (visible dans l'adresse : `bitbucket.org/<espace>/…`).
* Un pipeline dure quelques minutes. **Ne regardez pas défiler le journal** : les encadrés « Pendant que ça tourne » vous font avancer le livrable.
* Les parties **« Pour aller plus loin (facultatif) »** ne comptent pas dans les 75 minutes.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Préparer la machine `lab` (5 min)

**À faire :** lancez le script de préparation. Il dure environ cinq minutes : lisez l'encadré « Comprendre » de l'exercice 1 pendant ce temps.

**Terminal `lab`**

```bash
# Retire le registre de l'atelier 05 (même port) et l'ancien namespace campus ; sans effet si vous n'avez pas fait l'atelier 05
bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh
# Installe gitleaks et Java, démarre le registre local, déploie le Campus, crée le compte limité du pipeline
bash ~/formation/ateliers/12-Chaine-Controle-Bitbucket-Pipelines/scripts/preparer-atelier.sh
```

| Ce que le script met en place | Pourquoi |
| :--- | :--- |
| utilisateur `bbrunner` | le runner ne tourne pas sous votre compte : il ne voit pas votre kubeconfig d'administrateur |
| registre `registry:2.8.3` sur `127.0.0.1:5000` | joignable depuis `lab` seulement ; déclaré en HTTP dans `/etc/rancher/k3s/registries.yaml` |
| ServiceAccount `bitbucket-deployer` et son Role | l'identité du pipeline dans le cluster (`manifests/rbac-bitbucket-deployer.yaml`) |
| `/home/bbrunner/.kube/campus-deployer.yaml` | le kubeconfig de ce compte, valable **8 heures**, hors du dépôt |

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

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro, ou le script s'arrête sur Gatekeeper</strong></summary>

Gatekeeper (atelier 08) refuserait l'image du registre local. Désinstallez-le, puis relancez le script ; il est réexécutable sans risque.

**Terminal `lab`**

```bash
# Désinstalle Gatekeeper : règles, release Helm, CRD, namespace
kubectl delete constrainttemplates --all
helm uninstall gatekeeper -n gatekeeper-system
kubectl delete crd -l gatekeeper.sh/system=yes
kubectl delete namespace gatekeeper-system --ignore-not-found
# Supprime le namespace campus, avec ses labels et ses NetworkPolicies
kubectl delete namespace campus --ignore-not-found
# Relance la préparation
bash ~/formation/ateliers/12-Chaine-Controle-Bitbucket-Pipelines/scripts/preparer-atelier.sh
```

Le jeton du déployeur a expiré (après une nuit, par exemple) ? Relancer le script en crée un nouveau.

</details>

---

## Exercice 1 : Relier Bitbucket à `lab` (17 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un runner auto-hébergé appelle Bitbucket : **aucun port** n'est ouvert vers votre cluster.
* Ce runner exécute le code de toute branche poussée : c'est une machine sensible.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : pourquoi un runner auto-hébergé ?</strong></p>

```text
 Runner Atlassian (cloud)                     Runner auto-hébergé (lab)
 ────────────────────────                     ─────────────────────────
 Bitbucket ──► VM Atlassian                   Bitbucket ◄── HTTPS sortant ── runner (lab)
                  │ doit joindre l'API                                          │
                  ▼                                                             ▼
        API k3s:6443 ouverte sur Internet ✗                    API k3s sur 127.0.0.1:6443 ✓
```

| | Runner Atlassian | Runner auto-hébergé « Linux Shell » |
| :--- | :--- | :--- |
| **Accès à k3s et au registre** | il faut les exposer | direct, en local |
| **Minutes de build** du plan gratuit (50 par mois) | consommées | non consommées |
| **Isolation** | conteneur neuf à chaque step | les commandes s'exécutent **sur l'hôte**, sous le compte du runner |
| **Entretien** | Atlassian | vous : mises à jour, nettoyage, surveillance |

« Linux Shell » veut dire : pas d'`image:`, pas de `services: docker`, pas de *pipes*. Le step utilise les outils et le Docker **déjà installés** sur la machine.

</div>

### Étape 1 : Créer le dépôt et y pousser le Campus

**À faire :** dans **Bitbucket**, créez le dépôt.

1. **Create** → **Repository**. Workspace : le vôtre ; Project : créez `campus` si on vous en demande un.
2. Repository name : `campus-portal`. Laissez **Private repository** coché.
3. Include a README : **No** ; Include .gitignore : **No** ; Default branch name : `main`. Validez.

**À faire :** créez une clé SSH sur `lab`, puis affichez sa partie **publique**.

**Terminal `lab`**

```bash
# Crée une paire de clés réservée à Bitbucket (sans phrase secrète : machine de lab, détruite après la formation)
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket
# Indique à SSH d'utiliser cette clé pour bitbucket.org
printf 'Host bitbucket.org\n  IdentityFile ~/.ssh/bitbucket\n  IdentitiesOnly yes\n' >> ~/.ssh/config && chmod 600 ~/.ssh/config
# Affiche la clé publique, à copier
cat ~/.ssh/bitbucket.pub
```

**À faire :** dans **Bitbucket**, roue dentée → **Personal Bitbucket settings** → **SSH keys** → **Add key** : collez la clé.

**À faire :** préparez le dépôt local et poussez l'application sur `main`.

**Terminal `lab`**

```bash
# Copie les trois parties utiles du Campus dans un nouveau dossier
mkdir -p ~/campus-portal && cd ~/campus-portal
cp -r ~/formation/campus-app/backend ~/formation/campus-app/frontend ~/formation/campus-app/campus-chart .
# Ce qui ne doit jamais entrer dans le dépôt
printf 'target/\n.env\n*.pem\n*.key\n*kubeconfig*\n' > .gitignore
# Crée le dépôt et son premier commit (adaptez le nom et l'adresse)
git init -b main
git config user.name "<prenom>" && git config user.email "<prenom>@example.com"
git add . && git commit -qm "Campus Summer Portal : version de départ"
# Relie le dépôt à Bitbucket et pousse (répondez yes à la première connexion)
git remote add origin git@bitbucket.org:<espace>/campus-portal.git
git push -u origin main
```

Dans **Bitbucket**, l'onglet **Source** montre les dossiers `backend`, `frontend` et `campus-chart`.

### Étape 2 : Démarrer le runner

**À faire :** dans **Bitbucket**, depuis le dépôt `campus-portal` :

1. **Repository settings** → **Pipelines** → **Settings** : activez **Enable Pipelines**.
2. **Repository settings** → **Pipelines** → **Runners** → **Add runner**. Choisissez un runner **du dépôt** (*repository runner*), pas du workspace : il n'exécutera que ce dépôt.
3. System and architecture : **Linux Shell (x86_64)** ; Runner name : `lab`. Cliquez sur **Next** : Bitbucket affiche les commandes à lancer. **Gardez cette fenêtre ouverte** : le secret OAuth n'est montré qu'une fois.

**À faire :** ouvrez un terminal persistant (il survit à la fermeture de SSH), puis devenez `bbrunner`.

**Terminal `lab`**

```bash
# Ouvre une session tmux nommée « runner »
tmux new -s runner
```

```bash
# Dans tmux : prend l'identité de l'utilisateur dédié
sudo -iu bbrunner
```

**À faire :** collez les commandes affichées par Bitbucket, **une par une** : téléchargement, extraction, puis démarrage. La dernière ressemble à celle-ci ; mettez une **espace devant**, pour que le secret n'entre pas dans l'historique du shell.

**Terminal `lab`, utilisateur `bbrunner`** (exemple, ne pas copier)

```text
 ./start.sh --accountUuid {…} --repositoryUuid {…} --runnerUuid {…}
            --OAuthClientId … --OAuthClientSecret … --runtime linux-shell --workingDirectory ../temp
```

Quand le journal annonce l'état `ONLINE`, détachez la session : `Ctrl+B`, puis `D`. Le runner continue de tourner ; `tmux attach -t runner` y revient.

Résultat attendu : dans **Bitbucket**, page **Runners**, le runner `lab` est **ONLINE**. Notez ses **deux étiquettes** : elles vont dans votre pipeline.

<details class="tip" markdown>
<summary><strong>Indice : le runner reste OFFLINE ou s'arrête</strong></summary>

* `UnsupportedClassVersionError` : la version de Java est trop ancienne pour ce runner. `java -version` doit afficher 25.
* `Permission denied` : vérifiez que vous êtes bien `bbrunner` (`whoami`) et que l'archive a été extraite dans `/home/bbrunner`.
* Fenêtre Bitbucket fermée trop tôt : supprimez ce runner dans la page **Runners** et recommencez l'ajout.

</details>

### Étape 3 : Vérifier les droits du pipeline

**À faire :** interrogez l'API avec l'identité du déployeur, avant de lui confier la production.

**Terminal `lab`**

```bash
# Raccourci : kubectl exécuté par bbrunner, avec le kubeconfig limité
kdep() { sudo -iu bbrunner kubectl --kubeconfig /home/bbrunner/.kube/campus-deployer.yaml "$@"; }
# Modifier campus-backend ?
kdep auth can-i patch deployment/campus-backend -n campus
# Modifier campus-postgres ? lire les Secrets ? ouvrir un shell dans un pod ? agir dans kube-system ?
kdep auth can-i patch deployment/campus-postgres -n campus
kdep auth can-i get secrets -n campus
kdep auth can-i create pods/exec -n campus
kdep auth can-i list pods -n kube-system
```

Résultat attendu : `yes`, puis quatre fois `no`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un collègue pousse sur une branche `test` un `bitbucket-pipelines.yml` contenant `- cat ~/.kube/campus-deployer.yaml`. Que se passe-t-il ? Qui doit donc avoir le droit d'écrire dans ce dépôt ?
2. `bbrunner` est dans le groupe `docker`. Par quelle commande, vue aux ateliers 01 et 03, pourrait-il devenir root sur `lab` ? Que vaut alors la séparation des utilisateurs ?
3. Le jeton du déployeur est volé. Que peut faire l'attaquant avec ce **seul** jeton, et pendant combien de temps ?

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* Installez le runner sur une **VM dédiée**, dans le réseau privé, **pas sur un nœud k3s** : qui contrôle le runner est root sur sa machine. L'API (6443) n'accepte que cette VM et vos postes d'administration.
* Un runner **par niveau de confiance** : un pour les branches de travail (sans kubeconfig), un pour `main`, avec une étiquette à vous (`production`). Dans le lab, un seul runner fait tout.
* Lancez-le en service `systemd` (Atlassian documente l'unité), tenez-le à jour, et videz régulièrement les images et caches Docker.
* Où est aujourd'hui votre kubeconfig de déploiement ? S'il s'agit d'une copie de `k3s.yaml` rangée dans une variable Bitbucket, votre pipeline est **administrateur du cluster**.

</div>

---

## Exercice 2 : Écrire la chaîne (15 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un contrôle ne bloque que s'il **renvoie un code d'erreur** : sinon, c'est un simple affichage.
* Toutes les branches sont contrôlées ; seule `main` publie et déploie.

</div>

**À faire :** créez la branche `dev` et copiez-y le squelette.

**Terminal `lab`**

```bash
cd ~/campus-portal
# Toutes les modifications passent par dev ; main ne recevra que du code contrôlé
git switch -c dev
# Copie le squelette du pipeline à la racine du dépôt (nom imposé par Bitbucket)
cp ~/formation/ateliers/12-Chaine-Controle-Bitbucket-Pipelines/starter/bitbucket-pipelines.yml .
# Liste ce qu'il reste à compléter
grep -n '???' bitbucket-pipelines.yml
```

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : lire un bitbucket-pipelines.yml</strong></p>

| Mot clé | Ce qu'il fait |
| :--- | :--- |
| `definitions: steps:` avec `&image` | décrit un step **une fois** et lui donne un nom (ancre YAML) |
| `step: *image` | réutilise ce step : `main` et les autres branches subissent **exactement** les mêmes contrôles |
| `pipelines: branches: main:` | ce qui s'exécute pour `main` |
| `pipelines: default:` | ce qui s'exécute pour toutes les autres branches |
| `parallel:` | des steps indépendants ; avec un seul runner, ils passent l'un après l'autre, mais **tous** rendent leur verdict |
| `artifacts:` | fichiers transmis aux steps suivants et téléchargeables ; chaque step repart d'un clone neuf |
| `deployment:` | relie le step à un environnement Bitbucket (historique, variables propres) |

</div>

**À faire :** complétez le fichier (`micro bitbucket-pipelines.yml`) en respectant ces spécifications.

| Step | Ce qu'il faut obtenir |
| :--- | :--- |
| `clone` | **tout** l'historique Git est récupéré (par défaut, Bitbucket n'en prend que 50 commits) |
| `runs-on` | les deux étiquettes de votre runner, une par ligne |
| 1. Secrets | gitleaks renvoie le code `1` dès qu'il trouve un secret |
| 3. Configurations | seules les sévérités HIGH et CRITICAL comptent, et elles font échouer le step |
| 4. Image | même seuil, en ignorant les failles **sans correctif** ; puis un SBOM au format CycloneDX, conservé en artifact |
| 5. Publier | le fichier qui contient le digest est transmis au step 6 |
| 6. Déployer | environnement Bitbucket `production`, déclenché **à la main** ; change l'image du conteneur `backend` du Deployment `campus-backend` pour `$REF`, puis attend la fin du déploiement, 180 secondes au plus |
| `main` | les quatre contrôles (comme dans `default`), puis la publication, puis le déploiement |

<details class="tip" markdown>
<summary><strong>Indice : cloner tout l'historique</strong></summary>

`depth` accepte un nombre de commits, ou un mot anglais qui veut dire « complet ».

</details>

<details class="tip" markdown>
<summary><strong>Indice : faire échouer un scan</strong></summary>

gitleaks et Trivy ont une option de **même nom** pour choisir le code de retour : `trivy image --help | grep exit`. Pour le filtre sur les failles sans correctif : `trivy image --help | grep unfixed`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : changer une image, suivre un déploiement</strong></summary>

`kubectl set image --help` donne la forme `deployment/<nom> <conteneur>=<image>`. La seconde commande est de la famille `kubectl rollout` ; l'option de durée s'appelle `--timeout`. Laissez tel quel ce qui suit `||` : c'est le retour arrière.

</details>

<details class="tip" markdown>
<summary><strong>Indice : la partie main</strong></summary>

Recopiez le bloc de `default`, décalé de deux espaces, puis ajoutez deux lignes `- step: *…` **au même niveau** que `- parallel:`. Les noms à utiliser sont ceux qui suivent `&` dans `definitions`.

</details>

**À faire :** vérifiez votre fichier **avant** de le pousser.

**Terminal `lab`**

```bash
# Plus aucun trou ? (n'affiche rien si tout est complété)
grep -n '???' bitbucket-pipelines.yml
# Le YAML est-il lisible, et main contient-elle bien trois blocs ? (parallel, step, step)
yq '.pipelines.branches.main | length' bitbucket-pipelines.yml
# Le step de déploiement est-il manuel, et relié à la production ?
yq '.definitions.steps[5].step | {"deployment": .deployment, "trigger": .trigger}' bitbucket-pipelines.yml
```

Résultat attendu : rien, puis `3`, puis `deployment: production` et `trigger: manual`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi scanner l'image **avant** `docker push`, et non après ?
2. Le step 6 déploie `…@sha256:…` et non `…:a1b2c3d`. Quelle attaque ce choix empêche-t-il ?
3. Que se passerait-il si vous retiriez l'option de code de retour du step 4 ?

</div>

---

## Exercice 3 : Faille, détection, remédiation, vérification (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le premier passage d'une chaîne sur un dépôt existant est presque toujours **rouge** : c'est sa valeur.
* On **corrige** ce qui peut l'être, on **date** ce qui ne peut pas l'être aujourd'hui, on ne **désactive** jamais le contrôle.

</div>

### Étape 1 : Pousser, et laisser la chaîne parler

**À faire :** poussez votre pipeline sur `dev`, **sans rien corriger** du Campus.

**Terminal `lab`**

```bash
# Enregistre le pipeline et le publie sur dev : Bitbucket lance la chaîne
git add bitbucket-pipelines.yml && git commit -m "ci: chaine de controle"
git push -u origin dev
```

**À faire :** ouvrez **Pipelines** dans **Bitbucket**, puis le pipeline **#1** (3 à 6 minutes).

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Pendant que ça tourne : commencez le livrable</strong></p>

**Terminal `lab`**

```bash
# Copie le modèle dans votre dossier de livrables (sans écraser une version existante)
mkdir -p ~/livrables
cp -n ~/formation/ateliers/12-Chaine-Controle-Bitbucket-Pipelines/starter/CHAINE-CONTROLE.md ~/livrables/
# Remplissez dès maintenant les parties 1 (schéma) et 2 (contrôles)
micro ~/livrables/CHAINE-CONTROLE.md
```

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu : le pipeline #1 échoue, à deux endroits</strong></summary>

| Step | Verdict | Ce que dit le journal |
| :--- | :---: | :--- |
| 1. Secrets | vert | `no leaks found` |
| 2. Dockerfiles | vert | rien |
| 3. Configurations | **rouge** | `AVD-DS-0002 (HIGH)` sur les deux Dockerfiles ; `AVD-KSV-0014` et `AVD-KSV-0118 (HIGH)` sur le chart |
| 4. Image | **rouge** | une cinquantaine de failles, presque toutes dans les bibliothèques Java |

```text
AVD-DS-0002 (HIGH): Specify at least 1 USER command in Dockerfile with non-root user as argument
AVD-KSV-0014 (HIGH): Container 'backend' of Deployment 'campus-backend' should set 'securityContext.readOnlyRootFilesystem' to true
AVD-KSV-0118 (HIGH): container campus-backend in default namespace is using the default security context
…
org.postgresql:postgresql (app.jar)                │ CVE-2024-1597  │ CRITICAL │ 42.6.0  │ 42.7.2, …
org.apache.tomcat.embed:tomcat-embed-core (app.jar)│ CVE-2025-24813 │ CRITICAL │ 10.1.19 │ 10.1.35, …
```

Les numéros et le total changent avec la base de Trivy. Aucun step 5 ni 6 : `dev` ne publie pas.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le pipeline échoue pour une autre raison</strong></summary>

* **Aucun runner** : `tmux attach -t runner` ; les étiquettes de `runs-on` sont-elles celles de la page **Runners** ?
* **Erreur de configuration** avant tout step : Bitbucket indique la ligne. Le plus souvent, c'est l'indentation.
* **`permission denied` sur le socket Docker** : le runner a été démarré avant l'ajout au groupe `docker`. Arrêtez-le (`Ctrl+C` dans tmux), quittez `bbrunner` (`exit`), revenez-y et relancez.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. hadolint (step 2) est vert, alors que le Dockerfile du backend tourne en root. Qui l'a vu ? Qu'en déduisez-vous sur le choix des outils ?
2. Les quatre steps ont rendu leur verdict malgré l'échec du troisième. Quel est l'intérêt pour le développeur ?
3. D'où viennent la plupart des failles de l'image : du système, ou de l'application ?

</div>

### Étape 2 : Corriger les Dockerfiles

**À faire :** modifiez les deux fichiers.

| Fichier | À obtenir |
| :--- | :--- |
| `backend/Dockerfile` | dans l'étape d'**exécution** (après le second `FROM`) : une instruction qui applique les correctifs de sécurité Ubuntu (index des paquets, mise à jour, puis suppression de `/var/lib/apt/lists/*`, en **un seul** `RUN`) ; puis, juste avant `EXPOSE`, l'exécution sous l'UID et le GID `10001` |
| `frontend/Dockerfile` | dernière ligne : l'UID `101`, celui de l'image `nginx-unprivileged` |

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

L'utilisateur se change avec une seule instruction, `USER`, suivie de nombres (`UID` ou `UID:GID`) : Java accepte un UID qui n'existe pas dans `/etc/passwd`. Pour la mise à jour : `apt-get update`, `apt-get upgrade -y` et `rm -rf`, reliés par `&&`. Cette ligne doit s'exécuter en root, donc **avant** `USER`.

</details>

### Étape 3 : Corriger les bibliothèques

Le Campus utilise Spring Boot `3.2.4`, une version qui n'est plus corrigée. Monter chaque bibliothèque à la main ne suffit pas : certaines failles de Spring MVC n'ont de correctif que dans la génération suivante. L'équipe de développement a donc préparé et testé le passage à Spring Boot `4.2.0`, sous forme de correctif Git.

**À faire :** lisez le correctif, puis appliquez-le.

**Terminal `lab`**

```bash
# Montre les fichiers touchés, puis applique le correctif
PATCH=~/formation/ateliers/12-Chaine-Controle-Bitbucket-Pipelines/starter/spring-boot-4.2.patch
git apply --stat "$PATCH"
git apply "$PATCH"
# Montre ce qui a changé dans les dépendances
git --no-pager diff backend/pom.xml
```

| Changement | Pourquoi |
| :--- | :--- |
| Spring Boot `3.2.4` → `4.2.0` | une version encore maintenue, qui embarque Tomcat, Spring et Jackson corrigés |
| les `<version>` de PostgreSQL, Micrometer et H2 **supprimées** | Spring Boot choisit des versions compatibles : des versions écrites en dur vieillissent sans que personne ne le voie |
| un réglage et un test adaptés | le prix d'un changement de génération : d'où l'intérêt de mises à jour **régulières** et petites |

### Étape 4 : Encadrer ce qui reste

Le chart Helm n'a pas de `securityContext`. Votre pipeline ne le déploie pas encore (il met à jour l'image d'un Deployment existant), et son durcissement est un chantier à part (ateliers 07 et 10). Vous l'inscrivez donc comme **exception**, au lieu de baisser le seuil.

**À faire :** créez `.trivyignore` à la racine du dépôt. Pour **chacun** des deux identifiants `AVD-KSV-…` signalés :

* en commentaire (`#`) : ce qui est accepté, pourquoi, et qui en est responsable ;
* sur la ligne suivante : l'identifiant, suivi d'une date d'expiration dans **30 jours**.

N'y mettez **ni** `AVD-DS-0002` (vous venez de le corriger), **ni** aucune CVE.

<details class="tip" markdown>
<summary><strong>Indice : la forme d'une exception</strong></summary>

`IDENTIFIANT exp:AAAA-MM-JJ`. La date dans 30 jours : `date -d '+30 days' +%F`. Une fois la date passée, Trivy signale de nouveau le problème et la chaîne redevient rouge.

</details>

### Étape 5 : Vérifier ici, puis là-bas

**À faire :** rejouez les contrôles rapides sur `lab` (les **mêmes** commandes que le pipeline), puis poussez.

**Terminal `lab`**

```bash
# Contrôle 2 : les Dockerfiles
hadolint --failure-threshold warning backend/Dockerfile frontend/Dockerfile; echo "hadolint : $?"
# Contrôle 3 : les configurations, avec vos exceptions
trivy config -q --severity HIGH,CRITICAL --exit-code 1 . ; echo "trivy config : $?"
```

Résultat attendu : deux fois `0`. Alors seulement :

```bash
# Enregistre les corrections et relance la chaîne
git add -A && git commit -m "fix: conteneurs non root, Spring Boot 4.2.0, exceptions datees du chart"
git push
```

**À faire :** suivez le pipeline **#2**. Pendant ce temps, complétez les parties 3 (exceptions) et 4 (secrets) du livrable.

<details class="example" markdown>
<summary><strong>Résultat attendu : le pipeline #2 est vert</strong></summary>

Les quatre steps sont verts. Le scan du step 4 affiche `Total: 0 (HIGH: 0, CRITICAL: 0)`, et l'onglet **Artifacts** propose `sbom-backend.cdx.json`.

</details>

<details class="warning" markdown>
<summary><strong>Le step 4 reste rouge : une faille est parue depuis la préparation de l'atelier</strong></summary>

C'est la vie normale d'une chaîne de contrôle. Cet énoncé a été vérifié le 11 décembre 2026 ; des failles publiées depuis peuvent apparaître. Prévenez le formateur, puis procédez dans cet ordre :

1. **Corriger** : une version corrigée existe-t-elle (colonne `Fixed Version`) ? Montez la version dans `pom.xml`. Pour un paquet Ubuntu, la mise en cache de Docker a peut-être gardé d'anciens paquets : lancez une fois `docker build --no-cache backend/`, puis **Rerun** dans Bitbucket.
2. **Sinon, exception** : ajoutez la CVE à `.trivyignore`, avec sa justification et une échéance de **7 jours** pour une CRITICAL. Elle apparaîtra aussi dans la partie 3 de votre livrable.

Ne baissez pas le seuil et ne retirez pas `--exit-code`.

</details>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin (facultatif) : un secret dans l'historique</strong></summary>

Voyez pourquoi supprimer un secret ne suffit pas. Tout se passe sur `lab` : **ne poussez pas** cette branche.

**Terminal `lab`**

```bash
# Une branche jetable, avec une fausse clé AWS
git switch -c essai-secret
echo 'aws_access_key_id = AKIAZ3MDEMOFAKEKEY7Q' > config-aws.txt
git add config-aws.txt && git commit -qm "config"
# Le secret est « retiré » par un second commit
git rm -q config-aws.txt && git commit -qm "retire la cle"
# gitleaks lit l'historique : le secret y est toujours
gitleaks git --no-banner --redact --verbose --exit-code 1 . ; echo "code : $?"
# Retour sur dev, la branche d'essai disparaît
git switch dev && git branch -D essai-secret
```

Un secret poussé est un secret **perdu** : on le **révoque** d'abord, on nettoie ensuite.

</details>

---

## Exercice 4 : Protéger `main`, puis livrer en production (12 min)

### Étape 1 : Interdire le push direct sur `main`

**À faire :** dans **Bitbucket**, **Repository settings** → **Branch restrictions** → **Add a branch restriction**, pour la branche `main` :

1. **Write access** : personne. **Merge via pull request** : vous.
2. Décochez **Allow rewriting branch history** et **Allow deleting this branch**.
3. Onglet **Merge settings** (ou *Merge checks*) : au moins **1 successful build**.

**À faire :** vérifiez que la protection tient.

**Terminal `lab`**

```bash
# Tente un push direct sur main, avec un commit vide
git switch main && git commit --allow-empty -m "push direct" && git push origin main
# Annule ce commit local et revient sur dev
git reset --hard origin/main && git switch dev
```

Résultat attendu : `! [remote rejected] main -> main`. Si le push passe, la règle n'est pas enregistrée.

| Protection | Plan gratuit | Plan Premium |
| :--- | :---: | :---: |
| Interdire le push direct, la réécriture et la suppression de `main` | oui | oui |
| *Merge checks* (pipeline vert, approbations) | **avertissement seulement** : la fusion reste possible | fusion bloquée |
| Choisir qui peut déployer en production | non : toute personne ayant le droit d'écriture | oui |

Les offres d'Atlassian changent : vérifiez la ligne qui vous concerne avant de compter dessus. En plan gratuit, la barrière réelle est **la chaîne elle-même** : `main` rejoue tous les contrôles avant de publier.

### Étape 2 : Fusionner et déployer

**À faire :** dans **Bitbucket** :

1. **Pull requests** → **Create** : de `dev` vers `main`. Relisez l'onglet des différences, puis **Merge**.
2. Le pipeline **#3** démarre sur `main` : quatre contrôles, puis **5. Publier**. Il s'arrête alors et attend.
3. Avant de cliquer, demandez-vous : qu'est-ce que je vérifie pour approuver ? Puis lancez le step 6 avec **Deploy**.

**À faire :** une fois le step 6 vert, contrôlez ce qui tourne vraiment.

**Terminal `lab`**

```bash
# L'image demandée par le Deployment : une empreinte, pas un tag
kubectl -n campus get deployment campus-backend -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
# De l'empreinte au commit : le tag du registre local porte les 7 premiers caractères du commit
docker images --digests 127.0.0.1:5000/campus/backend
# L'utilisateur du conteneur : ce n'est plus root
kubectl -n campus exec deploy/campus-backend -- id -u
# Le Campus répond, à travers le frontend
curl -s http://127.0.0.1:30080/api/dashboard; echo
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
127.0.0.1:5000/campus/backend@sha256:075069f5…
REPOSITORY                      TAG       DIGEST               …
127.0.0.1:5000/campus/backend   3f9c1ab   sha256:075069f5…     …
10001
{"departments":3,"publishedOffers":3,"applications":2,"pendingApplications":1,"acceptedApplications":1}
```

</details>

<details class="tip" markdown>
<summary><strong>Indice : le step 6 échoue</strong></summary>

* `Unauthorized` : le jeton a expiré (8 heures). Relancez le script de l'étape 0, puis le step.
* `forbidden` : lisez la ressource refusée ; votre commande touche autre chose que `campus-backend`.
* `exceeded its progress deadline` ou délai dépassé : `kubectl -n campus get events --sort-by=.lastTimestamp | tail`. Le retour arrière a déjà remis l'ancienne version.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vous lancez `kubectl edit` avec votre kubeconfig d'administrateur et remettez `regaieg/campus:backend-1.0.0`. Lequel des contrôles de la chaîne vous arrête ? Qu'est-ce qui pourrait le faire ?
2. Une faille critique paraît demain dans Tomcat. Personne ne pousse de code : qui prévient l'équipe ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin (facultatif)</strong></summary>

* **Scan quotidien** : **Pipelines** → **Schedules** relance la chaîne chaque nuit, même sans commit. C'est la réponse à la question 2.
* **Alerte en cas d'échec** : un bloc `after-script` peut tester `$BITBUCKET_EXIT_CODE` et appeler le webhook de votre messagerie, rangé dans une variable de dépôt **Secured**.
* **Jeton mieux rangé** : placez-le dans une variable **Secured** de l'environnement `Production` (**Repository settings** → **Deployments**), au lieu d'un fichier sur le runner : seul un step `deployment: production` la reçoit.

</details>

---

## Exercice 5 : Terminer le livrable (6 min)

**À faire :** terminez `~/livrables/CHAINE-CONTROLE.md` : parties **5** (runner) et **6** (ce qui manque), puis la **grille de 14 critères** en partie 7. Comptez un point seulement si vous pouvez montrer la preuve.

Ajoutez votre pipeline à côté du document : il vous resservira à l'atelier 14.

**Terminal `lab`**

```bash
# Conserve le pipeline et les exceptions avec le livrable
cp ~/campus-portal/bitbucket-pipelines.yml ~/livrables/
cp ~/campus-portal/.trivyignore ~/livrables/trivyignore.txt
# Reste-t-il des ??? à compléter ?
grep -c '???' ~/livrables/CHAINE-CONTROLE.md
```

---

## À retenir

* Une chaîne de contrôle **bloque** : code de retour, seuil écrit, aucune étape « pour information ».
* On corrige, ou on accepte **par écrit et pour une durée limitée** : jamais en désactivant le contrôle.
* Ce qui est testé est ce qui est déployé : même image, désignée par son **digest**.
* Le pipeline détient les clés de la production : compte limité à **un** Deployment, jeton court, runner isolé.
* Le runner auto-hébergé évite d'exposer k3s, mais devient lui-même une machine à protéger.

La chaîne contrôle ce qui passe **par elle**. Elle ne voit ni un `kubectl` lancé à la main, ni une faille publiée après le déploiement, ni un conteneur attaqué. L'admission (ateliers 07 et 08) et la détection (atelier 11) couvrent une partie de ces angles morts ; l'[Atelier 13](../13-Audits-Vulnerabilites-Mises-A-Jour/README.md) s'occupe de l'image propre qui vieillit.

---

## Critères de Validation (Checklist)

- [ ] Le runner `lab` est **ONLINE** et tourne sous `bbrunner`.
- [ ] Le pipeline **#1** (`dev`) est rouge aux steps 3 et 4 ; le **#2** est vert.
- [ ] `.trivyignore` contient deux exceptions commentées et datées, sans `AVD-DS-0002`.
- [ ] Un push direct sur `main` est refusé.
- [ ] Le step 6 a attendu un clic, et `campus-backend` utilise une image `127.0.0.1:5000/campus/backend@sha256:…`.
- [ ] `kubectl -n campus exec deploy/campus-backend -- id -u` affiche `10001`.
- [ ] **Livrable :** `~/livrables/CHAINE-CONTROLE.md` n'a plus de `???`, et la grille est notée sur 14.

---

## Nettoyage

**À faire :** dans **Bitbucket**, supprimez le runner (**Runners** → menu du runner → **Delete**). Le dépôt peut rester : il est privé et sans secret. Puis :

**Terminal `lab`**

```bash
# Arrête le runner
tmux kill-session -t runner
# Supprime le compte du pipeline : son jeton est aussitôt invalide
kubectl delete -f ~/formation/ateliers/12-Chaine-Controle-Bitbucket-Pipelines/manifests/rbac-bitbucket-deployer.yaml
# Supprime l'utilisateur du runner, son dossier et son kubeconfig
sudo pkill -u bbrunner; sleep 2; sudo userdel -r bbrunner
# Revient au Campus de départ, puis supprime le registre local et ses données
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
docker rm -f campus-registry && docker volume rm campus-registry-data
# Retire la clé SSH de lab (supprimez aussi la clé publique dans Bitbucket)
rm -f ~/.ssh/bitbucket ~/.ssh/bitbucket.pub
```

La déclaration `127.0.0.1:5000` dans `/etc/rancher/k3s/registries.yaml` peut rester : sans registre, elle est sans effet.

---

## Annexe : la même chaîne avec GitHub Actions

À lire **après** l'atelier : `starter/annexe-github-actions.yml` contient la chaîne traduite, avec un tableau de correspondance en tête. Les outils, les seuils et le compte Kubernetes ne changent pas : seul le vocabulaire change (`step` → `job`, ordre du fichier → `needs`, `trigger: manual` → *required reviewers*).
