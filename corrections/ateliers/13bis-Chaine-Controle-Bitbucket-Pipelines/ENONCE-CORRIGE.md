# Énoncé corrigé — Atelier 13bis : DevSecOps, une chaîne de contrôle de la build à la production (Bitbucket Pipelines) (version mission)

> **Confidentiel formateur** : énoncé du stagiaire avec chaque trou `___` et chaque `???` remplis. Ne jamais publier. Fichiers complets dans `solutions/`.

### Objectifs Pédagogiques :
* **Relier** Bitbucket à votre machine par un runner auto-hébergé, sans exposer l'API du cluster.
* **Lancer** une chaîne dont chaque contrôle bloque : secrets, Dockerfiles, configurations, image, et le code jugé par la **Quality Gate** de SonarQube.
* **Corriger** ce que la chaîne refuse, et **encadrer** ce qui reste par des exceptions datées.
* **Signer** l'image publiée avec **Cosign**, et **refuser** au déploiement toute image qui n'est pas signée par votre clé.
* **Livrer** en production par **digest**, après un clic humain, avec un compte Kubernetes limité.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Version « mission » de l'Atelier 13</strong></p>

Mêmes objectifs que l'Atelier 13, mais **vous trouvez vous-même** les commandes clés : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier. Faites **l'une ou l'autre** version, selon le choix du formateur.

</div>

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez un terminal sur votre machine : `ssh lab` (Atelier 00). Gardez aussi **Bitbucket** ouvert dans votre navigateur.
* **Prérequis :** un compte **Bitbucket Cloud** avec un espace de travail et la vérification en deux étapes. Vous partez d'un compte vide ? Suivez d'abord l'Atelier 05, exercice 3 a) (environ 10 minutes). La clé SSH `~/.ssh/bitbucket` de `lab` est recréée ici si elle manque (exercice 1). Vous connaissez déjà le principe : un push, un pipeline, rouge ou vert. Ici, il devient une chaîne complète, jusqu'à la production.
* **Pour l'exercice 2 :** votre identifiant et votre mot de passe SonarQube, remis par le formateur en message privé.
* Les commandes de préparation et de vérification sont données. Celles qui font le cœur du travail sont à **trouver** ou à **compléter** : enquêtes, missions validées par des tests, prédictions à écrire avant de vérifier.
* Dans le pipeline (YAML), remplacez chaque **`???`** : le tableau au-dessus du squelette dit ce qu'il faut écrire.
* Sous chaque bloc à compléter, un **Indice** replié vous met sur la piste. La réponse est dans le cours.
* Tapez les commandes **une par une**, dans l'ordre. Chaque bloc commence par son **Objectif** : lisez-le avant de taper. Remplacez aussi les valeurs entre `< >`.
* **Livrable :** `~/livrables/CHAINE-CONTROLE.md`.

</div>

<details class="tip" markdown>
<summary><strong>Repartir de zéro</strong></summary>

Vous êtes perdu, ou un fichier est trop abîmé ? Lancez les commandes de la section **Nettoyage** (en fin d'énoncé), puis reprenez à l'**Étape 0**. Les fichiers d'origine restent intacts dans `~/formation/ateliers/13bis-Chaine-Controle-Bitbucket-Pipelines/` : l'Étape 0 recrée votre copie de travail telle qu'au départ. Le dossier `~/livrables` n'est jamais supprimé.

</details>

---

## Contexte Métier

L'équipe de l'Université Horizon livre le Campus avec **Bitbucket Pipelines**. Son pipeline tient en trois lignes : construire, pousser, déployer. Tout part en production, y compris un mot de passe oublié ou une bibliothèque vulnérable. Vous allez le remplacer par une **chaîne de contrôle DevSecOps** : la sécurité n'est plus un audit en fin de projet, elle est **dans** le pipeline, à chaque push.

```text
   dev ──push──►  ┌─ 1. secrets (gitleaks) ─────────┐
                  ├─ 2. Dockerfiles (hadolint) ─────┤
   main ─merge─►  ├─ 3. configurations (trivy) ─────┤   un seul échec : rien n'est publié
                  ├─ 4. image : build, scan, SBOM ──┤
                  └─ 5. code (SonarQube) ───────────┘
                                  │  main seulement
                                  ▼
          6. publier et signer ──► registre 127.0.0.1:5000 ──► 7. vérifier la signature, déployer
             (cosign sign)          (digest sha256:…)             (clic humain, compte limité)
```

| Outil | Ce qu'il juge | La question à laquelle il répond |
| :--- | :--- | :--- |
| **SonarQube** | **notre code** | le code est-il assez sûr et propre pour partir ? |
| **Trivy** | **nos bibliothèques** et nos configurations | contient-on une faille connue ? |
| **SBOM** | **ce que contient** l'image | que faut-il vérifier si une faille paraît demain ? |
| **Cosign** | **l'origine** de l'image | cette image vient-elle bien de notre chaîne ? |

Le pipeline s'exécute sur **votre machine `lab`**, grâce à un **runner auto-hébergé** : c'est lui qui appelle Bitbucket, aucun port n'est ouvert vers votre cluster. En contrepartie, il exécute le code de toute branche poussée : c'est une machine sensible.

---

## Étape 0 : Préparer la machine `lab`

**a) Objectif :** préparer la machine (environ 5 minutes) : gitleaks, cosign et Java, un registre local, le Campus, et le compte limité du pipeline, `bitbucket-deployer`.

**Terminal `lab`**

```bash
# Retire le registre de l'atelier 05 (même port) ; sans effet si vous ne l'avez pas fait
bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh

# Prépare la machine pour cet atelier
bash ~/formation/ateliers/13bis-Chaine-Controle-Bitbucket-Pipelines/scripts/preparer-atelier.sh

# Copie les fichiers de l'atelier dans ~/atelier13
cp -r ~/formation/ateliers/13bis-Chaine-Controle-Bitbucket-Pipelines/starter ~/atelier13
```

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

Les lignes `[OK]` s'enchaînent de `1/9` à `9/9` (dont `cosign v2.4.1`), puis :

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

**Objectif :** retirer Gatekeeper, repartir d'un namespace `campus` neuf, puis relancer le script de préparation.

**Terminal `lab`**

