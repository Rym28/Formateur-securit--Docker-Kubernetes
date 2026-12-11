# VOLONTAIREMENT NON SÉCURISÉ — démonstration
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
    cidr_blocks = ["0.0.0.0/0"] # « pour pouvoir se connecter de partout »
  }

  ingress {
    description = "API Kubernetes"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # « pour lancer kubectl depuis nos PC »
  }

  ingress {
    description = "Kubelet"
    from_port   = 10250
    to_port     = 10250
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # « c'était dans le tutoriel »
  }

  egress {
    description = "Sortie vers Internet"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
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
    encrypted   = false
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "optional" # IMDSv1 encore accepté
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
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_acl" "sauvegardes" {
  bucket = aws_s3_bucket.sauvegardes.id
  acl    = "public-read" # « pour que le prestataire récupère les dumps »
}
