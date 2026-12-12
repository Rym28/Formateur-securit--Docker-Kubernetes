#!/usr/bin/env bash
# ==============================================================================
# Atelier 00 — Créer SA machine de lab dans le cloud, depuis AWS CloudShell
# Formation Dawan « Sécuriser Docker et Kubernetes » (CYB102776-F)
#
# Une machine par stagiaire : EC2 Ubuntu 24.04 nommée « lab », un cluster k3s à un
# nœud et tous les outils de la formation (installés par installer-lab.sh).
#
#   curl -fsSL <adresse brute de ce fichier> | bash
#
# La MÊME commande sert le matin : si la machine existe, elle est redémarrée.
#
# Options (après « | bash -s -- ») :
#   --ssh-restreint     n'autorise SSH QUE depuis CloudShell (et --ip-pc) au lieu de toute adresse
#   --ip-pc <adresse>   avec --ssh-restreint : autorise aussi le PC du stagiaire
#   --nom <prenom>      si plusieurs stagiaires partagent UN compte AWS : machine « lab-<prenom> »
#   --type <type>       type d'instance (défaut : t3.large, le maximum du Learner Lab)
#   --region <région>   us-east-1 (défaut) ou us-west-2
#   --ouvrir-grafana    atelier 11 : ouvre le port 30300 (Grafana) le temps de l'exercice
#   --fermer-grafana    atelier 11 : referme le port 30300
#   --ouvrir-campus     atelier 02 : ouvre le port 8080 (kubectl port-forward du Campus) le temps de l'exercice
#   --fermer-campus     atelier 02 : referme le port 8080
#   --stop              le soir : arrête la machine (rien n'est perdu)
#   --destroy           fin de formation : supprime tout, définitivement
#
# Seul le port 22 est ouvert. Par défaut à toute adresse, pour que le PC du stagiaire se
# connecte même quand son adresse change : la connexion exige la clé SSH (mot de passe et
# root refusés). --ssh-restreint le limite à CloudShell (et --ip-pc).
# La machine ne reçoit AUCUN rôle IAM : compromise, elle ne donne aucun droit AWS.
# ==============================================================================
set -euo pipefail

# Dépôt de la formation, cloné sur la machine. Dépôt stagiaire public.
REPO_URL="${FORMATION_REPO:-https://github.com/Rym28/-Dawan-Formation-S-curit-Docker-Et-Kubernetes.git}"
# Ce script, en brut : copié dans CloudShell (~/lancer-lab.sh) pour les commandes du soir et du matin
SCRIPT_URL="${FORMATION_SCRIPT:-https://raw.githubusercontent.com/Rym28/-Dawan-Formation-S-curit-Docker-Et-Kubernetes/main/ateliers/00-Environnement-k3s/scripts/lancer-lab.sh}"

REGION="us-east-1"; TYPE="t3.large"; DISQUE=50
ACTION="lancer"; NOM=""; IP_PC=""; SSH_OUVERT=1
PROJET="Securite-Docker-Kubernetes"
JOURNAL="/var/log/installer-lab.log"

printf_err() { printf '\n\033[31mERREUR : %s\033[0m\n' "$1" >&2; }
die()   { printf_err "$1"; exit 1; }
etape() { printf '\n\033[36m==> [%s/5] %s\033[0m\n' "$1" "$2"; }
ok()    { printf '    \033[32m%s\033[0m\n' "$1"; }