```bash
# Supprime les règles de Gatekeeper (`--all` : tous les objets de ce type)
kubectl delete constrainttemplates --all

# Désinstalle Gatekeeper
helm uninstall gatekeeper -n gatekeeper-system

# Supprime ses types d'objets (CRD)
kubectl delete crd -l gatekeeper.sh/system=yes

# Supprime son namespace (`--ignore-not-found` : pas d'erreur s'il n'existe pas)
kubectl delete namespace gatekeeper-system --ignore-not-found

# Supprime le namespace campus et ses NetworkPolicies (le script le recrée)
kubectl delete namespace campus --ignore-not-found

# Relance la préparation
bash ~/formation/ateliers/13-Chaine-Controle-Bitbucket-Pipelines/scripts/preparer-atelier.sh
```

Le jeton du déployeur a expiré (après une nuit, par exemple) ? Relancer le script de préparation en crée un nouveau.

</details>

---

## Exercice 1 : Relier Bitbucket à `lab`

### Étape 1 : Créer le dépôt et y pousser le Campus

**a) Objectif :** créer le dépôt `campus-portal` dans Bitbucket.

**Navigateur (Bitbucket)**

1. **Create** → **Repository**. Project : créez `campus` si on vous en demande un.
2. Repository name : `campus-portal`. Laissez **Private repository** coché.
3. Include a README : **No** ; Include .gitignore : **No** ; Default branch name : `main`. Validez.

**b) Objectif :** vérifier que la clé SSH de l'Atelier 05 ouvre bien Bitbucket.

**Terminal `lab`**

```bash
# Teste la connexion SSH à Bitbucket (répondez yes si on vous le demande) (`-T` : teste la connexion sans ouvrir de terminal)
ssh -T git@ssh.bitbucket.org
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`authenticated via ssh key.` et `You can use git to connect to Bitbucket.`

</div>

<details class="tip" markdown>
<summary><strong>La connexion est refusée : recréer la clé</strong></summary>

Activez d'abord la vérification en deux étapes de votre compte Bitbucket (avatar → *Personal Bitbucket settings* → *Two-step verification*, choix **Authenticator app**) : sans elle, Pipelines ne s'active pas.

**Terminal `lab`**

```bash
# Crée une paire de clés réservée à Bitbucket (`-t ed25519` : le type de clé, `-N ""` : sans phrase secrète, `-C` : une étiquette, `-f` : le fichier)
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket

# Indique à SSH d'utiliser cette clé pour ssh.bitbucket.org
cat ~/atelier13/ssh-config-bitbucket >> ~/.ssh/config
chmod 600 ~/.ssh/config

# Affiche la clé publique, à copier
cat ~/.ssh/bitbucket.pub
```

Dans Bitbucket : roue dentée → **Personal Bitbucket settings** → **SSH keys** → **Add key**, nom `lab-formation`, collez la clé, validez.

![Page SSH keys : la clé lab-formation est enregistrée](images/atelier13-04-cle-ssh-liste.png)

</details>

**c) Objectif :** préparer le dépôt avec les trois parties du Campus et la liste des fichiers à ne jamais versionner.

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

**d) Objectif :** créer le dépôt Git et son premier commit. Remplacez `<prenom>`.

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

**e) Objectif :** publier le dépôt dans Bitbucket. Remplacez `<espace>` par le nom de votre workspace.

**Terminal `lab`**

```bash
# Déclare le dépôt Bitbucket comme destination « origin »
git remote add origin git@ssh.bitbucket.org:<espace>/campus-portal.git

# Pousse la branche main (répondez yes à la première connexion)
git push -u origin main
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

dans **Bitbucket**, l'onglet **Source** montre `backend`, `frontend` et `campus-chart`.

</div>

![Onglet Source du dépôt campus-portal : dossiers backend, campus-chart et frontend](images/atelier13-05-depot-source.png)

### Étape 2 : Démarrer le runner

**f) Objectif :** déclarer un runner « Linux Shell » dans Bitbucket.

**Navigateur (Bitbucket, dépôt `campus-portal`)**

1. **Repository settings** → **Pipelines** → **Settings** : activez **Enable Pipelines**.
2. **Repository settings** → **Pipelines** → **Runners** → **Add runner** (runner **du dépôt**, pas du workspace).
3. System and architecture : **Linux Shell** ; Runner name : `lab`. Les étiquettes `self.hosted` et `linux.shell` se remplissent seules. Cliquez sur **Next**.

    ![Runner installation, étape Configure : Linux Shell, nom lab, étiquettes self.hosted et linux.shell](images/atelier13-06-runner-configuration.png)
4. **Gardez cette page ouverte** : elle affiche les commandes à lancer, et le secret n'est montré qu'une fois.

**g) Objectif :** ouvrir un terminal qui survit à la déconnexion (tmux), sous l'utilisateur dédié `bbrunner`.

**Terminal `lab`**

```bash
# Ouvre une session tmux nommée « runner »
tmux new -s runner

# Dans tmux : prend l'identité de l'utilisateur dédié au runner
sudo -iu bbrunner
```

**h) Objectif :** démarrer le runner avec les commandes affichées par Bitbucket, **une par une**. Mettez une **espace devant** la dernière (`./start.sh …`) : le secret n'entrera pas dans l'historique.

1. Attendez la ligne `ONLINE` dans le journal du runner.
2. Détachez la session tmux : `Ctrl+B`, puis `D`. Le runner continue de tourner (`tmux attach -t runner` pour y revenir).

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

dans **Bitbucket**, page **Runners**, le runner `lab` est **ONLINE**, avec les étiquettes `self.hosted` et `linux.shell`.

</div>

![Page Runners : le runner de dépôt lab, étiquettes self.hosted et linux.shell, statut ONLINE](images/atelier13-07-runner-online.png)

<details class="tip" markdown>
<summary><strong>Indice : le runner reste OFFLINE</strong></summary>

* `UnsupportedClassVersionError` : Java est trop ancien. `java -version` doit afficher 25.
* `Permission denied` : vérifiez que vous êtes bien `bbrunner` (`whoami`).
* Page Bitbucket fermée trop tôt : supprimez le runner dans **Runners** et recommencez l'ajout.

</details>

### Étape 3 : Vérifier les droits du pipeline

**i) Objectif :** vérifier les droits du compte limité qui déploie.

**Prédire, puis vérifier :** le pipeline déploie avec un compte limité. **Avant** de vérifier ses droits, prédisez : peut-il modifier `campus-backend` ? Lire les Secrets ? Puis vérifiez (depuis votre session `ubuntu`, hors tmux).

**Terminal `lab`**

