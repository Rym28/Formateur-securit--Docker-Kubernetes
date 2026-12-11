# Atelier 05 : Infrastructure as Code avec OpenTofu et Ansible

### Objectifs Pédagogiques :
* **Écrire** les fichiers de configuration OpenTofu.
* **Exécuter** les commandes `plan` et `apply`.
* **Appliquer** une configuration de base avec Ansible.

> Programme MG7080 : chapitre 6 « Infrastructure as Code avec OpenTofu et Ansible » · Objectif 5

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md). Le Learner Lab est démarré (voyant vert), AWS CloudShell est ouvert en région `us-east-1`, et `ssh bootstrap` fonctionne. OpenTofu, Ansible et l'AWS CLI y sont installés (installés par l'Atelier 00). Rien ne s'installe sur votre poste.
* **Fournis par le formateur :** votre identifiant GitLab.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Branche de départ :** `pratique-6.2-depart`.
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**.

</div>

<div class="admonition warning" markdown>
<p class="admonition-title"><strong>Budget AWS Academy</strong></p>

L'atelier crée 2 instances `t3.small` (environ 0,02 $/h chacune) en plus de `bootstrap` et du cluster. L'exercice 4 les détruit : ne le sautez pas.

</div>

---

## Contexte Métier

À l'Atelier 04, Jenkins a pris en charge la construction et la publication des images à chaque push. Mais les machines de l'environnement de recette, elles, sont toujours montées à la main dans la console AWS. Personne ne savait plus quelle machine servait à quoi, deux serveurs « identiques » n'avaient pas les mêmes paquets, et la facture AWS ne disait pas quel projet coûtait quoi.

L'équipe plateforme a décidé :

1. **OpenTofu crée l'infrastructure** : réseau, pare-feu, machines. Le code est versionné, relu en Merge Request, et chaque ressource porte les étiquettes de coûts du projet (`projet`, `environnement`, `centre_cout`…).
2. **Ansible configure les machines** : paquets et comptes administrateurs. Relancer la configuration ne change rien si tout est déjà conforme.

Votre mission : créer l'environnement `dev` (2 machines), le configurer, puis le détruire.

```text
AWS CloudShell -> ssh bootstrap -> tofu apply          -> VPC + 2 instances padel365-dev-1 / padel365-dev-2
                                -> ansible-playbook    -> paquets et compte administrateur sur les 2 instances
```

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **Tout le code est donné.** Recopiez chaque bloc dans le fichier indiqué, puis lisez le tableau qui l'explique. Les encadrés **« Indice »** sont repliés : ouvrez-les si une commande échoue.
* Remplacez partout `<prenom>` par votre prénom en minuscules, sans accent (exemple : `lea`).
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter (`Ctrl+C` / `Ctrl+V` pour copier-coller, la souris pour sélectionner). Dans CloudShell, collez avec `Ctrl+Maj+V`.

</div>

---

## Avant de commencer : ce qui est déjà en place

* **L'accès à AWS, sans mot de passe.** Sur `bootstrap`, les commandes `tofu` et `aws` parlent à AWS sans que vous tapiez d'identifiant : la machine porte un **rôle** AWS (`LabRole`, fourni par le Learner Lab). Aucune clé d'accès n'est écrite dans un fichier ni dans le code.
* **Les machines existantes ne risquent rien.** Votre compte contient déjà `bootstrap` et les nœuds du cluster. OpenTofu ne gère que les ressources inscrites dans son **état**, c'est-à-dire celles qu'il a créées lui-même : il ne touchera jamais aux autres.
* **Presque tout le code est fourni** dans la branche `pratique-6.2-depart`. Dans `infra/` : le provider (`versions.tf`), les variables (`variables.tf`), la sortie (`outputs.tf`), les valeurs de l'environnement `dev` (`formation.tfvars`), le module réseau (`modules/vpc/`) et le script `preparer.sh`. Dans `ansible/` : les réglages (`ansible.cfg`) et le dossier `cles/`. Vous écrivez deux fichiers : **`infra/main.tf`** et **`ansible/socle.yml`**.

---

## Étape 0 : Préparer le terminal `bootstrap`

**À faire :** ouvrez un terminal sur `bootstrap` depuis CloudShell.

**AWS CloudShell**

```bash
# Ouvre une session SSH sur bootstrap (raccourci créé à l'Atelier 00)
ssh bootstrap
```

**À faire :** clonez Padel365, placez-vous sur la branche de départ et repérez les deux dossiers de l'atelier.