# Tout le script est dans une fonction : avec « curl | bash », rien ne s'exécute
# tant que le téléchargement n'est pas complet.
main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --ip-pc)      IP_PC="${2:-}"; shift ;;
      --nom)        NOM="${2:-}"; shift ;;
      --type)       TYPE="${2:-}"; shift ;;
      --region)     REGION="${2:-}"; shift ;;
      --ssh-ouvert) SSH_OUVERT=1 ;;      # comportement par défaut (gardé pour compatibilité)
      --ssh-restreint) SSH_OUVERT=0 ;;
      --stop)       ACTION="arreter" ;;
      --destroy)    ACTION="detruire" ;;
      --ouvrir-grafana) ACTION="ouvrir_grafana" ;;
      --fermer-grafana) ACTION="fermer_grafana" ;;
      --ouvrir-campus)  ACTION="ouvrir_campus" ;;
      --fermer-campus)  ACTION="fermer_campus" ;;
      *) die "option inconnue : $1 (voir l'en-tête du script)" ;;
    esac
    shift || die "il manque une valeur à la dernière option."
  done
  case "$REGION" in us-east-1 | us-west-2) ;; *) die "région refusée par le Learner Lab : ${REGION}" ;; esac
  [[ "$NOM" =~ ^[a-z0-9-]{0,20}$ ]] || die "--nom : lettres minuscules, chiffres et tirets seulement."
  [[ -z "$IP_PC" || "$IP_PC" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "--ip-pc attend une adresse IPv4 : « ${IP_PC} » n'en est pas une."
  export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""
  MACHINE="lab${NOM:+-$NOM}"; GROUPE="${MACHINE}-sg"

  for o in aws ssh ssh-keygen curl; do command -v "$o" >/dev/null || die "$o introuvable : lancez cette commande dans AWS CloudShell."; done

  etape 1 "Accès AWS (région ${REGION}) et recherche de la machine « ${MACHINE} »"
  VPC="$(aws ec2 describe-vpcs --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text 2>/dev/null)" \
    || die "AWS refuse l'accès : le Learner Lab est arrêté ou expiré. Start Lab (voyant vert), rouvrez CloudShell, relancez."
  [ "$VPC" != "None" ] || die "aucun VPC par défaut dans ${REGION}."
  local ligne
  ligne="$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=${MACHINE}" "Name=tag:Project,Values=${PROJET}" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text)"
  [ "$(printf '%s' "$ligne" | grep -c .)" -le 1 ] || die "plusieurs machines « ${MACHINE} » existent : prévenez la formatrice."
  ID="$(awk '{print $1}' <<<"$ligne")"; ETAT="$(awk '{print $2}' <<<"$ligne")"
  SG="$(aws ec2 describe-security-groups --filters "Name=group-name,Values=${GROUPE}" "Name=vpc-id,Values=${VPC}" --query 'SecurityGroups[0].GroupId' --output text)"
  [ "$SG" != "None" ] || SG=""
  EIP="$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=${MACHINE}" "Name=tag:Project,Values=${PROJET}" --query 'Addresses[0].AllocationId' --output text)"
  [ "$EIP" != "None" ] || EIP=""
  if [ -n "$ID" ]; then ok "trouvée : ${ID} (${ETAT})"; else ok "aucune machine « ${MACHINE} » pour le moment"; fi

  case "$ACTION" in
    arreter)  arreter ;;
    detruire) detruire ;;
    ouvrir_grafana) ouvrir_grafana ;;
    fermer_grafana) fermer_grafana ;;
    ouvrir_campus)  ouvrir_campus ;;
    fermer_campus)  fermer_campus ;;
    lancer)   lancer ;;
  esac
}

# Ouvre un port du groupe de sécurité, le temps d'un exercice : ouvrir_port <port> <description>
ouvrir_port() {
  [ -n "$ID" ] && [ -n "$SG" ] || die "aucune machine « ${MACHINE} » : créez-la d'abord."
  aws ec2 authorize-security-group-ingress --group-id "$SG" \
    --ip-permissions "IpProtocol=tcp,FromPort=$1,ToPort=$1,IpRanges=[{CidrIp=0.0.0.0/0,Description=$2}]" >/dev/null 2>&1 || true
  IP="$(aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)"
}

# Referme toutes les règles d'entrée d'un port : fermer_port <port>
fermer_port() {
  [ -n "$SG" ] || die "aucun groupe de sécurité « ${GROUPE} »."
  local id
  aws ec2 describe-security-group-rules --filters "Name=group-id,Values=${SG}" \
    --query "SecurityGroupRules[?IsEgress==\`false\` && FromPort==\`$1\`].SecurityGroupRuleId" --output text \
  | tr '\t' '\n' | while read -r id; do
      [ -z "$id" ] || [ "$id" = "None" ] || aws ec2 revoke-security-group-ingress --group-id "$SG" --security-group-rule-ids "$id" >/dev/null
    done
}

# Atelier 11 : Grafana (NodePort 30300) visible depuis le navigateur du PC, le temps de l'exercice.
# Ouvert à toute adresse : la page de connexion de Grafana est exposée, protégée par un mot de
# passe aléatoire. À refermer dès la fin de l'exercice (--fermer-grafana).
ouvrir_grafana() {
  ouvrir_port 30300 grafana-atelier11
  ok "Port 30300 ouvert. Grafana : http://${IP}:30300  (refermez avec : bash ~/lancer-lab.sh --fermer-grafana)"
}
fermer_grafana() {
  fermer_port 30300
  ok "Port 30300 refermé : Grafana n'est plus joignable depuis Internet."
}