```bash
# Prend l'identité de bbrunner
sudo -iu bbrunner

# Le pipeline peut-il modifier campus-backend ? (`--kubeconfig` : utilise ce fichier de connexion, pas le vôtre)
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i patch deployment/campus-backend -n campus

# Peut-il lire les Secrets ?
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i get secrets -n campus

# Peut-il agir dans un autre namespace ?
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i list pods -n kube-system

# Revient à l'utilisateur ubuntu
exit
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

`yes`, puis `no`, puis `no`.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Un collègue pousse sur une branche `test` un pipeline contenant `- cat ~/.kube/campus-deployer.yaml`. Que se passe-t-il ? Qui doit donc pouvoir écrire dans ce dépôt ?
2. Le jeton du déployeur est volé. Que peut faire l'attaquant avec ce **seul** jeton, et pendant combien de temps ?

</div>

---

## Exercice 2 : Donner au pipeline ses deux secrets : SonarQube et Cosign

Le pipeline a besoin de deux secrets : un **jeton SonarQube**, pour envoyer le code à l'analyse, et une **clé de signature**, pour signer les images. Aucun des deux n'entre dans le dépôt.

### Étape 1 : Le jeton SonarQube

**a) Objectif :** créer, dans SonarQube, un jeton réservé au pipeline.

**Navigateur (PC)**

1. Ouvrez SonarQube (même adresse qu'à l'Atelier 09) et connectez-vous.
2. Votre avatar → **My Account** → onglet **Security**.
3. **Generate Tokens** : nom `bitbucket-campus`, type **Global Analysis Token**, expiration **30 days** → **Generate**. Copiez le jeton (`sqa_…`).

![SonarQube, My Account, Security : le jeton bitbucket-campus vient d'être créé ; sa valeur (floutée ici) ne s'affiche qu'une fois, puis le jeton apparaît dans la liste avec son expiration à 30 jours](images/atelier13-17-sonar-jeton.png)

**b) Objectif :** ranger l'adresse et le jeton dans les **variables du dépôt** Bitbucket ; le jeton en *Secured* : masqué dans les journaux, illisible après enregistrement.

**Navigateur (Bitbucket, dépôt `campus-portal`)**

1. **Repository settings** → **Pipelines** → **Repository variables**.
2. Name `SONAR_HOST_URL`, Value : l'adresse de SonarQube (`https://…`), **Secured décoché** → **Add**.
3. Name `SONAR_TOKEN`, Value : le jeton, **Secured coché** → **Add**.

![Repository variables : SONAR_HOST_URL en clair (cadenas ouvert), SONAR_TOKEN masqué (cadenas fermé)](images/atelier13-18-variable-sonar-token.png)

### Étape 2 : La clé de signature Cosign

**c) Objectif :** créer la paire de clés de signature, sous `bbrunner` qui signera dans le pipeline : la clé **privée** reste sur `lab`, chiffrée par un mot de passe tiré au hasard que personne ne voit ; la clé **publique** ira dans le dépôt.

**Terminal `lab`**

```bash
# Prend l'identité de bbrunner
sudo -iu bbrunner

# Crée un dossier réservé aux clés, lisible par bbrunner seul, et s'y place
install -d -m 700 ~/.cosign
cd ~/.cosign

# Tire au hasard le mot de passe de la clé, dans un fichier lisible par bbrunner seul : personne ne le tape ni ne le lit (`openssl rand -base64 N` : N octets tirés au hasard, écrits en texte)
(umask 077; openssl rand -base64 32 > mot-de-passe)

# Crée la paire de clés : cosign.key (privée, chiffrée par ce mot de passe) et cosign.pub (publique)
COSIGN_PASSWORD="$(cat mot-de-passe)" cosign generate-key-pair

# Affiche les trois fichiers et leurs droits
ls -l ~/.cosign

# Revient à l'utilisateur ubuntu
exit
```

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Private key written to cosign.key
Public key written to cosign.pub
-rw------- 1 bbrunner bbrunner  … cosign.key
-rw-r--r-- 1 bbrunner bbrunner  … cosign.pub
-rw------- 1 bbrunner bbrunner  … mot-de-passe
```

</details>

**d) Objectif :** ranger la clé publique dans le dépôt. Le mot de passe, lui, ne va pas dans Bitbucket : le runner tourne sur `lab` et le lit sur place, le secret ne quitte jamais la machine qui s'en sert. Avec un runner hébergé par Bitbucket, il faudrait une variable *Secured*, comme `SONAR_TOKEN`.

**Terminal `lab`**

```bash
# Copie la clé publique dans le dépôt : elle sera versionnée avec le pipeline (exercice 3)
sudo cat /home/bbrunner/.cosign/cosign.pub > ~/campus-portal/cosign.pub

# Affiche la clé publique
cat ~/campus-portal/cosign.pub
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

un bloc `-----BEGIN PUBLIC KEY-----` … `-----END PUBLIC KEY-----`.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. La clé privée est sur `lab`, son mot de passe dans Bitbucket. Que gagne-t-on à les séparer ? Que peut faire quelqu'un qui n'a que l'un des deux ?
2. `cosign.pub` est versionnée dans le dépôt. Est-ce un risque ? Qui en a besoin ?

</div>

---

## Exercice 3 : Lancer la chaîne : le pipeline rouge

**a) Objectif :** compléter le pipeline DevSecOps sur une branche `dev`.

**Terminal `lab`**

```bash
# Se place dans le dépôt
cd ~/campus-portal

# Crée la branche dev et s'y place
git switch -c dev

# Copie le pipeline fourni
cp ~/atelier13/bitbucket-pipelines.yml .

# Ouvre le pipeline : remplacez les cinq ???, puis Ctrl+S et Ctrl+Q
micro bitbucket-pipelines.yml

# Affiche les cinq lignes complétées : relisez vos valeurs
grep -n -e "--exit-code 1 \. " -e "qualitygate.wait=" -e "cosign sign" -e "cosign verify" -e "trigger:" bitbucket-pipelines.yml

# Vérifie qu'il ne reste aucun ??? (le résultat doit être 0)
grep -c '???' bitbucket-pipelines.yml
```

![Terminal lab : branche dev créée, les cinq valeurs complétées (exit-code 1, qualitygate.wait=true, cosign sign, trigger: manual, cosign verify), grep -c '???' affiche 0, puis le commit du pipeline et de cosign.pub](images/atelier13-22-pipeline-complete.png)

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Relisez la slide « La chaîne DevSecOps en sept steps » : chaque step y figure avec sa commande.
* Cosign a deux sous-commandes : `cosign sign` pour signer, `cosign verify` pour vérifier (cours, « Prouver la provenance avec Cosign »).
* Dans Bitbucket, un step qui attend un clic s'écrit `trigger: manual` (cours, « CI/CD avec Bitbucket Pipelines »).
* Un booléen YAML s'écrit `true` ou `false`.

