#!/usr/bin/env bash
# ==============================================================================
# Pilote l'usine partagée (formateur) : usine-gitlab et usine-ci.
# À lancer dans AWS CloudShell, dans le Learner Lab du FORMATEUR.
#   bash usine.sh demarrer   démarre les 2 instances et attend les 4 services
#   bash usine.sh arreter    arrête les 2 instances (données et adresses conservées)
#   bash usine.sh etat       état des instances et des services
# Les adresses IP sont fixes (Elastic IP) : elles survivent aux arrêts.
# ==============================================================================
set -euo pipefail
export AWS_DEFAULT_REGION="${USINE_REGION:-us-east-1}" AWS_PAGER=""
FILTRE="Name=tag:Name,Values=usine-gitlab,usine-ci"

instances() { # $1 : états recherchés
  aws ec2 describe-instances --filters "$FILTRE" "Name=instance-state-name,Values=$1" \
    --query 'Reservations[].Instances[].InstanceId' --output text | tr -d '\r'
}
ip_fixe() {
  aws ec2 describe-addresses --filters "Name=tag:Name,Values=$1" \
    --query 'Addresses[0].PublicIp' --output text | tr -d '\r'
}
adresses() {
  local g c
  g=$(ip_fixe usine-gitlab) c=$(ip_fixe usine-ci)
  if [ "$g" = None ] || [ "$c" = None ]; then
    echo "Adresses fixes introuvables : l'usine n'existe pas dans ce compte." >&2; exit 1
  fi
  g=${g//./-} c=${c//./-}
  URLS=("https://gitlab.$g.sslip.io/users/sign_in" "https://registry.$g.sslip.io/v2/"
        "https://jenkins.$c.sslip.io/login" "https://sonar.$c.sslip.io/api/system/status")
}
services() { # renvoie 0 si les 4 services répondent
  local u code ok=0
  for u in "${URLS[@]}"; do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 "$u" || true)
    echo "  $code  $u"
    if [ "$code" = 200 ] || [ "$code" = 401 ]; then ok=$((ok + 1)); fi
  done
  [ "$ok" -eq 4 ]
}

if ! aws sts get-caller-identity >/dev/null 2>&1; then
  echo "AWS refuse les identifiants : relancez Start Lab, puis rouvrez CloudShell." >&2; exit 1
fi
adresses
case "${1:-}" in
  demarrer)
    ids=$(instances stopping)
    if [ -n "$ids" ]; then echo "Arrêt en cours, attente…"; aws ec2 wait instance-stopped --instance-ids $ids; fi
    ids=$(instances stopped)
    if [ -n "$ids" ]; then aws ec2 start-instances --instance-ids $ids >/dev/null; fi
    ids=$(instances pending,running)
    if [ "$(wc -w <<<"$ids")" -ne 2 ]; then echo "Il manque une instance de l'usine." >&2; exit 1; fi
    aws ec2 wait instance-running --instance-ids $ids
    echo "Instances démarrées, attente des services…"
    for _ in $(seq 1 60); do
      if resultat=$(services); then echo "$resultat"; echo "==> Usine prête."; exit 0; fi
      sleep 10
    done
    echo "$resultat"; echo "Un service ne répond pas : voir « Dépannage »." >&2; exit 1 ;;
  arreter)
    ids=$(instances pending,running)
    if [ -z "$ids" ]; then echo "L'usine est déjà arrêtée."; exit 0; fi
    aws ec2 stop-instances --instance-ids $ids >/dev/null
    aws ec2 wait instance-stopped --instance-ids $ids
    echo "==> Usine arrêtée (données et adresses conservées)." ;;
  etat)
    aws ec2 describe-instances --filters "$FILTRE" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
      --query 'Reservations[].Instances[].[Tags[?Key==`Name`]|[0].Value,State.Name,PublicIpAddress]' --output text
    if services; then echo "==> Usine prête."; else echo "==> Usine indisponible."; fi ;;
  *) echo "usage : bash usine.sh demarrer|arreter|etat" >&2; exit 2 ;;
esac