# Atelier 02 : le Campus visible depuis le navigateur du PC, par « kubectl port-forward » sur le
# port 8080 de la machine. Rien ne répond sur 8080 tant que port-forward ne tourne pas : Ctrl+C
# coupe l'accès. À refermer dès la fin de l'exercice (--fermer-campus).
ouvrir_campus() {
  ouvrir_port 8080 campus-atelier02
  ok "Port 8080 ouvert. Campus (pendant que kubectl port-forward tourne) : http://${IP}:8080"
  ok "Refermez à la fin de l'exercice : bash ~/lancer-lab.sh --fermer-campus"
}
fermer_campus() {
  fermer_port 8080
  ok "Port 8080 refermé : le Campus n'est plus joignable depuis Internet."
}

arreter() {
  [ -n "$ID" ] || die "aucune machine « ${MACHINE} » à arrêter."
  aws ec2 stop-instances --instance-ids "$ID" >/dev/null
  ok "« ${MACHINE} » s'arrête. Demain matin : bash ~/lancer-lab.sh"
}

detruire() {
  if [ -n "$ID" ]; then
    etape 2 "Suppression de la machine ${ID}"
    aws ec2 terminate-instances --instance-ids "$ID" >/dev/null
    aws ec2 wait instance-terminated --instance-ids "$ID"
  fi
  if [ -n "$EIP" ]; then etape 3 "Libération de l'adresse IP fixe"; aws ec2 release-address --allocation-id "$EIP"; fi
  if [ -n "$SG" ]; then etape 4 "Suppression du groupe de sécurité ${GROUPE}"; aws ec2 delete-security-group --group-id "$SG" >/dev/null; fi
  rm -f "$HOME/.ssh/known_hosts_lab"
  ok "Environnement « ${MACHINE} » supprimé."
}

# Remplace l'adresse autorisée sous un libellé (cloudshell, pc, secours) : les adresses changent
autoriser_ssh() { # libellé cidr
  local id anciennes
  anciennes="$(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=${SG}" \
    --query "SecurityGroupRules[?IsEgress==\`false\` && Description=='$1'].[SecurityGroupRuleId,CidrIpv4]" --output text)"
  if grep -qF "$2" <<<"$anciennes"; then return 0; fi
  # Une même adresse peut déjà être autorisée sous un autre libellé : sans gravité
  aws ec2 authorize-security-group-ingress --group-id "$SG" \
    --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=$2,Description=$1}]" >/dev/null 2>&1 || true
  while read -r id _; do
    [ -z "$id" ] || [ "$id" = "None" ] || aws ec2 revoke-security-group-ingress --group-id "$SG" --security-group-rule-ids "$id" >/dev/null
  done <<<"$anciennes"
}

# Retire les règles d'un libellé (passage en --ssh-restreint)
retirer_ssh() { # libellé
  local id
  aws ec2 describe-security-group-rules --filters "Name=group-id,Values=${SG}" \
    --query "SecurityGroupRules[?IsEgress==\`false\` && Description=='$1'].SecurityGroupRuleId" --output text \
  | tr '\t' '\n' | while read -r id; do
      [ -z "$id" ] || [ "$id" = "None" ] || aws ec2 revoke-security-group-ingress --group-id "$SG" --security-group-rule-ids "$id" >/dev/null
    done
}