**Terminal `bootstrap`**

```bash
# Clone Padel365 (si Git répond « already exists », il est déjà cloné : passez à la ligne suivante)
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365
# Entre dans le dépôt
cd ~/padel365
# Récupère les branches à jour
git fetch origin
# Se place sur la branche de départ de l'atelier
git switch pratique-6.2-depart
# Liste le code OpenTofu (infra) et le code Ansible (ansible)
ls infra ansible
```

Git ne demande plus rien si vous avez enregistré vos identifiants (Atelier 01, étape 1) ; sinon, saisissez votre identifiant GitLab, puis votre **jeton d'accès** comme mot de passe. Si `git switch` refuse de changer de branche à cause de fichiers modifiés, suivez « Repartez de zéro » ci-dessous.

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

Si des instances `padel365-dev-*` existent encore d'une tentative précédente, détruisez-les d'abord (exercice 4), puis :

**À faire :** supprimez votre ancienne copie du dépôt.

**Terminal `bootstrap`**

```bash
# Supprime le dépôt local et tous vos fichiers d'atelier
rm -rf ~/padel365
```

et reprenez l'étape 0.

</details>

---

## Exercice 1 : Écrire l'infrastructure avec OpenTofu

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un module se **réutilise** en lui fournissant des entrées et en lisant ses sorties.
* Les blocs se **référencent** ; OpenTofu en déduit l'ordre de création.

</div>

### Étape 1 : Lire ce qui est fourni

**À faire :** affichez les fichiers fournis, puis les entrées et les sorties du module réseau.

**Terminal `bootstrap`**

```bash
# Se place dans le dossier OpenTofu
cd ~/padel365/infra
# Les variables, la sortie et les valeurs de l'environnement dev
cat variables.tf outputs.tf formation.tfvars
# Les entrées, puis les sorties du module réseau
cat modules/vpc/variables.tf modules/vpc/outputs.tf
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelles **entrées** le module `vpc` attend-il (ses blocs `variable`) ? Quelles **sorties** rend-il (ses blocs `output`) ?

</div>

### Étape 2 : Écrire `main.tf`

**À faire :** ouvrez `main.tf` (`micro main.tf`), remplacez tout son contenu par ce bloc, enregistrez et quittez.

```hcl
provider "aws" {
  region = var.region

  default_tags { # étiquettes posées sur TOUTES les ressources
    tags = {
      projet        = "padel365" # le nom du projet
      environnement = var.env    # la variable env : dev, recette ou prod
      centre_cout   = "CC-1042"  # le centre de coût qui paie
      gere_par      = "opentofu" # qui a créé la ressource
    }
  }
}

module "reseau" {
  source     = "./modules/vpc"       # le dossier du module
  nom        = "padel365-${var.env}" # entrée nom : padel365-dev
  cidr       = "10.20.0.0/16"        # entrée cidr : la plage d'adresses du réseau
  cidr_admin = var.cidr_admin        # entrée cidr_admin : la seule adresse autorisée en SSH
}

# L'image Ubuntu existe déjà chez AWS : on la LIT (data), on ne la crée pas
data "aws_ami" "ubuntu" {
  most_recent = true             # s'il y en a plusieurs : la plus récente
  owners      = ["099720109477"] # publiée par ce compte AWS : Canonical, l'éditeur d'Ubuntu

  filter {                                                                   # ne garder que les images…
    name   = "name"                                                          # … dont le nom…
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"] # … correspond à ce motif
  }
}

# La paire de clés SSH n'existe pas encore : on la CRÉE (resource)
resource "aws_key_pair" "formation" {
  key_name   = "padel365-${var.env}" # son nom dans AWS : padel365-dev
  public_key = var.cle_ssh_publique  # la clé publique, fournie par preparer.sh
}

