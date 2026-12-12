# Atelier 10, exercice 3 : à copier dans terraform/ avec main.tf.
# Terraform lit ensemble tous les fichiers .tf d'un même dossier.

variable "ip_admin" {
  description = "Adresse IP publique de l'equipe, en notation CIDR"
  type        = string
  default     = "203.0.113.10/32" # adresse de documentation : mettez la votre
}

resource "aws_kms_key" "sauvegardes" {
  description         = "Cle de chiffrement des sauvegardes du Campus"
  enable_key_rotation = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "sauvegardes" {
  bucket = aws_s3_bucket.sauvegardes.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.sauvegardes.arn
    }
  }
}

resource "aws_s3_bucket_versioning" "sauvegardes" {
  bucket = aws_s3_bucket.sauvegardes.id

  versioning_configuration {
    status = "Enabled"
  }
}