lancer() {
  local nouvelle=0 ip_cs
  if [ -z "$ID" ]; then
    case "$REPO_URL" in https://*) ;; *) die "adresse du dépôt non renseignée (REPO_URL, en tête du script) : prévenez la formatrice." ;; esac
  fi

  etape 2 "Pare-feu : SSH seulement (port 22), clé obligatoire"
  if [ -z "$SG" ]; then
    SG="$(aws ec2 create-security-group --group-name "$GROUPE" --vpc-id "$VPC" \
      --description "Machine de lab : SSH seulement, cle obligatoire" \
      --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${GROUPE}},{Key=Project,Value=${PROJET}}]" \
      --query GroupId --output text)" || die "création du groupe de sécurité refusée."
  fi
  ip_cs="$(curl -4 -fsS --max-time 10 https://checkip.amazonaws.com | tr -d '[:space:]')" || die "adresse IP de CloudShell introuvable."
  autoriser_ssh cloudshell "${ip_cs}/32"; ok "CloudShell autorisé (${ip_cs})"
  if [ -n "$IP_PC" ]; then autoriser_ssh pc "${IP_PC}/32"; ok "votre PC autorisé (${IP_PC})"; fi
  if [ "$SSH_OUVERT" -eq 1 ]; then
    autoriser_ssh secours "0.0.0.0/0"; ok "SSH ouvert à toute adresse : clé SSH obligatoire, mot de passe et root refusés"
  else
    retirer_ssh secours; ok "SSH limité aux adresses connues (--ssh-restreint)"
  fi

  # Adresse fixe réservée AVANT la machine : si AWS la refuse (5 au plus par compte),
  # aucune machine n'est créée pour rien.
  if [ -z "$EIP" ]; then
    EIP="$(aws ec2 allocate-address --domain vpc --query AllocationId --output text \
      --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=${MACHINE}},{Key=Project,Value=${PROJET}}]")" \
      || die "adresse IP fixe refusée (5 au plus par compte) : libérez-en une dans EC2 > Elastic IPs, puis relancez."
  fi

  mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"
  CLE="$HOME/.ssh/lab_ed25519"
  [ -f "$CLE" ] || ssh-keygen -q -t ed25519 -N '' -C formation-lab -f "$CLE"

  if [ -z "$ID" ]; then
    etape 3 "Création de la machine (${TYPE}, Ubuntu 24.04, ${DISQUE} Gio)"
    local ami donnees cle_lab=()
    ami="$(aws ssm get-parameters --names /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id --query 'Parameters[0].Value' --output text)"
    [[ "$ami" == ami-* ]] || die "image Ubuntu 24.04 introuvable."
    # Paire du Learner Lab (fichier labsuser.pem) : elle servira depuis le PC
    if aws ec2 describe-key-pairs --key-names vockey >/dev/null 2>&1; then cle_lab=(--key-name vockey); fi
    donnees="$(mktemp)"
    cat >"$donnees" <<UD
#!/bin/bash
export HOME=/root
for i in 1 2 3 4 5; do
  git clone --depth 1 '${REPO_URL}' /home/ubuntu/formation && break
  rm -rf /home/ubuntu/formation; sleep 10
done >>${JOURNAL} 2>&1
chown -R ubuntu:ubuntu /home/ubuntu/formation
bash /home/ubuntu/formation/ateliers/00-Environnement-k3s/scripts/installer-lab.sh \\
  || echo "==> INSTALLATION INTERROMPUE : relancez « sudo bash ~/formation/ateliers/00-Environnement-k3s/scripts/installer-lab.sh » sur lab" >>${JOURNAL}
UD
    ID="$(aws ec2 run-instances --image-id "$ami" --instance-type "$TYPE" "${cle_lab[@]}" --security-group-ids "$SG" \
      --block-device-mappings "DeviceName=/dev/sda1,Ebs={VolumeSize=${DISQUE},VolumeType=gp3,Encrypted=true,DeleteOnTermination=true}" \
      --metadata-options "HttpTokens=required,HttpEndpoint=enabled,HttpPutResponseHopLimit=1" \
      --user-data "file://${donnees}" \
      --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=${MACHINE}},{Key=Project,Value=${PROJET}}]" \
      --query 'Instances[0].InstanceId' --output text)" || { rm -f "$donnees"; die "création refusée : type ${TYPE} non autorisé, ou budget épuisé ?"; }
    rm -f "$donnees" "$HOME/.ssh/known_hosts_lab"
    nouvelle=1
  else
    etape 3 "Machine existante (${ETAT}) : redémarrage si besoin"
    if [ "$ETAT" = "stopping" ]; then aws ec2 wait instance-stopped --instance-ids "$ID"; ETAT="stopped"; fi
    if [ "$ETAT" = "stopped" ]; then aws ec2 start-instances --instance-ids "$ID" >/dev/null; fi
  fi
  aws ec2 wait instance-running --instance-ids "$ID"

  aws ec2 associate-address --allocation-id "$EIP" --instance-id "$ID" --allow-reassociation >/dev/null
  IP="$(aws ec2 describe-addresses --allocation-ids "$EIP" --query 'Addresses[0].PublicIp' --output text)"
  ok "${MACHINE} : ${ID}, adresse fixe ${IP}"

  etape 4 "Raccourci « ssh lab » dans CloudShell"
  local conf="$HOME/.ssh/config" pret=0 pub
  touch "$conf"
  # Remplace le bloc « Host lab » s'il existe, garde tout le reste
  awk '/^[[:space:]]*Host[[:space:]]/ { saute = ($2 == "lab" && NF == 2) } !saute' "$conf" >"${conf}.tmp"
  cat >>"${conf}.tmp" <<CFG