resource "aws_instance" "node" {
  count                  = var.nb_nodes                      # le nombre de machines : la variable nb_nodes
  ami                    = data.aws_ami.ubuntu.id            # l'image Ubuntu lue plus haut
  instance_type          = var.instance_type                 # la variable instance_type
  subnet_id              = module.reseau.subnet_id           # le sous-réseau, sortie du module
  vpc_security_group_ids = [module.reseau.security_group_id] # le pare-feu du module (une liste : crochets)
  key_name               = aws_key_pair.formation.key_name   # le nom de la paire de clés ci-dessus

  root_block_device {  # le disque de la machine
    volume_size = 20   # 20 Go
    encrypted   = true # chiffré
  }

  tags = {
    Name = "padel365-${var.env}-${count.index + 1}" # padel365-dev-1, padel365-dev-2
  }
}
```

| Bloc | Ce qu'il fait |
| :--- | :--- |
| `provider "aws"` et `default_tags` | parle à AWS dans la région choisie, et pose les quatre **étiquettes** (`projet`, `environnement`, `centre_cout`, `gere_par`) sur **toutes** les ressources créées : la facture AWS pourra être triée par projet et par centre de coût |
| `module "reseau"` | **réutilise** le module `vpc` : on lui donne ses entrées (`nom`, `cidr`, `cidr_admin`), il crée le réseau, le sous-réseau et le pare-feu |
| `data "aws_ami" "ubuntu"` | **lit** une image existante : la plus récente des Ubuntu 24.04 publiées par Canonical (`owners`) ; on ne la crée pas |
| `resource "aws_key_pair" "formation"` | **crée** une paire de clés dans AWS, avec votre clé publique : la clé privée reste sur `bootstrap` |
| `resource "aws_instance" "node"` | **crée** les machines : `count = var.nb_nodes` en fait deux, numérotées 0 et 1, d'où le `+ 1` dans le nom (`padel365-dev-1`, `padel365-dev-2`) |

**En résumé :** `main.tf` décrit l'infrastructure voulue ; chaque bloc en lit un autre par une **référence** (`var.…`, `data.…`, `module.…`, `aws_key_pair.…`), et OpenTofu en déduit l'ordre de création : le réseau et la clé avant les machines.

---

## Exercice 2 : Planifier et appliquer

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* `plan` montre ce qui va être fait, sans rien toucher ; `apply` le fait.

</div>

### Étape 1 : Préparer le terminal

Trois valeurs ne vont jamais dans Git : votre clé SSH, l'adresse autorisée à se connecter aux machines, et la passphrase qui chiffre l'état. Le script fourni `preparer.sh` les prépare pour vous.

**À faire :** chargez le script dans votre terminal.

**Terminal `bootstrap`**

```bash
# Dans le dossier OpenTofu
cd ~/padel365/infra
# Charge les valeurs personnelles dans ce terminal
source preparer.sh
```

Résultat attendu : `Prêt : clé SSH, passphrase et adresse autorisée (…/32).`

| Le script… | Pourquoi |
| :--- | :--- |
| crée la paire de clés `~/.ssh/padel365`, si elle n'existe pas | la clé publique sera déposée sur les machines |
| crée une passphrase dans `~/.padel365-passphrase`, lisible par vous seul | elle chiffre l'**état** d'OpenTofu, qui contient des informations sensibles |
| exporte `TF_VAR_cle_ssh_publique`, `TF_VAR_cidr_admin` et `TF_VAR_passphrase_etat` | OpenTofu lit chaque variable `TF_VAR_nom` comme la variable `nom` |
| exporte `ANSIBLE_PRIVATE_KEY_FILE` | Ansible se connectera aux machines avec votre clé privée |
| crée `backend_override.tf` | l'état reste sur `bootstrap`, au lieu du GitLab partagé de l'équipe |

**En résumé :** `source preparer.sh` donne à OpenTofu et à Ansible tout ce qui est personnel ou secret, sans rien écrire dans Git. **Nouveau terminal :** refaites `cd ~/padel365/infra` puis `source preparer.sh`.

### Étape 2 : De l'initialisation à l'application

**À faire :** lancez ces commandes, une par une, dans l'ordre. Lisez ce que chacune affiche avant de passer à la suivante.

**Terminal `bootstrap`**

```bash
# Met le code en forme (affiche les fichiers réalignés, ou rien)
tofu fmt
# Initialise le dossier : télécharge le provider AWS
tofu init
# Vérifie le code, sans contacter AWS
tofu validate
# Calcule le plan avec les valeurs de dev, et l'enregistre dans plan.tfplan
tofu plan -var-file=formation.tfvars -out=plan.tfplan
# Applique CE plan, exactement
tofu apply plan.tfplan
# Affiche la sortie : les IP de vos machines
tofu output
```

<details class="tip" markdown>
<summary><strong>Indice : lire une erreur</strong></summary>

* `Reference to undeclared resource` ou `Unsupported attribute` : `main.tf` mal recopié ; comparez avec l'annexe.
* `No value for required variable` : `source preparer.sh` n'a pas été lancé dans ce terminal.

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Vos IP et identifiants sont différents.

![Terminal bootstrap : fmt, init, validate, puis le plan : 9 ressources à créer, IP connues après l'application](img/atelier05-init-plan.png)

![Terminal bootstrap : apply du plan enregistré, 9 ressources créées, puis la sortie ips](img/atelier05-apply.png)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Combien de ressources le plan crée-t-il (dernière ligne, `Plan: … to add`) ? Combien viennent du module (les lignes qui commencent par `# module.reseau`) ?
2. Quelle différence entre `tofu plan` et `tofu apply` ?