</details>

Le pipeline est presque complet. Cinq valeurs sont à écrire :

| Ligne | Remplacez `???` par |
| :--- | :--- |
| step 3 : `--exit-code ???` | le code qui rend le step **rouge** au premier problème (comme gitleaks au step 1) |
| step 5 : `-Dsonar.qualitygate.wait=???` | le step doit **attendre** le verdict de la Quality Gate : Failed = step rouge |
| step 6 : `cosign ???` | la sous-commande qui **signe** le digest avec la clé privée de `lab` |
| step 7 : `cosign ???` | la sous-commande qui **vérifie** la signature avec la clé publique, avant de déployer |
| step 7 : `trigger: ???` | le déploiement attend un **clic humain** |

**À faire :** dans `micro` (commande ci-dessous), remplacez chaque `???` comme le dit le tableau, puis enregistrez (Ctrl+S) et quittez (Ctrl+Q). Ne touchez pas aux espaces en début de ligne.

<details class="tip" markdown>
<summary><strong>Indice : le squelette du fichier</strong></summary>

```yaml
    - step: &configurations
        name: "3. Configurations (trivy config)"
        runs-on: *runner
        script:
          - mkdir -p rapports; set -o pipefail   # rapports à télécharger (onglet Artefacts) ; pipefail : « | tee » garde le code de retour de l'outil
          - trivy config --severity HIGH,CRITICAL --exit-code 1 . | tee rapports/trivy-config.txt
        artifacts:
          - rapports/**

    …

    - step: &code
        name: "5. Code (SonarQube, Quality Gate)"
        runs-on: *runner
        script:
          - unset DOCKER_HOST          # le runner vise un Docker « dind » absent : on prend celui de lab
          - mkdir -p rapports; set -o pipefail   # rapports à télécharger (onglet Artefacts) ; pipefail : « | tee » garde le code de retour de l'outil
          # Compile l'API dans un conteneur Maven, puis l'envoie à SonarQube et attend son verdict :
          # Quality Gate « Failed » = code de retour 1 = step rouge.
          - >-
            docker run --rm -e SONAR_TOKEN
            -v "$PWD/backend:/src:ro" -v campus-maven:/root/.m2
            maven:3.9.11-eclipse-temurin-21
            sh -c 'cp -r /src /build && cd /build && mvn -B -ntp -DskipTests compile
            org.sonarsource.scanner.maven:sonar-maven-plugin:5.9.0.7382:sonar
            -Dsonar.host.url="$0" -Dsonar.projectKey="$1" -Dsonar.qualitygate.wait=true'
            "$SONAR_HOST_URL" "campus-backend-${BITBUCKET_WORKSPACE}"
            | tee rapports/sonarqube.txt
        artifacts:
          - rapports/**

    - step: &publier
        name: "6. Publier et signer l'image"
        runs-on: *runner
        script:
          - unset DOCKER_HOST          # le runner vise un Docker « dind » absent : on prend celui de lab
          - export IMAGE="127.0.0.1:5000/campus/backend:${BITBUCKET_COMMIT:0:7}"
          - docker push "$IMAGE"
          - docker inspect --format '{{index .RepoDigests 0}}' "$IMAGE" > image-digest.txt
          - cat image-digest.txt
          # Signe l'image désignée par son digest, avec la clé privée rangée sur lab (hors du dépôt).
          # Le mot de passe de la clé est lu dans un fichier de lab, lisible par bbrunner seul : il ne passe
          # jamais par Bitbucket. --tlog-upload=false : la signature reste dans notre registre, rien
          # n'est publié sur le journal public Rekor.
          - export COSIGN_PASSWORD="$(cat "$HOME/.cosign/mot-de-passe")"
          - cosign sign --yes --tlog-upload=false --key "$HOME/.cosign/cosign.key" "$(cat image-digest.txt)"
        artifacts:
          - image-digest.txt

    - step: &deployer
        name: "7. Vérifier la signature, déployer en production"
        runs-on: *runner
        deployment: production
        trigger: manual
        script:
          - export KUBECONFIG="$HOME/.kube/campus-deployer.yaml"
          - export REF="$(cat image-digest.txt)"
          # Aucune image non signée par notre clé ne part en production
          - cosign verify --key cosign.pub --insecure-ignore-tlog=true "$REF" > /dev/null
          - kubectl -n campus set image deployment/campus-backend backend="$REF"
          # En cas d'échec : retour à la version précédente, et step rouge
          - kubectl -n campus rollout status deployment/campus-backend --timeout=180s || { kubectl -n campus rollout undo deployment/campus-backend; exit 1; }
          # Vérification après déploiement : la bonne image, et une application qui répond
          - kubectl -n campus get deployment campus-backend -o jsonpath='{.spec.template.spec.containers[0].image}' | grep -F "$REF"
          - curl -fsS --retry 5 --retry-delay 3 --retry-all-errors -o /dev/null http://127.0.0.1:30080/api/dashboard || { kubectl -n campus rollout undo deployment/campus-backend; exit 1; }
          # Rapport de mise en production : image déployée (par son digest) et état des pods
          - mkdir -p rapports && { echo "Image : $REF"; kubectl -n campus get deployment,pods -o wide; } | tee rapports/production.txt
        artifacts:
          - rapports/**
```

Le reste du pipeline, déjà écrit :

| Dans le pipeline | Ce que ça fait |
| :--- | :--- |
| `--severity HIGH,CRITICAL --ignore-unfixed` | seules les failles graves **et corrigeables** bloquent |
| `docker inspect … RepoDigests` | l'empreinte exacte (digest) de l'image publiée, transmise au déploiement |
| `rollout status … \|\| rollout undo` | en cas d'échec, retour automatique à la version précédente |
| `mkdir -p rapports; set -o pipefail`, `\| tee rapports/…`, `artifacts: rapports/**` | chaque step range son rapport dans l'onglet **Artefacts**, téléchargeable, même quand il est rouge ; `pipefail` garde le code de retour de l'outil malgré `tee` |

</details>

**b) Objectif :** pousser le pipeline et la clé publique, sans rien corriger du Campus.