Host lab
  HostName ${IP}
  User ubuntu
  IdentityFile ~/.ssh/lab_ed25519
  UserKnownHostsFile ~/.ssh/known_hosts_lab
  StrictHostKeyChecking accept-new
  ServerAliveInterval 30
  LogLevel ERROR
CFG
  mv "${conf}.tmp" "$conf"; chmod 600 "$conf"
  pub="$(cat "${CLE}.pub")"
  for i in $(seq 1 "${ESSAIS_SSH:-36}"); do
    # EC2 Instance Connect accepte la clé 60 secondes ; on l'autorise alors durablement
    aws ec2-instance-connect send-ssh-public-key --instance-id "$ID" --instance-os-user ubuntu --ssh-public-key "file://${CLE}.pub" >/dev/null 2>&1 || true
    if ssh -n -o BatchMode=yes -o ConnectTimeout=5 lab "grep -qxF '${pub}' ~/.ssh/authorized_keys || echo '${pub}' >> ~/.ssh/authorized_keys" 2>/dev/null; then pret=1; break; fi
    [ "$i" -ne 1 ] || echo "    attente de la machine…"
    sleep 5
  done
  [ "$pret" -eq 1 ] || die "${MACHINE} (${IP}) ne répond pas en SSH. Relancez la commande ; si cela persiste, prévenez la formatrice."
  ok "« ssh lab » fonctionne"

  etape 5 "Installation et vérification"
  if [ "$nouvelle" -eq 1 ]; then echo "    Docker, k3s et les outils s'installent (environ 3 min). Ctrl+C quitte l'affichage, pas l'installation."; fi
  # Suit le journal jusqu'à la ligne finale (succès ou échec). N'affiche que les étapes
  # et leurs résultats : le détail (apt, pipx…) reste dans le journal de lab.
  ssh -n lab "until [ -f ${JOURNAL} ]; do sleep 2; done; sed -u '/==> Machine de lab pr/q; /INSTALLATION INTERROMPUE/q' < <(tail -n +1 -F ${JOURNAL} 2>/dev/null)" \
    | { if [ "$nouvelle" -eq 1 ]; then grep --line-buffered -E '^==> |^    (OK|ATTENTION|attente)|INSTALLATION INTERROMPUE' | grep --line-buffered -v '==> Fermez'; else cat >/dev/null; fi; } || true
  if ! ssh -n lab "grep -q '==> Machine de lab pr' ${JOURNAL}"; then
    die "l'installation ne s'est pas terminée. Lisez la fin du journal : ssh lab tail -30 ${JOURNAL}"
  fi
  if [ "$nouvelle" -eq 0 ]; then
    ssh -n lab "git -C ~/formation pull --ff-only -q" 2>/dev/null && ok "ateliers mis à jour" || echo "    ateliers non mis à jour (fichiers modifiés sur lab ?) : sans gravité"
  fi
  ssh -n lab "for i in \$(seq 1 60); do sudo k3s kubectl get nodes --no-headers 2>/dev/null | grep -q ' Ready ' && exit 0; sleep 3; done; exit 1" \
    || die "k3s ne répond pas encore : attendez une minute, puis « ssh lab kubectl get nodes »."

  # Copie locale du script : « bash ~/lancer-lab.sh --stop » le soir, sans la longue adresse
  if curl -fsSL --max-time 20 "$SCRIPT_URL" -o "$HOME/lancer-lab.sh.tmp" 2>/dev/null; then
    mv "$HOME/lancer-lab.sh.tmp" "$HOME/lancer-lab.sh"
  else
    rm -f "$HOME/lancer-lab.sh.tmp"
  fi

  printf '\n\033[1;32m==> Environnement prêt.\033[0m\n'
  echo "    Adresse de lab   : ${IP}   (notez-la : elle sert depuis votre PC)"
  echo "    Dans CloudShell  : ssh lab"
  echo "    Depuis votre PC  : ssh lab, une fois la clé labsuser.pem installée (Atelier 00, exercice 2)"
}

main "$@"