</div>

### Étape 3 : Voir le résultat dans AWS

**À faire :** listez les machines du compte : vos deux machines `padel365-dev-1` et `padel365-dev-2` sont apparues, à côté de celles qui existaient déjà.

**Terminal `bootstrap`**

```bash
# Liste les machines du compte, par leur nom
aws ec2 describe-tags --region us-east-1 --filters Name=key,Values=Name Name=resource-type,Values=instance --output table
```

Si vous avez déjà fait un essai, ses machines détruites restent listées environ une heure, avec les mêmes noms.

**À faire :** ouvrez la **console web AWS** (bouton **AWS** du Learner Lab, puis **EC2** → **Instances**, région `us-east-1`), tapez `padel365` dans la zone de filtre, cochez une machine, puis ouvrez l'onglet **Balises**.

![Console AWS, onglet Balises de padel365-dev-2 : environnement dev, Name padel365-dev-2, projet padel365, centre_cout CC-1042, gere_par opentofu, encadrés en rouge](img/atelier05-console-etiquettes.png)

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Vous n'avez pas écrit `centre_cout` dans le bloc `aws_instance`. D'où vient cette étiquette ?

</div>

---

## Exercice 3 : Écrire le playbook Ansible

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un playbook décrit un **état voulu** : Ansible met chaque machine en conformité.
* Ansible **configure** les machines qu'OpenTofu a **créées**.

</div>

### Étape 1 : L'inventaire

L'**inventaire** est la liste des machines sur lesquelles Ansible agit, rangées en groupes. Les IP de vos machines sont déjà connues d'OpenTofu (sa sortie `ips`) : on construit l'inventaire à partir d'elle.

**À faire :** créez l'inventaire, puis testez la connexion à toutes les machines du groupe.

**Terminal `bootstrap`**

```bash
# Dossier Ansible
cd ~/padel365/ansible
# Écrit l'inventaire : le groupe [nodes], puis une IP par ligne, lues dans la sortie d'OpenTofu
{ echo "[nodes]"; tofu -chdir=../infra output -json ips | jq -r '.[]'; } > inventaire
# Affiche l'inventaire obtenu
cat inventaire
# Le module ping sur toutes les machines du groupe nodes
ansible nodes -m ping
```

Résultat attendu : `[nodes]` puis vos deux IP ; puis `SUCCESS` et `"ping": "pong"` pour chaque machine.

<details class="tip" markdown>
<summary><strong>Indice : UNREACHABLE, ou inventaire vide</strong></summary>

* Machine qui démarre : attendez une minute.
* Nouveau terminal : `cd ~/padel365/infra && source preparer.sh`, puis revenez dans `~/padel365/ansible`.
* Après un redémarrage du Learner Lab, les machines ont de **nouvelles IP publiques** : `tofu -chdir=../infra apply -refresh-only -var-file=formation.tfvars` met la sortie `ips` à jour sans rien modifier dans AWS ; recréez ensuite l'inventaire.

</details>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Terminal bootstrap : inventaire généré depuis la sortie OpenTofu, puis ping des deux machines : SUCCESS et pong](img/atelier05-inventaire-ping.png)

</details>

### Étape 2 : Les paquets et le compte

**À faire :** déposez d'abord votre clé publique là où le playbook la cherchera.

**Terminal `bootstrap`**

```bash
# Votre clé publique, à votre prénom
cp ~/.ssh/padel365.pub cles/<prenom>.pub
```

**À faire :** ouvrez `socle.yml` (`micro socle.yml`) et remplacez tout son contenu par ce playbook, en remplaçant `<prenom>` par votre prénom.

