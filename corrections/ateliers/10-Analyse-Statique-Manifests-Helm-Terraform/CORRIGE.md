# Corrigé — Atelier 10 : Analyse statique des manifests, du chart Helm et du Terraform

> **Confidentiel formateur.** Ne pas diffuser avant la fin de l'atelier, ne jamais y renvoyer depuis l'énoncé.

## Déroulé conseillé (60 min)

| Temps | Séquence | À surveiller |
| :---: | :--- | :--- |
| 0–3 | Étape 0 | faire lancer un premier `trivy config` pendant l'introduction : il télécharge ses règles |
| 3–17 | Exercice 1 | ne pas commenter toutes les règles Checkov ; le tableau suffit |
| 17–36 | Exercice 2 | le cœur de l'atelier. Faire s'arrêter sur le **code retour 0** de l'étape 3 |
| 36–54 | Exercice 3 | Terraform à 0 : lire l'encadré à voix haute, 5 min |
| 54–60 | Exercice 4 | discussion ; la pratique est à l'atelier 12 |

**En retard ?** Sautez l'application du backend durci (fin de l'exercice 1), puis faites l'étape 4 de l'exercice 3 en démonstration. Ne sautez pas l'exercice 2, étape 3.

## Exercice 1

**Étape 3**
1. Bloquer : **Trivy** avec `--severity HIGH,CRITICAL --exit-code 1` (il trie par gravité), ou Checkov limité à une liste `--check`. Former : **kubesec** (note et conseils chiffrés) ou Checkov (un lien d'explication par règle). Bloquer sur les 57 échecs Checkov dès le premier jour conduirait l'équipe à désactiver l'outil.
2. **Non**, ni l'un ni l'autre n'apparaît. Les outils jugent la forme de chaque objet ; ils ne savent pas que 5432 est une base de données, ni que ce texte est un mot de passe.

## Exercice 2

**Étape 4 : solution des trous**

| Emplacement | Valeur |
| :--- | :--- |
| `runAsNonRoot` / `runAsUser` / `runAsGroup` | `true` / `10001` / `10001` |
| `seccompProfile.type` | `RuntimeDefault` |
| `allowPrivilegeEscalation` / `readOnlyRootFilesystem` / `drop` | `false` / `true` / `"ALL"` |
| `automountServiceAccountToken` | `false` |
| niveau pod | `.Values.backend.podSecurityContext` |
| niveau conteneur | `.Values.backend.securityContext`, `nindent 12` |
| `mountPath` | `/tmp` |

Fichiers complets : `ANNEXE-chart-corrige.md`, dans le dossier de l'atelier.

**Étape 5**
1. Les fichiers de `templates/` ne sont pas du YAML valide (`{{ … }}`), et le résultat dépend des valeurs. On scanne ce que le cluster recevra, avec le `values.yaml` de **l'environnement visé**.
2. Dans une variable de dépôt ou de déploiement **Secured**, transmise par `--set-string database.credentials.password="$DB_PASSWORD"`. Limite à signaler : Helm garde les valeurs dans un Secret de release du namespace. Mieux : un Secret créé hors du chart, que le chart ne fait que référencer.
3. Que quelque chose a vraiment été scanné : `num=` différent de 0 dans les messages de Trivy, ou un nombre de tests supérieur à 0. Ou mieux : scanner le rendu, car `helm template` échoue alors franchement.

**Pour aller plus loin (frontend et PostgreSQL).** Frontend : UID/GID 101, mêmes interdictions, `emptyDir` sur `/tmp`. PostgreSQL : UID/GID 70, `fsGroup: 70`, `emptyDir` sur `/tmp` et `/var/run/postgresql`.

## Exercice 3

**Étape 2**
1. **Un seul** : `main.tf:41`, donc SSH. Checkov non plus ne cite que le port 22 (`CKV_AWS_24`).
2. **6443** (API server) et **10250** (kubelet) ne sont signalés par aucun des deux outils, alors qu'ils sont au moins aussi graves : l'API server commande tout le cluster, et le kubelet permet d'exécuter des commandes dans les pods s'il est mal protégé. Ces règles visent les ports d'administration classiques (SSH, RDP). C'est **la** leçon de l'exercice : l'outil ne connaît pas votre métier.
3. Non. La sortie libre facilite l'exfiltration, mais le bucket public et les ports ouverts sont exploitables tout de suite, par n'importe qui. La gravité de l'outil est un point de départ, pas un ordre de travail.

**Étape 3 : `main.tf` corrigé** (y compris l'exception de l'étape 4). Le fichier `complements.tf` fourni y est ajouté tel quel.

```hcl
# CORRIGÉ — atelier 10
# ---------------------------------------------------------------------------
# Infrastructure AWS du Campus Summer Portal, telle que l'équipe l'a écrite en
# suivant des tutoriels : la machine EC2 qui porte k3s, son pare-feu, son rôle
# IAM et le bucket S3 des sauvegardes de la base.
#
# NE PAS APPLIQUER : ce fichier sert uniquement à être lu, puis scanné.
# ---------------------------------------------------------------------------

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }
}

provider "aws" {
  region = "eu-west-3" # Paris
}

variable "ami_ubuntu" {
  description = "Image Ubuntu 24.04 LTS de la region (valeur factice)"
  type        = string
  default     = "ami-0123456789abcdef0"
}

# --- 1. Le pare-feu de la machine ------------------------------------------
resource "aws_security_group" "k3s" {
  name        = "campus-k3s"
  description = "Acces a la machine k3s du Campus"

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ip_admin]
  }

  egress {
    description = "Sortie vers Internet"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    # Exception : k3s tire ses images et ses correctifs depuis Internet. Revue le 30/06/2027.
    #trivy:ignore:AVD-AWS-0104
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- 2. Le rôle IAM de la machine : elle écrit les sauvegardes dans S3 ------
resource "aws_iam_role" "k3s" {
  name = "campus-k3s"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "sauvegardes" {
  name = "campus-sauvegardes"
  role = aws_iam_role.k3s.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
      Resource = [
        "arn:aws:s3:::horizon-campus-sauvegardes-exemple",
        "arn:aws:s3:::horizon-campus-sauvegardes-exemple/campus/backup.sql.gz",
      ]
    }]
  })
}

resource "aws_iam_instance_profile" "k3s" {
  name = "campus-k3s"
  role = aws_iam_role.k3s.name
}

# --- 3. La machine qui porte k3s -------------------------------------------
resource "aws_instance" "k3s" {
  ami                         = var.ami_ubuntu
  instance_type               = "t3.large"
  vpc_security_group_ids      = [aws_security_group.k3s.id]
  iam_instance_profile        = aws_iam_instance_profile.k3s.name
  associate_public_ip_address = true

  root_block_device {
    volume_size = 50
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 obligatoire
    http_put_response_hop_limit = 1          # la réponse n'atteint pas le réseau des pods
  }

  tags = {
    Name = "campus-k3s"
  }
}

# --- 4. Le bucket des sauvegardes PostgreSQL -------------------------------
resource "aws_s3_bucket" "sauvegardes" {
  bucket = "horizon-campus-sauvegardes-exemple"
}

resource "aws_s3_bucket_public_access_block" "sauvegardes" {
  bucket                  = aws_s3_bucket.sauvegardes.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
```

**Résultat vérifié** (Trivy 0.58.1, Checkov 3.4.0) : plus aucun problème `HIGH` ni `CRITICAL` selon Trivy. Checkov garde 9 échecs : `CKV_AWS_382` (sortie libre), `CKV_AWS_126` et `CKV_AWS_135` (supervision et performance EC2), `CKV_AWS_88` (IP publique), `CKV_AWS_18`, `CKV_AWS_144`, `CKV2_AWS_61`, `CKV2_AWS_62` (journal, réplication, cycle de vie et notifications du bucket), `CKV2_AWS_64` (politique de la clé KMS). Bon sujet de discussion : lesquels corriger, lesquels justifier ?

Exemple d'exception Checkov, à l'intérieur du bloc `resource "aws_instance" "k3s"` :

```hcl
  #checkov:skip=CKV_AWS_88:Serveur unique administré en SSH ; port 22 limité à ip_admin
```

**Précision honnête sur S3 :** depuis 2023, AWS chiffre par défaut tout nouveau bucket (SSE-S3). La règle reste utile : elle rend le choix explicite et réclame une clé que vous maîtrisez.

## Exercice 4

1. **Oui** : `campus-frontend` et `campus-postgres` ont encore chacun 3 problèmes `HIGH`.
2. Il est **vert** en toutes circonstances. Il ne protège plus rien : il produit un rapport que personne ne lira.
3. **Non.** Seul un contrôleur d'admission (Pod Security Admission, Gatekeeper : ateliers 07 et 08) l'arrête, à l'entrée du cluster. D'où l'idée de n'accorder le droit de déployer qu'au pipeline.

## Pièges fréquents

* **`ERROR [rego]`** au lancement de Trivy : règles plus récentes que Trivy 0.58.1. Sans effet. Sans accès Internet, Trivy utilise ses règles intégrées.
* Les **totaux Checkov** de l'énoncé ont été relevés avec la version 3.4.0 ; avec la 3.2.x de l'atelier 00, ils peuvent varier de quelques unités. Relevez-les sur `lab` avant la session.
* **`yq -i`** réécrit `values.yaml` : il peut retirer des lignes vides, sans changer les valeurs.
* **Bloc collé au mauvais endroit** dans `backend.yaml` : le fichier contient un ConfigMap, un Deployment et un Service. Viser le `spec:` juste sous les `labels:` du pod.
* **`less`** : `q` pour quitter, certains l'oublient.
* Le Campus de départ met une à deux minutes à démarrer ; le backend redémarre une ou deux fois en attendant PostgreSQL. C'est normal.
