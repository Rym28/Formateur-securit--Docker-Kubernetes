# Atelier 00 : Préparer l'environnement — `bootstrap`, cluster et usine logicielle

### Objectifs Pédagogiques :
* **Lancer** en une commande, depuis **AWS CloudShell**, le poste de travail **`bootstrap`**, un cluster **Kubeadm** de 3 nœuds et tous les outils de la formation.
* **Se connecter** à l'usine logicielle partagée du formateur : GitLab, Jenkins, SonarQube.
* **Maîtriser** le coût de l'environnement : arrêt le soir, reprise le matin, suppression en fin de formation.

> Programme MG7080 : préparation de l'environnement des ateliers 01 à 08

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Outils :** un navigateur. Rien ne s'installe sur votre poste.
* **Fournis par le formateur :** votre accès **AWS Academy Learner Lab**, puis les accès à l'**usine logicielle** qu'il a préparée pour toute la session : l'adresse de GitLab, Jenkins et SonarQube, votre identifiant et un mot de passe **par service**. Vous ne créez pas l'usine : vous n'avez à vous que `bootstrap` et votre cluster Kubernetes.
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** (le terminal de la console AWS) ou **Terminal `bootstrap`** (ouvert depuis CloudShell avec `ssh bootstrap`).

</div>

---

## Contexte Métier

L'équipe Padel365 (une API Spring Boot, un frontend React, une base PostgreSQL) veut industrialiser sa façon de livrer. Il lui faut d'abord un environnement identique pour tous, quel que soit le poste : même un PC d'entreprise verrouillé n'a besoin que d'un navigateur.

```text
Votre navigateur -> AWS CloudShell -> ssh bootstrap -> cluster kubeadm (k8s-control, k8s-worker-1, k8s-worker-2)
                                           |
                                           +--> usine partagée du formateur (HTTPS) : GitLab + registre · Jenkins · SonarQube
```

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Budget AWS Academy : 50 $ pour toute la formation</strong></p>

`bootstrap` et les 3 nœuds du cluster sont facturés tant qu'ils tournent : arrêtez-les chaque soir (section « Le soir, le matin, la fin »). CloudShell est gratuit.

</div>

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez.
* Dans CloudShell, collez avec `Ctrl+Maj+V` (ou clic droit → **Coller**).

</div>

---

## Exercice 1 : Préparer votre environnement

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une seule commande, lancée dans CloudShell, crée tout votre environnement et sert aussi chaque matin.
* Vous travaillez sur `bootstrap`, une machine dans le cloud, et non sur votre poste.

</div>

### Étape 1 : Ouvrir CloudShell

1. Sur **AWS Academy**, ouvrez le cours **AWS Academy Learner Lab** → **Modules** → **Launch AWS Academy Learner Lab**.
2. Cliquez sur **Start Lab** et attendez que le voyant passe au **vert**.
3. Cliquez sur **AWS**, le lien à gauche du voyant : la **console AWS** s'ouvre dans un nouvel onglet.
4. En haut à droite de la console, vérifiez la région : **N. Virginia** (`us-east-1`).
5. Cliquez sur l'icône **CloudShell** (`>_`) de la barre du haut. Un terminal s'ouvre en bas de la page.

### Étape 2 : Lancer l'environnement

**À faire :** lancez la création de votre environnement.

**AWS CloudShell**

```bash
# Crée bootstrap, le cluster et installe tous les outils de la formation
curl -fsSL https://raw.githubusercontent.com/Rym28/devops-mettre-en-oeuvre-une-usine-logicielle-open-source/main/labs/00-Installation-Cluster-CloudShell/scripts/launch-bootstrap.sh | bash
```

L'installation prend environ 15 minutes : le formateur commence le cours pendant ce temps. Elle est finie à la ligne :

```text
==> Environnement prêt. Journal complet : /var/log/bootstrap-ec2.log
```

<details class="tip" markdown>
<summary><strong>Indice : la commande échoue ou CloudShell s'est fermé</strong></summary>