```yaml
- name: Socle des machines Padel365
  hosts: nodes                     # le groupe de votre inventaire
  become: true                     # avec les droits administrateur (sudo)
  vars:
    admin: <prenom>                # votre prénom

  tasks:
    - name: Paquets de base
      ansible.builtin.apt:
        name: [curl, chrony, fail2ban]
        state: present             # présents
        update_cache: true         # met à jour la liste des paquets…
        cache_valid_time: 3600     # … si elle a plus d'une heure
        lock_timeout: 300          # attend 5 min si apt est déjà occupé

    - name: Compte administrateur
      ansible.builtin.user:
        name: "{{ admin }}"        # la variable admin
        groups: sudo               # le groupe des administrateurs Ubuntu
        append: true               # sans perdre ses autres groupes
        shell: /bin/bash

    - name: Clé SSH de l'administrateur
      ansible.posix.authorized_key:
        user: "{{ admin }}"
        key: "{{ lookup('file', 'cles/' + admin + '.pub') }}"   # lit votre fichier cles/<prenom>.pub
```

| Tâche | Module | État voulu |
| :--- | :--- | :--- |
| Paquets de base | `ansible.builtin.apt` | `curl`, `chrony` et `fail2ban` sont installés (`present`) |
| Compte administrateur | `ansible.builtin.user` | le compte `<prenom>` existe et appartient au groupe `sudo` |
| Clé SSH de l'administrateur | `ansible.posix.authorized_key` | votre clé publique autorise la connexion à ce compte |

**En résumé :** le playbook décrit l'état voulu de chaque machine (paquets, compte, clé), et Ansible le met en place sur tout le groupe `nodes`.

**À faire :** vérifiez la syntaxe, puis appliquez le playbook.

**Terminal `bootstrap`**

```bash
# Vérifie la syntaxe, sans se connecter aux machines
ansible-playbook socle.yml --syntax-check
# Applique le playbook sur les machines du groupe
ansible-playbook socle.yml
```

<details class="tip" markdown>
<summary><strong>Indice : erreur du playbook</strong></summary>

* `mapping values are not allowed` ou `did not find expected key` : indentation YAML (deux espaces par niveau, jamais de tabulation).
* `could not locate file in lookup: cles/….pub` : la commande `cp` est oubliée, ou le prénom diffère entre `admin:` et le nom du fichier.

</details>

### Étape 3 : Vérifier le résultat

**À faire :** connectez-vous à une machine avec **votre** compte, créé par Ansible.

**Terminal `bootstrap`**

```bash
# Connexion avec votre compte (une IP de votre inventaire)
ssh -i ~/.ssh/padel365 <prenom>@<IP>
# Vos groupes : sudo doit y figurer
id
# Revient sur bootstrap
exit
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

À l'application du playbook, les trois tâches sont `changed` (en jaune) sur chaque machine : Ansible a installé les paquets, créé le compte et déposé la clé. La connexion avec votre compte réussit, et `id` affiche le groupe `sudo`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Dans le résumé final (`PLAY RECAP`), combien de tâches sont `changed` sur chaque machine ? Que signifie `changed` ?

</div>

---

## Exercice 4 : Détruire

**À faire :** supprimez tout ce que vous avez créé, puis vérifiez que l'état est vide.

**Terminal `bootstrap`**

```bash
# Dossier OpenTofu, puis les valeurs personnelles (nouveau terminal ?)
cd ~/padel365/infra
source preparer.sh
# Détruit tout ce que l'état connaît : répondez yes
tofu destroy -var-file=formation.tfvars
# Liste les ressources de l'état : rien ne doit s'afficher
tofu state list
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Comment OpenTofu sait-il quoi détruire, sans toucher à `bootstrap` ni au cluster ?

</div>

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

`tofu state list` n'affiche plus rien : l'état est vide.