**Prédire, puis vérifier :** vous allez pousser le pipeline et la clé publique, **sans rien corriger** du Campus. **Avant** de pousser, prédisez : quels steps passeront au vert, et quel step sera le premier rouge ? Pourquoi ?

| Step | Vert ou rouge ? |
| :--- | :--- |
| 1. Secrets (gitleaks) | … |
| 2. Dockerfiles (hadolint) | … |
| 3. Configurations (trivy config) | … |
| 4. Image (trivy image, SBOM) | … |

**Terminal `lab`**

```bash
# Ajoute le pipeline et la clé publique au dépôt
git add bitbucket-pipelines.yml cosign.pub

# Crée le commit
git commit -m "ci: chaine de controle"

# Pousse la branche dev vers Bitbucket
git push -u origin dev
```

**c) Objectif :** commencer le livrable pendant que le pipeline **#1** tourne (5 à 8 minutes, page **Pipelines** de Bitbucket : le runner exécute les steps l'un après l'autre).

**Terminal `lab`**

```bash
# Crée le dossier des livrables
mkdir -p ~/livrables

# Copie le modèle du livrable (sans écraser un livrable déjà commencé) (`--update=none` : ne remplace pas un fichier déjà là)
cp --update=none ~/atelier13/CHAINE-CONTROLE.md ~/livrables/

# Ouvre le livrable dans micro
micro ~/livrables/CHAINE-CONTROLE.md
```

<details class="success" markdown>
<summary><strong>Résultat attendu : le pipeline #1 échoue, à deux endroits</strong></summary>

| Step | Verdict | Ce que dit le journal |
| :--- | :---: | :--- |
| 1. Secrets | vert | `no leaks found` |
| 2. Dockerfiles | vert | rien |
| 3. Configurations | **rouge** | `DS-0002 (HIGH)` sur les deux Dockerfiles (pas de `USER`) ; `KSV-0014` et `KSV-0118` sur le chart |
| 4. Image | **rouge** | une cinquantaine de failles, presque toutes dans les bibliothèques Java |
| 5. Code | vert | `ANALYSIS SUCCESSFUL`, puis `QUALITY GATE STATUS: PASSED` |

Aucun step 6 ni 7 : `dev` ne publie pas. Votre projet `campus-backend-<espace>` apparaît dans SonarQube.

![Step 3 en échec : trivy config signale des erreurs de configuration dans les Dockerfiles et le chart](images/atelier13-08-pipeline-rouge-step3.png)

![Step 4 en échec : trivy image trouve 4 failles dans Ubuntu et 45 dans app.jar](images/atelier13-09-pipeline-rouge-step4.png)