* **« AWS refuse les identifiants »** : la session du Learner Lab est arrêtée. **Start Lab**, rouvrez la console et CloudShell, puis relancez la commande.
* **« Vous êtes sur bootstrap »** : tapez `exit` pour revenir dans CloudShell, puis relancez la commande.
* **CloudShell s'est fermé** (inactivité) : l'installation continue sur `bootstrap`. Rouvrez CloudShell et suivez-la avec `ssh bootstrap sudo tail -f /var/log/bootstrap-ec2.log` (`Ctrl+C` pour sortir).
* **Type d'instance refusé** : ajoutez `-s -- --type t3.medium` après `bash`.

</details>

### Étape 3 : Vérifier votre environnement

**À faire :** ouvrez un terminal sur `bootstrap`.

**AWS CloudShell**

```bash
# Ouvre une session sur bootstrap (pour revenir dans CloudShell : exit)
ssh bootstrap
```

**À faire :** vérifiez le cluster et affichez les adresses de l'usine.

**Terminal `bootstrap`**

```bash
# Liste les 3 nœuds du cluster
kubectl get nodes
# Affiche les adresses des trois services de l'usine
echo "GitLab    : $GITLAB_URL"
echo "Jenkins   : $JENKINS_URL"
echo "SonarQube : $SONAR_URL"
```

Résultat attendu : `k8s-control`, `k8s-worker-1` et `k8s-worker-2` à l'état `Ready`, puis trois adresses en `sslip.io`. Gardez-les : vous les ouvrez à l'étape 4.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

L'invite `ubuntu@bootstrap:~$` confirme que vous êtes sur `bootstrap`. Les trois nœuds sont `Ready`. Vos adresses sont différentes : elles contiennent les adresses IP de l'usine de votre session.

![Terminal bootstrap : les trois nœuds Ready, puis les adresses GitLab, Jenkins et SonarQube en sslip.io](img/atelier00-verification-bootstrap.png)

</details>

<details class="tip" markdown>
<summary><strong>Indice : un nœud n'est pas <code>Ready</code> ou les adresses sont vides</strong></summary>