![Terminal bootstrap : destroy, 9 ressources détruites, puis tofu state list qui n'affiche plus rien](img/atelier05-destroy.png)

</details>

---

## À retenir

* OpenTofu **crée** l'infrastructure (`resource`), **lit** ce qui existe déjà (`data`), et **réutilise** modules et variables par simple référence.
* `plan` montre l'écart entre le code, l'**état** et la réalité, sans rien toucher ; `apply` applique cet écart.
* Ce qui est personnel ou secret (clé, adresse, passphrase de l'état) ne va jamais dans Git : on le fournit à l'exécution (`TF_VAR_…`).
* Les **étiquettes** posées une fois dans le provider (`default_tags`) attribuent chaque coût à un projet et un centre de coût.
* Ansible **configure** ce qu'OpenTofu a créé : un playbook décrit un état voulu (paquets, comptes, clés) et l'applique à tout un groupe de machines.

L'infrastructure se crée et se configure désormais en quelques commandes rejouables. Reste un geste manuel : déployer chaque nouvelle version de l'application (`helm upgrade`), sans trace de qui a déployé quoi. L'Atelier 06 le confie à **Argo CD**.

---

## Critères de Validation (Checklist)

- [ ] `tofu validate` répond `Success` avec votre `main.tf`.
- [ ] `tofu apply plan.tfplan` a créé vos deux machines `padel365-dev-1` et `padel365-dev-2`.
- [ ] Vos machines portent `centre_cout` = `CC-1042`.
- [ ] `ansible-playbook socle.yml` se termine sans `failed` sur les deux machines.
- [ ] Vous vous connectez en SSH avec votre compte, créé par Ansible.
- [ ] `tofu state list` n'affiche plus rien à la fin.

---

## Annexe : les deux fichiers écrits

Pour comparer avec les vôtres si une commande échoue. Les autres fichiers (`versions.tf`, `variables.tf`, `outputs.tf`, `formation.tfvars`, `preparer.sh`, le module `modules/vpc/`) sont fournis par la branche de départ.

**`infra/main.tf`**

```hcl
provider "aws" {
  region = var.region

  default_tags { # étiquettes posées sur TOUTES les ressources
    tags = {
      projet        = "padel365" # le nom du projet
      environnement = var.env    # la variable env : dev, recette ou prod
      centre_cout   = "CC-1042"  # le centre de coût qui paie
      gere_par      = "opentofu" # qui a créé la ressource
    }
  }
}

module "reseau" {
  source     = "./modules/vpc"       # le dossier du module
  nom        = "padel365-${var.env}" # entrée nom : padel365-dev
  cidr       = "10.20.0.0/16"        # entrée cidr : la plage d'adresses du réseau
  cidr_admin = var.cidr_admin        # entrée cidr_admin : la seule adresse autorisée en SSH
}

# L'image Ubuntu existe déjà chez AWS : on la LIT (data), on ne la crée pas
data "aws_ami" "ubuntu" {
  most_recent = true             # s'il y en a plusieurs : la plus récente
  owners      = ["099720109477"] # publiée par ce compte AWS : Canonical, l'éditeur d'Ubuntu

  filter {                                                                   # ne garder que les images…
    name   = "name"                                                          # … dont le nom…
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"] # … correspond à ce motif
  }
}

# La paire de clés SSH n'existe pas encore : on la CRÉE (resource)
resource "aws_key_pair" "formation" {
  key_name   = "padel365-${var.env}" # son nom dans AWS : padel365-dev
  public_key = var.cle_ssh_publique  # la clé publique, fournie par preparer.sh
}

resource "aws_instance" "node" {
  count                  = var.nb_nodes                      # le nombre de machines : la variable nb_nodes
  ami                    = data.aws_ami.ubuntu.id            # l'image Ubuntu lue plus haut
  instance_type          = var.instance_type                 # la variable instance_type
  subnet_id              = module.reseau.subnet_id           # le sous-réseau, sortie du module
  vpc_security_group_ids = [module.reseau.security_group_id] # le pare-feu du module (une liste : crochets)
  key_name               = aws_key_pair.formation.key_name   # le nom de la paire de clés ci-dessus

  root_block_device {  # le disque de la machine
    volume_size = 20   # 20 Go
    encrypted   = true # chiffré
  }

  tags = {
    Name = "padel365-${var.env}-${count.index + 1}" # padel365-dev-1, padel365-dev-2
  }
}
```

**`ansible/socle.yml`** (remplacez `<prenom>` par votre prénom)

```yaml
- name: Socle des machines Padel365
  hosts: nodes                     # le groupe de votre inventaire
  become: true                     # avec les droits administrateur (sudo)
  vars:
    admin: <prenom>                # votre prénom

  tasks:
    - name: Paquets de base
      ansible.builtin.apt:
        name: [curl, chrony, fail2ban]
        state: present             # présents
        update_cache: true         # met à jour la liste des paquets…
        cache_valid_time: 3600     # … si elle a plus d'une heure
        lock_timeout: 300          # attend 5 min si apt est déjà occupé

    - name: Compte administrateur
      ansible.builtin.user:
        name: "{{ admin }}"        # la variable admin
        groups: sudo               # le groupe des administrateurs Ubuntu
        append: true               # sans perdre ses autres groupes
        shell: /bin/bash

    - name: Clé SSH de l'administrateur
      ansible.posix.authorized_key:
        user: "{{ admin }}"
        key: "{{ lookup('file', 'cles/' + admin + '.pub') }}"   # lit votre fichier cles/<prenom>.pub
```