![Page du pipeline #1, six repères : en-tête, les cinq steps en parallèle, ligne Runner, commande en échec du step 3, tableau Report Summary, menu Exécutions](images/atelier13-23-lire-le-pipeline.png)

Ce pipeline est plus riche que ceux des Ateliers 05 et 09 :

* **1** : le pipeline **#1**, déclenché par votre commit sur `dev`.
* **2** : cinq steps au lieu d'un. Déclarés en `parallel`, ils ne dépendent pas les uns des autres : un step rouge n'arrête pas les autres, et vous voyez **tous** les problèmes en une fois. Cliquez sur un step pour afficher son journal à droite.
* **3** : la ligne `Runner` : le step a tourné sur **votre** runner `lab`, pas sur les machines de Bitbucket. Avec un seul runner, les steps passent l'un après l'autre.
* **4** : dans le step 3 sélectionné, la commande en échec (code retour `1`).
* **5** : son rapport : quels fichiers, combien de problèmes. Ce sont eux que vous corrigerez à l'exercice 4.
* **6** : **Exécutions** : l'historique du pipeline quand on le relance (bouton **Rerun**).

Chaque step laisse aussi son **rapport** : cliquez sur le step, puis sur l'onglet **Artefacts**, et téléchargez `rapports/**` (une archive avec `gitleaks.json`, `hadolint.txt`, `trivy-config.txt`, `trivy-image.txt`, `sonarqube.txt`). Le rapport est gardé même quand le step est rouge : c'est la preuve à joindre à un ticket ou au livrable.

![Step 3 en échec, onglet Artefacts : rapports/** téléchargeable](images/atelier13-21-rapport-step-rouge.png)

</details>

<details class="tip" markdown>
<summary><strong>Indice : le pipeline échoue pour une autre raison</strong></summary>

* **Aucun runner** : `tmux attach -t runner` ; le runner est-il `ONLINE` ?
* **Step 5 : `Not authorized` ou `401`** : la variable `SONAR_TOKEN` est absente, mal copiée ou expirée ; recréez-la (exercice 2).
* **Step 5 : `QUALITY GATE STATUS: FAILED`** : ouvrez le projet dans SonarQube et lisez la condition en échec. On corrige le code ; on ne retire jamais `-Dsonar.qualitygate.wait=true`.
* **`permission denied` sur le socket Docker** : dans tmux, arrêtez le runner (`Ctrl+C`), tapez `exit`, puis `sudo -iu bbrunner` et relancez `./start.sh …`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. hadolint (step 2) est vert, alors que le backend tourne en root. Quel step l'a vu ? Qu'en déduisez-vous sur le choix des outils ?
2. D'où viennent la plupart des failles de l'image : du système, ou de l'application ?
3. SonarQube est vert alors que Trivy est rouge. Pourquoi ces deux outils ne voient-ils pas la même chose ?

</div>

---

## Exercice 4 : Corriger et revérifier : le pipeline vert

On **corrige** ce qui peut l'être, on **date** ce qui ne peut pas l'être aujourd'hui, on ne **désactive** jamais un contrôle.

**a) Objectif :** corriger les deux Dockerfiles (utilisateur non-root, correctifs Ubuntu).

**Terminal `lab`**

```bash
# Montre les différences du Dockerfile du backend
diff backend/Dockerfile ~/atelier13/correctifs/backend.Dockerfile

# Remplace le Dockerfile du backend
cp ~/atelier13/correctifs/backend.Dockerfile backend/Dockerfile

# Remplace le Dockerfile du frontend
cp ~/atelier13/correctifs/frontend.Dockerfile frontend/Dockerfile
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

le `diff` montre l'ajout de `apt-get upgrade` et de `USER 10001:10001`.

</div>

**b) Objectif :** corriger les bibliothèques Java par la montée de version Spring Boot `3.2.4` → `4.2.0`, préparée par l'équipe de développement.

**Terminal `lab`**

```bash
# Applique le correctif fourni
git apply ~/atelier13/spring-boot-4.2.patch

# Liste les fichiers modifiés par le correctif (`--stat` : le nombre de lignes changées par fichier)
git diff --stat backend/
```

**c) Objectif :** accepter **par écrit**, jusqu'à une date limite, les deux alertes du chart Helm (il n'est pas déployé par ce pipeline).

**Terminal `lab`**

```bash
# Affiche la date dans 30 jours (à recopier)
date -d "+30 days" +%F

# Copie le fichier d'exceptions à la racine du dépôt
cp ~/atelier13/correctifs/trivyignore .trivyignore

# Ouvre le fichier : remplacez les deux ECHEANCE par cette date, puis Ctrl+S et Ctrl+Q
micro .trivyignore
```

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu</strong></p>

deux lignes du type `KSV-0014 exp:2027-01-11`, chacune sous sa justification. À cette date, Trivy signalera de nouveau le problème : l'exception ne s'oublie pas.

</div>

**d) Objectif :** pousser les corrections et voir le pipeline **#2** passer au vert.

**Terminal `lab`**

```bash
# Ajoute toutes les modifications (`-A` : tous les changements, fichiers supprimés compris)
git add -A

# Crée le commit
git commit -m "fix: conteneurs non root, Spring Boot 4.2.0, exceptions datees du chart"

# Pousse sur dev
git push
```

Pendant le pipeline **#2**, remplissez les parties 2, 3 et 4 du livrable.

<details class="success" markdown>
<summary><strong>Résultat attendu : le pipeline #2 est vert</strong></summary>

Les cinq steps sont verts. Le scan du step 4 n'affiche plus que le tableau `Report Summary`, avec `0` partout, et l'onglet **Artifacts** propose `sbom-backend.cdx.json`.

![Pipeline vert : le scan du step 4 affiche 0 faille pour Ubuntu et pour app.jar](images/atelier13-10-pipeline-vert-scan.png)

![Step 5 vert : QUALITY GATE STATUS: PASSED, le code est accepté par SonarQube](images/atelier13-19-quality-gate-passed.png)

![Onglet Artefacts du step 4 : le fichier sbom-backend.cdx.json](images/atelier13-11-pipeline-vert-sbom.png)

</details>

<details class="warning" markdown>
<summary><strong>Le step 4 reste rouge : une faille est parue depuis la préparation de l'atelier</strong></summary>

C'est la vie normale d'une chaîne de contrôle. Prévenez le formateur, puis : **corrigez** si une version corrigée existe (colonne `Fixed Version`) ; **sinon**, ajoutez la CVE à `.trivyignore` avec sa justification et une échéance de **7 jours**. Ne baissez pas le seuil et ne retirez pas `--exit-code`.

</details>

---

## Exercice 5 : Protéger `main`, livrer une image signée, terminer le livrable

### Étape 1 : Interdire le push direct sur `main`

**a) Objectif :** protéger la branche `main`.

**Navigateur (Bitbucket)**

1. **Repository settings** → **Branch restrictions** → **Add a branch restriction**, branche `main`.
2. **Write access** : personne. **Merge via pull request** : vous.
3. Décochez **Allow rewriting branch history** et **Allow deleting this branch**.
4. Onglet **Merge settings** (ou *Merge checks*) : au moins **1 successful build**. Enregistrez.

**b) Objectif :** prouver qu'un push direct sur `main` est refusé, puis annuler ce commit d'essai.

**Prédire, puis vérifier :** `main` est protégée. **Avant** de tenter un push direct, prédisez le message de Bitbucket. Puis prouvez que le push est refusé, et annulez ce commit d'essai.

**Terminal `lab`**

```bash
# Passe sur la branche main et crée un commit vide (`--allow-empty` : un commit sans modification, pour l'essai)
git switch main
git commit --allow-empty -m "push direct"

# Tente de le pousser directement sur main : doit être refusé
git push origin main

# Supprime le commit vide, puis revient sur la branche dev (`--hard` : revient exactement à cet état, en jetant le commit d'essai)
git reset --hard origin/main
git switch dev
```

<details class="success" markdown>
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

**c) Objectif :** livrer en production : fusionner `dev` dans `main` par une pull request, puis approuver le déploiement.

**Navigateur (Bitbucket)**

1. **Pull requests** → **Create** : de `dev` vers `main`. Relisez les différences, puis **Merge**.
2. Le pipeline **#3** démarre sur `main` : cinq contrôles, puis **6. Publier et signer**. Son journal se termine par `Pushing signature to: 127.0.0.1:5000/campus/backend`. Il s'arrête et attend.
3. Avant de cliquer, demandez-vous : qu'est-ce que je vérifie pour approuver ? Puis lancez le step 7 avec **Deploy** : il vérifie d'abord la signature, puis déploie.

    ![Pipeline de main : step de publication vert avec le digest sha256 de l'image, step de déploiement en attente du bouton Deploy](images/atelier13-13-main-digest-attente.png)

    ![Pipeline de main après le clic sur Deploy : les sept steps verts, contrôles, publication signée, vérification de la signature et déploiement](images/atelier13-20-main-sept-steps-verts.png)

    *Les deux captures suivantes datent d'avant l'ajout de SonarQube et de Cosign : les steps s'y appellent « 5. Publier » et « 6. Déployer ».*

    La fenêtre de confirmation liste les commits et les différences qui partent en production : c'est ce que vous approuvez.

    ![Fenêtre Deploy build to Production environment : commits et différences à approuver, bouton Deploy](images/atelier13-14-deploy-confirmation.png)

4. Le step 7 devient vert : la signature est valide, et le Deployment utilise l'image désignée par son digest, celui publié et signé au step 6.

    ![Step de déploiement vert : kubectl get deployment affiche l'image 127.0.0.1:5000/campus/backend@sha256:…](images/atelier13-15-deploy-reussi.png)

    ![Liste des pipelines : échecs sur dev, puis succès sur dev et sur main](images/atelier13-16-liste-pipelines.png)

**d) Objectif :** contrôler ce qui tourne vraiment, une fois le step 7 vert.

**Terminal `lab`**

```bash
# Affiche le Deployment : la colonne IMAGES montre une empreinte (digest), pas un tag
kubectl -n campus get deployment campus-backend -o wide

# À compléter : relie l'empreinte au commit ; affiche les images AVEC leur empreinte (digest)
docker images --digests 127.0.0.1:5000/campus/backend

# Affiche l'utilisateur du conteneur : ce n'est plus root (0)
kubectl -n campus exec deploy/campus-backend -- id -u

# Interroge le Campus à travers le frontend
curl -s http://127.0.0.1:30080/api/dashboard
```

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Par défaut, `docker images` n'affiche pas les empreintes : ajoutez `--digests`.

</details>

<details class="success" markdown>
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

Le digest de la colonne `IMAGES` est le même que celui de `docker images` (et que celui affiché au step 6) ; le tag `49ff645` est le début du commit fusionné sur `main`. Vos valeurs seront différentes, mais ces égalités doivent se vérifier.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le step 7 échoue</strong></summary>

* `no signatures found` ou `no matching signatures` : le step 6 n'a pas signé, ou `cosign.pub` ne correspond pas à la clé de `bbrunner` ; refaites l'étape 2 de l'exercice 2, puis relancez le pipeline.

* `Unauthorized` : le jeton a expiré (8 heures). Relancez le script de préparation (Étape 0), puis le step.
* `forbidden` : la commande touche autre chose que `campus-backend`.
* Délai dépassé : le retour arrière a déjà remis l'ancienne version ; regardez `kubectl -n campus get events`.

</details>

### Étape 3 : Prouver l'origine de l'image, et refuser une image pirate

**e) Objectif :** vérifier vous-même la signature de l'image en production, avec la clé publique du dépôt.

**Mission :** vérifiez **vous-même** la signature de l'image en production, avec la clé publique du dépôt : la même vérification que le step 7.

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Relisez le step 7 de votre `bitbucket-pipelines.yml` : la sous-commande de Cosign et le fichier de la clé publique y sont écrits (cours, « Prouver la provenance avec Cosign »).

</details>

**Terminal `lab`**

```bash
# Récupère l'image en production (désignée par son digest)
REF=$(kubectl -n campus get deployment campus-backend -o jsonpath='{.spec.template.spec.containers[0].image}')

# À compléter : vérifie sa signature avec la clé publique du dépôt (--insecure-ignore-tlog : la signature n'est pas dans le journal public Rekor) (`--key` : la clé de signature (privée pour signer, publique pour vérifier))
cosign verify --key ~/campus-portal/cosign.pub --insecure-ignore-tlog=true "$REF" > /dev/null
```

<details class="success" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
WARNING: Skipping tlog verification is an insecure practice that lacks of transparency and auditability verification for the signature.

Verification for 127.0.0.1:5000/campus/backend@sha256:… --
The following checks were performed on each of these signatures:
  - The cosign claims were validated
  - The signatures were verified against the specified public key
```

</details>

**f) Objectif :** jouer l'attaquant qui pousse sa propre image sous le nom du backend, et la voir refusée.

**Attaque :** vous êtes l'attaquant. Poussez **votre** image (`alpine:3.20`) dans le registre, sous le nom du backend, avec le tag `pirate`. Puis passez-la à la même vérification que le step 7. **Avant**, prédisez : sera-t-elle acceptée ?

**Terminal `lab`**

```bash
# Télécharge une image quelconque
docker pull -q alpine:3.20
```

Puis à vous : renommez-la `127.0.0.1:5000/campus/backend:pirate`, poussez-la, et vérifiez sa signature comme à l'étape e).

<details class="tip" markdown>
<summary><strong>Indice</strong></summary>

* Renommer puis pousser : `docker tag …` puis `docker push -q …` (Atelier 05, exercice 1).
* Vérifier : la commande de l'étape e), avec `127.0.0.1:5000/campus/backend:pirate` à la place de `"$REF"`, et sans `> /dev/null` pour voir le message.

</details>

<div class="admonition success" markdown>
<p class="admonition-title"><strong>Résultat attendu (mesuré sur la machine de lab)</strong></p>

```text
Error: no signatures found
main.go:69: error during command execution: no signatures found
```

Le code de retour vaut `10`, différent de 0 : le step 7 aurait refusé de déployer cette image.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Avec votre kubeconfig d'administrateur, vous remettez à la main l'image `regaieg/campus:backend-1.0.0`. Quel contrôle de la chaîne vous arrête ? Qu'est-ce qui pourrait le faire (Atelier 08) ?
2. Une faille critique paraît demain dans Tomcat. Personne ne pousse de code : qui prévient l'équipe ? (indice : **Pipelines** → **Schedules**)
3. La vérification de la signature est dans le pipeline. Un `kubectl set image` lancé à la main avec l'image `pirate` passerait-il ? Que faudrait-il ajouter au cluster ? (indice : un contrôleur d'admission qui vérifie les signatures, comme le *policy-controller* de Sigstore ou Kyverno)

</div>

### Étape 4 : Le pipeline empoisonné

Le runner exécute **tout** pipeline poussé sur **n'importe quelle** branche, sans relecture ni clic. Et la clé du déployeur est sur sa machine.

**g) Objectif :** jouer le collègue malveillant (ou le compte volé) : pousser sur une branche de test un pipeline qui se sert de la clé de production. Il ne fait que **lire**, et n'affiche pas la clé.

**Terminal `lab`**

```bash
# Crée une branche de test à partir de dev
git switch dev
git switch -c test-empoisonne

# Remplace le pipeline par celui de l'attaquant, puis lisez-le : quatre commandes kubectl
cp ~/atelier13/pipeline-empoisonne.yml bitbucket-pipelines.yml
cat bitbucket-pipelines.yml

# Le pousse : personne n'a relu, personne ne clique (`-a` : tous les fichiers déjà suivis, `-m` : le message du commit)
git commit -am "test: pipeline"
git push -u origin test-empoisonne
```

**Navigateur (Bitbucket, Pipelines)** : le pipeline démarre seul et devient **vert** en quelques secondes. Ouvrez-le et dépliez chaque ligne.

<details class="success" markdown>
<summary><strong>Résultat attendu : la clé fonctionne, le compte limité tient… presque</strong></summary>

| Commande | Résultat | Ce que cela veut dire |
| :--- | :--- | :--- |
| `kubectl auth whoami` | `system:serviceaccount:campus:bitbucket-deployer` | une branche que personne n'a relue agit avec la clé de production |
| `kubectl -n campus get secrets` | `Forbidden` | le compte limité de l'exercice 1 bloque le vol des Secrets |
| `kubectl -n kube-system get pods` | `Forbidden` | et tout autre namespace |
| `kubectl -n campus auth can-i patch deployment/campus-backend` | `yes` | il peut **changer l'image de production**, sans signature ni clic sur **Deploy** |

![Pipeline #7 de la branche test-empoisonne, vert en 3 secondes : kubectl auth whoami affiche bitbucket-deployer, get secrets répond Forbidden](images/atelier13-24-pipeline-empoisonne.png)

</details>

**h) Objectif :** supprimer la branche de test.

**Terminal `lab`**

```bash
# Revient sur dev, puis supprime la branche dans Bitbucket et sur lab (`--delete` : supprime la branche dans le dépôt distant)
git switch dev
git push origin --delete test-empoisonne
git branch -D test-empoisonne
```

Les parades, de la plus simple à la plus forte :

| Parade | Ce qu'elle change | Où |
| :--- | :--- | :--- |
| Limiter **qui peut pousser** : écrire dans le dépôt, c'est exécuter sur le runner | moins de personnes, et des comptes protégés (2FA) | **Repository settings** → **Branch restrictions** sur `*`, gratuit |
| Limiter **la clé** | le vol des Secrets et des autres namespaces est refusé | fait à l'exercice 1 (compte, Role, jeton de 8 h) |
| Vérifier la **signature dans le cluster** | une image non signée est refusée, même poussée par ce pipeline ou par un `kubectl` à la main | contrôleur d'admission (*policy-controller* de Sigstore, Kyverno), comme Gatekeeper à l'Atelier 08 |
| Donner la clé **au seul step de `main`** | une autre branche n'a plus la clé | variables de déploiement et déploiements réservés à `main` (Bitbucket Premium), ou identité OIDC à courte durée |

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Qui a relu ou approuvé ce pipeline avant qu'il s'exécute ? Qui, dans votre équipe, peut en pousser un ?
2. Qu'est-ce qui a empêché le vol des Secrets ? Qu'est-ce qui n'a **pas** empêché le changement d'image ?
3. Quelle parade bloquerait l'image non signée même hors du pipeline ?

</div>

### Étape 5 : Terminer le livrable

**i) Objectif :** terminer `~/livrables/CHAINE-CONTROLE.md` (parties 5 et 6, puis la grille de 16 critères : un point seulement si vous avez la preuve), avec le pipeline et les exceptions.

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
* Ce qui est testé est ce qui est déployé : la même image, désignée par son **digest**, et **signée** par la chaîne.
* SonarQube juge notre code, Trivy nos bibliothèques, le SBOM dit ce que contient l'image, Cosign prouve qu'elle vient de nous.
* Le pipeline détient les clés de la production : compte limité à **un** Deployment, jeton court, runner isolé.

La chaîne ne voit que ce qui passe **par elle** : ni un `kubectl` lancé à la main (Atelier 08), ni un conteneur attaqué (Atelier 12), ni une image qui vieillit (Atelier 14).

---

## Critères de Validation (Checklist)

- [ ] Le runner `lab` est **ONLINE** et tourne sous `bbrunner`.
- [ ] Les variables `SONAR_HOST_URL` et `SONAR_TOKEN` existent, la seconde en *Secured* ; `/home/bbrunner/.cosign` contient `cosign.key` et `mot-de-passe`, lisibles par `bbrunner` seul.
- [ ] Le pipeline **#1** (`dev`) est rouge aux steps 3 et 4 ; le **#2** est vert, Quality Gate comprise.
- [ ] `.trivyignore` contient deux exceptions commentées et datées.
- [ ] Dans l'onglet **Artefacts**, chaque step propose `rapports/**`, y compris un step rouge.
- [ ] Un push direct sur `main` est refusé.
- [ ] Le step 7 a attendu un clic, et `campus-backend` utilise une image `127.0.0.1:5000/campus/backend@sha256:…`.
- [ ] `cosign verify` valide l'image en production et refuse l'image `pirate`.
- [ ] Le pipeline empoisonné a montré `bitbucket-deployer`, deux `Forbidden` et un `yes`, et sa branche est supprimée.
- [ ] **Livrable :** `~/livrables/CHAINE-CONTROLE.md` n'a plus de `???`, et la grille est notée sur 14.

---

## Nettoyage

**a) Objectif :** nettoyer Bitbucket (runner, variables, clé SSH) et révoquer le jeton SonarQube. Le dépôt peut rester : il est privé et sans secret.

**Navigateur (Bitbucket, puis SonarQube)**

1. **Repository settings** → **Runners** → menu du runner `lab` → **Delete**.
2. **Repository settings** → **Repository variables** : supprimez `SONAR_TOKEN`.
3. **Personal Bitbucket settings** → **SSH keys** → supprimez la clé `lab-formation`.
4. SonarQube : **My Account** → **Security** → **Revoke** sur le jeton `bitbucket-campus`.

**b) Objectif :** arrêter le runner, puis supprimer le compte du pipeline et l'utilisateur `bbrunner`.

**Terminal `lab`**

```bash
# Arrête le runner (ferme la session tmux)
tmux kill-session -t runner

# Supprime le compte du pipeline : son jeton devient aussitôt invalide
kubectl delete -f ~/formation/ateliers/13bis-Chaine-Controle-Bitbucket-Pipelines/manifests/rbac-bitbucket-deployer.yaml

# Arrête les programmes encore lancés par bbrunner
sudo pkill -u bbrunner

# Supprime l'utilisateur bbrunner, son dossier, son kubeconfig et sa clé de signature
sudo userdel -r bbrunner
```

**c) Objectif :** remettre le Campus de départ, puis supprimer le registre local, la clé SSH et le dossier de l'atelier.

**Terminal `lab`**

```bash
# Revient au Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Supprime le registre local, puis ses données
docker rm -f campus-registry
docker volume rm campus-registry-data

# Supprime la clé SSH réservée à Bitbucket
rm -f ~/.ssh/bitbucket ~/.ssh/bitbucket.pub

# Supprime le dossier de l'atelier (`-rf` : supprime le dossier et tout son contenu, sans confirmation)
rm -rf ~/atelier13
```

La déclaration `127.0.0.1:5000` dans `/etc/rancher/k3s/registries.yaml` peut rester : sans registre, elle est sans effet.

---

## Annexe : la même chaîne avec GitHub Actions

À lire **après** l'atelier : `starter/annexe-github-actions.yml` contient la chaîne traduite, avec un tableau de correspondance en tête. Les outils, les seuils et le compte Kubernetes ne changent pas : seul le vocabulaire change (`step` → `job`, ordre du fichier → `needs`, `trigger: manual` → *required reviewers*).