* **Nœud `NotReady`** : attendez une minute et relancez `kubectl get nodes`. Si cela dure : `cluster-create` (il reprend là où il s'est arrêté).
* **`echo` n'affiche rien** : fermez le terminal (`exit`), puis rouvrez-le avec `ssh bootstrap`.

</details>

### Étape 4 : Se connecter à l'usine

L'usine (GitLab, Jenkins, SonarQube) est créée par le formateur et partagée par toute la session. Il vous remet, **en privé**, votre identifiant (le même partout) et un mot de passe **par service**. Les adresses sont celles affichées à l'étape 3.

**À faire :** dans le navigateur de **votre poste**, ouvrez un onglet par service et connectez-vous avec votre identifiant et le mot de passe de ce service.

Vous êtes connecté quand votre avatar s'affiche dans GitLab et que le projet `padel365/padel365` s'ouvre.

![GitLab connecté : l'avatar en haut à droite et le projet padel365/padel365 ouvert, encadrés](img/atelier00-gitlab-connecte.png)

**À faire :** créez votre jeton d'accès GitLab. Git, sur `bootstrap`, l'utilise à la place de votre mot de passe.

1. GitLab → votre avatar → *Edit profile* → *Access* → *Personal access tokens* → *Generate token* → *Legacy token* ;
2. nom `formation`, portées `read_repository`, `write_repository`, `read_registry` et `write_registry`, puis *Generate token* ;
3. copiez le jeton tout de suite : GitLab ne l'affichera plus. Gardez-le pour toute la formation, sans jamais l'écrire dans un fichier du dépôt.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

**Point 1 :** sur la page *Personal access tokens*, le bouton *Generate token* ouvre un menu ; choisissez *Legacy token*.

![Page Personal access tokens : le bouton Generate token et l'entrée Legacy token du menu, encadrés](img/atelier00-gitlab-jeton-menu.png)

**Point 2 :** le nom du jeton. La date d'expiration proposée par défaut convient.

![Formulaire Generate legacy token : le champ Token name rempli avec formation, encadré](img/atelier00-gitlab-jeton-nom.png)

Plus bas, les quatre portées cochées, puis le bouton *Generate token*.

![Les portées read_repository, read_registry, write_repository et write_registry cochées, et le bouton Generate token, encadrés](img/atelier00-gitlab-jeton-portees.png)

</details>

<details class="tip" markdown>
<summary><strong>Indice : vous ne parvenez pas à vous connecter</strong></summary>

* **Page introuvable ou délai dépassé :** l'usine est arrêtée ; prévenez le formateur.
* **Mot de passe refusé :** vous utilisez peut-être celui d'un autre service.
* **Projet Padel365 absent (erreur 404) :** votre compte n'a pas été ajouté au projet ; prévenez le formateur.

</details>

### Étape 5 (facultative) : Ouvrir `bootstrap` depuis votre PC

CloudShell suffit pour tous les ateliers. Mais depuis votre PC, une seule commande vous donne un terminal sur `bootstrap` **et** vous permet d'ouvrir dans votre navigateur l'application qui y tourne (Padel365 à l'Atelier 02).

**À faire :** récupérez la clé de votre Learner Lab et l'adresse de `bootstrap`.

1. Dans la page du Learner Lab : **AWS Details** → **Download PEM**. Le fichier `labsuser.pem` arrive dans votre dossier **Téléchargements**.
2. Dans la console AWS : **EC2** → **Instances** → ligne `bootstrap`, colonne **Adresse IPv4 publique** : notez-la.

**À faire :** connectez-vous. Remplacez `<IP de bootstrap>` par l'adresse notée.

**Terminal PowerShell, sur votre PC**

```powershell
# Ouvre un terminal sur bootstrap et relie les ports 8080 et 8081 de bootstrap à ceux de votre PC
ssh -i $HOME\Downloads\labsuser.pem -L 8080:localhost:8080 -L 8081:localhost:8081 ubuntu@<IP de bootstrap>
```

À la première connexion, répondez `yes` à la question sur l'empreinte du serveur. L'invite devient `ubuntu@bootstrap` : tous les blocs **Terminal `bootstrap`** des ateliers se tapent ici. Tant que ce terminal est ouvert, `http://localhost:8080` dans le navigateur de votre PC affiche l'application lancée sur `bootstrap`.

<details class="tip" markdown>
<summary><strong>Indice : la connexion échoue</strong></summary>

* **Le fichier s'appelle `labsuser (1).pem` :** le navigateur a gardé une ancienne copie. Mettez ce nom dans la commande, entre guillemets : `-i "$HOME\Downloads\labsuser (1).pem"`.
* **`Permission denied (publickey)` :** la clé vient d'une autre session du Learner Lab, ou `bootstrap` a été créé avant cette étape. Retéléchargez la clé, puis relancez la commande d'installation dans CloudShell (« Le matin : tout redémarrer ») : elle autorise la clé.
* **`UNPROTECTED PRIVATE KEY FILE` ou `bad permissions` :** d'autres utilisateurs du PC peuvent lire la clé (souvent parce qu'elle a été déplacée hors de **Téléchargements**), et `ssh` la refuse. Réservez-la à votre compte, puis relancez la connexion :

    ```powershell
    # Retire les droits hérités et ne laisse que la lecture à votre compte
    icacls $HOME\Downloads\labsuser.pem /inheritance:r /grant:r "${env:USERNAME}:(R)"
    ```

* **`Connection timed out` :** votre réseau bloque le port 22 (SSH). Restez sur CloudShell.
* **macOS ou Linux :** protégez d'abord la clé avec `chmod 400 ~/Downloads/labsuser.pem`, puis utilisez la même commande avec `~/Downloads/labsuser.pem`.

</details>

---

## Le soir, le matin, la fin

Ces commandes se lancent dans **AWS CloudShell** (invite `~ $`), jamais dans le terminal `bootstrap`.

### Le soir : tout arrêter

**À faire :** arrêtez le cluster et `bootstrap` pour ne pas consommer de crédits la nuit.

**AWS CloudShell**

```bash
# Arrête les 3 nœuds du cluster, puis bootstrap une minute plus tard
ssh bootstrap cluster-stop --all
```

Rien n'est supprimé : disques, cluster et dépôt sont conservés.

### Le matin : tout redémarrer

Le matin, ou quand la session du Learner Lab a expiré : **Start Lab** (voyant vert), lien **AWS**, puis CloudShell en `us-east-1`.

**À faire :** redémarrez `bootstrap` et le cluster.

**AWS CloudShell**

```bash
# Redémarre bootstrap et le cluster, met à jour le dépôt de la formation
curl -fsSL https://raw.githubusercontent.com/Rym28/devops-mettre-en-oeuvre-une-usine-logicielle-open-source/main/labs/00-Installation-Cluster-CloudShell/scripts/launch-bootstrap.sh | bash
```

C'est la commande de l'étape 2, sans rien changer. Résultat attendu : `==> Environnement prêt.` Vos objets des ateliers précédents sont toujours en place.

### Fin de formation : tout supprimer

**À faire :** supprimez tout votre environnement.

**AWS CloudShell**

```bash
# Supprime le cluster, puis bootstrap, son adresse IP fixe et son groupe de sécurité
curl -fsSL https://raw.githubusercontent.com/Rym28/devops-mettre-en-oeuvre-une-usine-logicielle-open-source/main/labs/00-Installation-Cluster-CloudShell/scripts/launch-bootstrap.sh | bash -s -- --destroy
```

Résultat attendu : `Destroy complete!` (le cluster), puis `bootstrap supprimée.` Si la commande échoue, relancez-la : elle reprend là où elle s'est arrêtée.

---

## Annexe : ouvrir une application du cluster dans votre navigateur

Les ateliers 03, 06 et 08 vous y renvoient. Les NodePorts du cluster (`30000-32767`) sont ouverts sur Internet. Affichez les IP publiques des nœuds :

**À faire :** relevez les adresses publiques des nœuds dans la console AWS : **EC2** → **Instances**, colonne **Adresse IPv4 publique** des lignes `k8s-control`, `k8s-worker-1` et `k8s-worker-2`.

Une application exposée par un NodePort s'ouvre ensuite à l'adresse `http://<IP publique d'un nœud>:<NodePort>`. Les ateliers indiquent le NodePort à utiliser.

<details class="tip" markdown>
<summary><strong>Secours : le réseau de l'entreprise bloque les NodePorts</strong></summary>

Vérifiez d'abord, depuis CloudShell, que l'application répond : `curl http://<IP publique d'un nœud>:<NodePort>` doit afficher une page (du HTML). Si c'est le cas, c'est votre réseau qui bloque les ports `30000-32767` : faites passer l'application par le port **80** de `bootstrap`.

1. Ouvrez le port 80 de `bootstrap` (une seule fois) :

    **À faire :** ouvrez le port, puis relevez l'adresse de `bootstrap` dans la console (**EC2** → **Instances**, colonne **Adresse IPv4 publique**).

    **AWS CloudShell**

    ```bash
    # Ouvre le port 80 de bootstrap
    aws ec2 authorize-security-group-ingress --group-name bootstrap-sg --protocol tcp --port 80 --cidr 0.0.0.0/0
    ```

    Si la commande répond `InvalidPermission.Duplicate`, le port est déjà ouvert : continuez.

2. Dans le **Terminal `bootstrap`**, ouvrez un tunnel vers le Service, et laissez le terminal ouvert. Pour le frontend Padel365 :

    **À faire :** ouvrez le tunnel.

    ```bash
    # Relie le port 80 de bootstrap au frontend Padel365
    sudo kubectl --kubeconfig /home/ubuntu/.kube/config port-forward --address 0.0.0.0 -n padel365-dev svc/padel365-web 80:80
    ```

    `sudo` permet d'écouter sur le port 80 ; `--kubeconfig` redonne à `kubectl`, lancé en root, votre configuration ; `--address 0.0.0.0` accepte les connexions venues d'Internet. Pour un autre service, remplacez la fin (`-n <namespace> svc/<service> 80:<port du service>`).

3. Ouvrez `http://<IP de bootstrap>` (sans numéro de port). `Ctrl+C` ferme le tunnel ; un seul tunnel à la fois sur le port 80. En fin de formation, refermez le port : `aws ec2 revoke-security-group-ingress --group-name bootstrap-sg --protocol tcp --port 80 --cidr 0.0.0.0/0`.

</details>

---

## Annexe : modifier les fichiers de `bootstrap`

### L'éditeur des ateliers : `micro`

Les ateliers modifient des fichiers sur `bootstrap` avec **`micro`**, un éditeur dans le terminal qui reprend les raccourcis de Windows. Il est installé avec votre environnement.

**Terminal `bootstrap`**

```bash
# Ouvre (ou crée) un fichier dans micro
micro essai.txt
```

| Action | Raccourci |
| :--- | :--- |
| Enregistrer | `Ctrl+S` |
| Quitter | `Ctrl+Q` |
| Copier, couper, coller (dans micro) | `Ctrl+C`, `Ctrl+X`, `Ctrl+V` |
| Coller un texte copié dans le navigateur | `Ctrl+Maj+V` (ou clic droit → **Coller**) |
| Chercher | `Ctrl+F` |
| Annuler | `Ctrl+Z` |

La souris sélectionne du texte et place le curseur. Si `micro` est introuvable (environnement créé avant son ajout) : `sudo apt-get install -y micro`.

`micro` est réglé pour la formation à l'installation de votre environnement : un texte collé garde son indentation, `micro` n'ajoute pas tout seul de guillemets ni de parenthèses, et la touche `Tab` insère 2 espaces (YAML refuse les tabulations).

**Si l'indentation se décale quand vous collez** (les lignes partent en escalier), votre environnement a été créé avant ce réglage. Relancez le script des outils, qui l'écrit (quelques minutes), puis supprimez le texte mal collé (`Ctrl+A` puis `Suppr`) et collez-le de nouveau :

```bash
# Réinstalle les outils de la formation et réécrit les réglages de micro
bash ~/labs/00-Installation-Cluster-CloudShell/scripts/outils-devops.sh
```

### Facultatif : VS Code sur votre poste

Si vous pouvez installer **Visual Studio Code** sur votre poste, il peut ouvrir directement les fichiers de `bootstrap`, avec un terminal intégré. C'est un confort, pas une obligation : tous les ateliers se font avec CloudShell et `micro`.

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Avant de commencer</strong></p>

* Il faut avoir le droit d'installer VS Code et une extension sur votre poste.
* Votre réseau doit laisser sortir le **port 22** (SSH). Beaucoup de réseaux d'entreprise le bloquent : si la connexion de l'étape 5 échoue (`Connection timed out`), restez sur CloudShell et `micro`.
* La clé privée créée à l'étape 2 reste sur votre poste : ne la copiez nulle part et ne la versionnez jamais.

</div>

**Étape 1 : installer l'extension.** Dans VS Code, ouvrez les extensions (`Ctrl+Maj+X`), cherchez **Remote - SSH** (éditeur : Microsoft), puis cliquez sur **Install**.

**Étape 2 : créer une clé SSH sur votre poste.**

**Terminal PowerShell, sur votre poste** (sous macOS ou Linux : le Terminal, avec `mkdir -p ~/.ssh` en première ligne)

```powershell
# Crée le dossier des clés s'il n'existe pas
mkdir -Force $HOME/.ssh
# Crée une paire de clés pour bootstrap : appuyez deux fois sur Entrée (pas de phrase de passe)
ssh-keygen -t ed25519 -f "$HOME/.ssh/bootstrap_poste"
# Affiche la clé publique : copiez toute la ligne (elle commence par ssh-ed25519)
cat "$HOME/.ssh/bootstrap_poste.pub"
```

**Étape 3 : autoriser cette clé sur `bootstrap`.** Remplacez `COLLEZ-ICI-LA-CLÉ` par la ligne copiée, en gardant les apostrophes.

**AWS CloudShell**

```bash
# Ajoute votre clé publique à la liste des clés autorisées sur bootstrap
ssh bootstrap "echo 'COLLEZ-ICI-LA-CLÉ' >> ~/.ssh/authorized_keys"
# Affiche l'adresse IP de bootstrap (ligne HostName) : notez-la
grep -A1 "^Host bootstrap" ~/.ssh/config
```

**Étape 4 : déclarer `bootstrap` dans VS Code.** Appuyez sur `F1`, tapez **Remote-SSH: Open SSH Configuration File**, choisissez le fichier de votre dossier personnel (`C:\Users\<vous>\.ssh\config` sous Windows), ajoutez ces lignes, puis enregistrez :

```text
Host bootstrap
  HostName <adresse IP notée à l'étape 3>
  User ubuntu
  IdentityFile ~/.ssh/bootstrap_poste
```

**Étape 5 : se connecter.** `F1` → **Remote-SSH: Connect to Host** → `bootstrap` → plateforme **Linux** → **Continue** (empreinte du serveur). VS Code s'installe sur `bootstrap` à la première connexion (une minute).

* **File → Open Folder** → `/home/ubuntu/padel365` : l'explorateur affiche les fichiers du dépôt ;
* **Terminal → New Terminal** : un terminal sur `bootstrap`, utilisable pour tous les blocs **Terminal `bootstrap`** des ateliers.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

En bas à gauche, VS Code affiche **SSH: bootstrap**, et l'invite du terminal intégré est `ubuntu@bootstrap`.

</details>

L'adresse de `bootstrap` est fixe : la configuration reste valable toute la formation. Le soir, quand `bootstrap` est arrêté, VS Code perd la connexion ; le matin, une fois l'environnement redémarré (« Le matin : tout redémarrer »), reconnectez-vous par l'étape 5.

---

## À retenir

* Tout se passe dans le navigateur : **CloudShell** → `ssh bootstrap` → le cluster. Votre poste n'a besoin de rien.
* **Une seule commande** crée l'environnement, le redémarre chaque matin et, avec `--destroy`, le supprime.
* `bootstrap` porte **tous les outils** de la formation et le dépôt dans `~/formation` (raccourci `~/labs/`).
* L'**usine partagée** du formateur (GitLab, Jenkins, SonarQube) sert à toute la session ; Git s'authentifie auprès de GitLab par **jeton d'accès**, jamais par mot de passe dans un fichier.
* Les ressources AWS coûtent tant qu'elles tournent : **`cluster-stop --all`** chaque soir.

L'environnement est prêt, mais l'équipe Padel365 travaille encore à l'ancienne : chacun pousse directement sur la branche principale, sans relecture, et personne ne sait quelle version tourne. L'Atelier 01 met en place un **workflow Git collaboratif**.

---

## Critères de Validation (Checklist)

- [ ] Dans CloudShell, la commande de l'étape 2 s'est terminée par `==> Environnement prêt.`
- [ ] Dans le terminal `bootstrap`, `kubectl get nodes` affiche `k8s-control`, `k8s-worker-1` et `k8s-worker-2` à l'état `Ready`.
- [ ] Dans le terminal `bootstrap`, `echo $GITLAB_URL` affiche l'adresse de GitLab.
- [ ] Vous vous connectez à GitLab, Jenkins et SonarQube, et votre jeton GitLab est créé et noté.

---

👉 Rendez-vous à l'[Atelier 01 : Workflow collaboratif avec Git](../01-Git-Workflow-Collaboratif/README.md).
