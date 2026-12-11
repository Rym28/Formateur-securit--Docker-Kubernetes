#!/bin/bash
# ==============================================================================
# Atelier 00 (MG7080) : LA commande de l'environnement, à lancer dans AWS CloudShell.
#
#   curl -fsSL https://raw.githubusercontent.com/Rym28/devops-mettre-en-oeuvre-une-usine-logicielle-open-source/main/labs/00-Installation-Cluster-CloudShell/scripts/launch-bootstrap.sh | bash
#
# Premier lancement : crée l'instance EC2 « bootstrap », qui installe ses outils,
# crée le cluster kubeadm (3 nœuds) et ajoute l'outillage DevOps (outils-devops.sh).
# Lancements suivants (le matin) : redémarre bootstrap, met à jour ~/formation
# et redémarre le cluster (cluster-create).
#
# Identifiants : ceux de CloudShell (aws configure export-credentials), sinon le
# fichier ~/.aws/credentials ou $AWS_SHARED_CREDENTIALS_FILE (profil [default]).
# N'utilise que bash, curl (option --aws-sigv4, curl 7.75 ou plus récent) et ssh.
#
# Options (après « | bash -s -- ») :
#   --tools-only        installe les outils sans créer le cluster
#   --type <type>       type d'instance (défaut : t3.large)
#   --region <région>   us-east-1 (défaut) ou us-west-2
#   --destroy           fin de formation : supprime le cluster (cluster-destroy),
#                       puis bootstrap, son Elastic IP et son groupe de sécurité
# ==============================================================================
set -euo pipefail

REGION="us-east-1"
INSTANCE_TYPE="t3.large"
AUTO_CREATE_CLUSTER=1
ACTION="launch"
NAME="bootstrap"
SG_NAME="bootstrap-sg"
PROJECT_TAG="Kubernetes-Bootstrap"
PROFILE="LabInstanceProfile"
REPO_URL="https://github.com/Rym28/devops-mettre-en-oeuvre-une-usine-logicielle-open-source.git"
INSTALL_SCRIPT="/home/ubuntu/formation/labs/00-Installation-Cluster-CloudShell/scripts/bootstrap-ec2.sh"
CRED_FILE="${AWS_SHARED_CREDENTIALS_FILE:-${HOME}/.aws/credentials}"
SSH_DIR="${HOME}/.ssh"
KEY="${SSH_DIR}/bootstrap_ed25519"
KNOWN_HOSTS="${SSH_DIR}/known_hosts_bootstrap"
SSH_CONFIG="${SSH_DIR}/config"

while [ $# -gt 0 ]; do
  case "$1" in
    --tools-only) AUTO_CREATE_CLUSTER=0 ;;
    --type) INSTANCE_TYPE="${2:-}"; shift ;;
    --region) REGION="${2:-}"; shift ;;
    --destroy) ACTION="destroy" ;;
    *) echo "Option inconnue : $1 (--tools-only, --type, --region, --destroy)" >&2; exit 1 ;;
  esac
  shift
done
case "$REGION" in us-east-1 | us-west-2) ;; *) echo "Région non autorisée par le Learner Lab : $REGION" >&2; exit 1 ;; esac

step() { printf '\n\033[36m==> [%s/6] %s\033[0m\n' "$1" "$2"; }
die() { printf '\n\033[31mERREUR : %s\033[0m\n' "$1" >&2; exit 1; }
ok() { printf '   \033[32m%s\033[0m\n' "$1"; }

# ------------------------------------------------------------------------------
# Appels signés à l'API AWS avec curl
# ------------------------------------------------------------------------------
AK="" SK="" TK=""
cred_value() { printf '%s\n' "$section" | sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\([^[:space:]]*\).*/\1/p" | head -n 1; }
read_credentials() {
  [ -f "$CRED_FILE" ] || return 1
  # Seul le profil [default] compte (le fichier peut en contenir d'autres)
  local section
  section="$(tr -d '\r' <"$CRED_FILE" | awk '/^[[:space:]]*\[/ { in_default = ($0 ~ /^[[:space:]]*\[default\]/); seen = 1; next } in_default || !seen')"
  AK="$(cred_value aws_access_key_id)"
  SK="$(cred_value aws_secret_access_key)"
  TK="$(cred_value aws_session_token)"
  [ -n "$AK" ] && [ -n "$SK" ] && [ -n "$TK" ]
}
# Identifiants de la session CloudShell (toujours à jour), si l'AWS CLI est là
cli_credentials() {
  command -v aws >/dev/null || return 1
  local e
  e="$(aws configure export-credentials --format env 2>/dev/null | tr -d '\r')" || return 1
  AK="$(printf '%s\n' "$e" | sed -n 's/^export AWS_ACCESS_KEY_ID=//p')"
  SK="$(printf '%s\n' "$e" | sed -n 's/^export AWS_SECRET_ACCESS_KEY=//p')"
  TK="$(printf '%s\n' "$e" | sed -n 's/^export AWS_SESSION_TOKEN=//p')"
  [ -n "$AK" ] && [ -n "$SK" ] && [ -n "$TK" ]
}

aws_call() { # service url [arguments curl...]
  local service="$1" url="$2"; shift 2
  curl -s --max-time 60 --aws-sigv4 "aws:amz:${REGION}:${service}" \
    --user "${AK}:${SK}" -H "x-amz-security-token: ${TK}" "$@" "$url" | tr -d '\r'
}

# ec2 Action=... Clé=Valeur ... : affiche le XML, échoue avec le message AWS
ec2() {
  local args=(--data-urlencode "Version=2016-11-15") p out
  for p in "$@"; do args+=(--data-urlencode "$p"); done
  out="$(aws_call ec2 "https://ec2.${REGION}.amazonaws.com/" "${args[@]}")" || true
  if [ -z "$out" ] || printf '%s' "$out" | grep -q '<Errors>'; then
    printf '%s' "$out" | sed -n 's:.*<Message>\(.*\)</Message>.*:\1:p' | head -n 1 >&2
    return 1
  fi
  printf '%s\n' "$out"
}

aws_json() { # service cible json
  aws_call "$1" "https://$1.${REGION}.amazonaws.com/" -H "X-Amz-Target: $2" \
    -H "Content-Type: application/x-amz-json-1.1" --data-binary "$3"
}

# Première valeur d'une balise XML
xval() { sed -n "s:.*<$1>\(.*\)</$1>.*:\1:p" | head -n 1; }
# État de la première instance d'une réponse DescribeInstances
xstate() { sed -n '/<instanceState>/,/<\/instanceState>/s:.*<name>\(.*\)</name>.*:\1:p' | head -n 1; }

find_bootstrap() {
  ec2 Action=DescribeInstances \
    Filter.1.Name=tag:Name Filter.1.Value.1="$NAME" \
    Filter.2.Name=tag:Project Filter.2.Value.1="$PROJECT_TAG" \
    Filter.3.Name=instance-state-name Filter.3.Value.1=pending Filter.3.Value.2=running \
    Filter.3.Value.3=stopping Filter.3.Value.4=stopped
}

wait_state() { # id état
  local s
  for _ in $(seq 1 90); do
    # Juste après RunInstances, l'API peut répondre « instance ID does not exist »
    # pendant quelques secondes (cohérence à terme) : on réessaie au lieu d'échouer
    s="$(ec2 Action=DescribeInstances InstanceId.1="$1" 2>/dev/null | xstate)" || s=""
    [ "$s" = "$2" ] && return 0
    sleep 5
  done
  die "${NAME} n'atteint pas l'état $2 après 7 minutes."
}

# ------------------------------------------------------------------------------
step 1 "Outils déjà présents (curl, ssh, ssh-keygen)"
# ------------------------------------------------------------------------------
for t in curl ssh ssh-keygen; do
  command -v "$t" >/dev/null || die "$t introuvable."
done
curl --help all 2>/dev/null | grep -q -- '--aws-sigv4' \
  || die "curl trop ancien (option --aws-sigv4 absente, curl 7.75 ou plus récent requis) : mettez à jour votre système."
ok "OK"

# ------------------------------------------------------------------------------
step 2 "Identifiants du Learner Lab (région ${REGION})"
# ------------------------------------------------------------------------------
aws_ok() { ec2 Action=DescribeVpcs Filter.1.Name=is-default Filter.1.Value.1=true >/dev/null 2>&1; }
if cli_credentials && aws_ok; then
  ok "Identifiants de la session CloudShell acceptés par AWS."
elif read_credentials && aws_ok; then
  ok "Identifiants de ${CRED_FILE} acceptés par AWS."
elif [ -f /etc/hostname ] && grep -q bootstrap /etc/hostname 2>/dev/null; then
  die "Vous êtes sur bootstrap : cette commande se lance dans AWS CloudShell. Tapez exit, puis relancez-la."
else
  die "AWS refuse les identifiants : la session du Learner Lab est arrêtée ou expirée.
  Start Lab (voyant vert), rouvrez la console AWS et CloudShell en us-east-1, puis relancez la commande."
fi

VPC="$(ec2 Action=DescribeVpcs Filter.1.Name=is-default Filter.1.Value.1=true | xval vpcId)"
[ -n "$VPC" ] || die "Aucun VPC par défaut dans ${REGION}."
SG="$(ec2 Action=DescribeSecurityGroups Filter.1.Name=group-name Filter.1.Value.1="$SG_NAME" \
  Filter.2.Name=vpc-id Filter.2.Value.1="$VPC" | xval groupId)"
ALLOC="$(ec2 Action=DescribeAddresses Filter.1.Name=tag:Name Filter.1.Value.1="$NAME" \
  Filter.2.Name=tag:Project Filter.2.Value.1="$PROJECT_TAG" | xval allocationId)"
DESC="$(find_bootstrap)"
ID="$(printf '%s' "$DESC" | xval instanceId)"
STATE="$(printf '%s' "$DESC" | xstate)"

# ------------------------------------------------------------------------------
# Suppression (fin de formation)
# ------------------------------------------------------------------------------
if [ "$ACTION" = "destroy" ]; then
  # L'état Terraform du cluster est sur bootstrap : on supprime d'abord les 3 nœuds
  if [ -n "$ID" ]; then
    step 3 "Suppression du cluster depuis bootstrap (cluster-destroy)"
    if [ "$STATE" != "running" ]; then
      echo "   Démarrage de bootstrap pour supprimer le cluster..."
      [ "$STATE" = "stopping" ] && wait_state "$ID" stopped
      ec2 Action=StartInstances InstanceId.1="$ID" >/dev/null
      wait_state "$ID" running
    fi
    destroyed=0
    for _ in $(seq 1 24); do
      if ssh -n -o BatchMode=yes -o ConnectTimeout=5 bootstrap true 2>/dev/null; then
        ssh -n bootstrap "cluster-destroy -y" && destroyed=1
        break
      fi
      sleep 5
    done
    [ "$destroyed" -eq 1 ] || die "Le cluster n'a pas pu être supprimé depuis bootstrap : bootstrap est conservée.
  Lancez la commande SANS --destroy (elle rétablit « ssh bootstrap »), puis relancez-la avec --destroy."
  fi
  if [ -n "$ID" ]; then
    step 4 "Résiliation de ${NAME} (${ID})"
    ec2 Action=TerminateInstances InstanceId.1="$ID" >/dev/null
    wait_state "$ID" terminated
  fi
  if [ -n "$ALLOC" ]; then
    step 5 "Libération de l'Elastic IP"
    ec2 Action=ReleaseAddress AllocationId="$ALLOC" >/dev/null
  fi
  if [ -n "$SG" ]; then
    step 6 "Suppression du groupe de sécurité ${SG_NAME}"
    ec2 Action=DeleteSecurityGroup GroupId="$SG" >/dev/null
  fi
  rm -f "$KNOWN_HOSTS"
  ok "bootstrap supprimée."
  exit 0
fi

CREATED=0
if [ -n "$ID" ]; then
  # ----------------------------------------------------------------------------
  step 3 "bootstrap existe déjà (${ID}, ${STATE}) : redémarrage"
  # ----------------------------------------------------------------------------
  if [ "$STATE" = "stopping" ]; then wait_state "$ID" stopped; STATE="stopped"; fi
  if [ "$STATE" = "stopped" ]; then ec2 Action=StartInstances InstanceId.1="$ID" >/dev/null; fi
else
  # ----------------------------------------------------------------------------
  step 3 "Lancement de ${NAME} (${INSTANCE_TYPE}, Ubuntu 24.04, 30 Gio, rôle ${PROFILE})"
  # ----------------------------------------------------------------------------
  if [ -z "$SG" ]; then
    SG="$(ec2 Action=CreateSecurityGroup GroupName="$SG_NAME" VpcId="$VPC" \
      GroupDescription="Poste bootstrap de la formation Kubernetes (SSH)" \
      TagSpecification.1.ResourceType=security-group \
      TagSpecification.1.Tag.1.Key=Name TagSpecification.1.Tag.1.Value="$SG_NAME" \
      TagSpecification.1.Tag.2.Key=Project TagSpecification.1.Tag.2.Value="$PROJECT_TAG" | xval groupId)" \
      || die "Création du groupe de sécurité ${SG_NAME} refusée."
    ec2 Action=AuthorizeSecurityGroupIngress GroupId="$SG" \
      IpPermissions.1.IpProtocol=tcp IpPermissions.1.FromPort=22 IpPermissions.1.ToPort=22 \
      IpPermissions.1.IpRanges.1.CidrIp=0.0.0.0/0 >/dev/null
    ok "Groupe de sécurité ${SG_NAME} créé (${SG})."
  fi
  SSM="$(aws_json ssm AmazonSSM.GetParameter \
    '{"Name":"/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"}')"
  AMI="$(printf '%s' "$SSM" | sed -n 's/.*"Value":"\(ami-[0-9a-f]*\)".*/\1/p')"
  [ -n "$AMI" ] || die "Image Ubuntu 24.04 introuvable : ${SSM}"

  USER_DATA="$(printf '#!/bin/bash\ngit clone --depth 1 %s /home/ubuntu/formation\nAUTO_CREATE_CLUSTER=%s bash %s\n' \
    "$REPO_URL" "$AUTO_CREATE_CLUSTER" "$INSTALL_SCRIPT" | base64 | tr -d '\n')"
  ID="$(ec2 Action=RunInstances ImageId="$AMI" InstanceType="$INSTANCE_TYPE" MinCount=1 MaxCount=1 \
    SecurityGroupId.1="$SG" IamInstanceProfile.Name="$PROFILE" \
    BlockDeviceMapping.1.DeviceName=/dev/sda1 BlockDeviceMapping.1.Ebs.VolumeSize=30 \
    BlockDeviceMapping.1.Ebs.VolumeType=gp3 BlockDeviceMapping.1.Ebs.DeleteOnTermination=true \
    MetadataOptions.HttpTokens=required MetadataOptions.HttpEndpoint=enabled \
    UserData="$USER_DATA" \
    TagSpecification.1.ResourceType=instance \
    TagSpecification.1.Tag.1.Key=Name TagSpecification.1.Tag.1.Value="$NAME" \
    TagSpecification.1.Tag.2.Key=Project TagSpecification.1.Tag.2.Value="$PROJECT_TAG" | xval instanceId)" \
    || die "Lancement refusé (profil ${PROFILE} absent ? type d'instance non autorisé ?)."
  [ -n "$ID" ] || die "Lancement refusé."
  CREATED=1
  rm -f "$KNOWN_HOSTS"
fi

# ------------------------------------------------------------------------------
step 4 "Attente de l'état running et adresse IP fixe (Elastic IP)"
# ------------------------------------------------------------------------------
wait_state "$ID" running
if [ -z "$ALLOC" ]; then
  ALLOC="$(ec2 Action=AllocateAddress Domain=vpc TagSpecification.1.ResourceType=elastic-ip \
    TagSpecification.1.Tag.1.Key=Name TagSpecification.1.Tag.1.Value="$NAME" \
    TagSpecification.1.Tag.2.Key=Project TagSpecification.1.Tag.2.Value="$PROJECT_TAG" | xval allocationId)" \
    || die "Allocation de l'Elastic IP refusée."
fi
ec2 Action=AssociateAddress AllocationId="$ALLOC" InstanceId="$ID" AllowReassociation=true >/dev/null
IP="$(ec2 Action=DescribeAddresses AllocationId.1="$ALLOC" | xval publicIp)"
ok "${NAME} en marche : ${ID} (${IP}, adresse fixe)"

# ------------------------------------------------------------------------------
step 5 "Clé SSH de votre poste et raccourci « ssh bootstrap »"
# ------------------------------------------------------------------------------
mkdir -p "$SSH_DIR" && chmod 700 "$SSH_DIR"
[ -f "$KEY" ] || ssh-keygen -q -t ed25519 -N '' -C formation-bootstrap -f "$KEY"
PUB="$(tr -d '\r\n' <"${KEY}.pub")"

# Bloc « Host bootstrap » de ~/.ssh/config (remplacé s'il existe déjà)
touch "$SSH_CONFIG" && chmod 600 "$SSH_CONFIG"
awk '/^[[:space:]]*Host[[:space:]]/ { skip = ($0 ~ /^[[:space:]]*Host[[:space:]]+bootstrap[[:space:]]*$/) }
     !skip { l[++n] = $0 }
     END { s = 1; while (s <= n && l[s] ~ /^[[:space:]]*$/) s++
           while (n >= s && l[n] ~ /^[[:space:]]*$/) n--
           for (i = s; i <= n; i++) print l[i] }' "$SSH_CONFIG" >"${SSH_CONFIG}.tmp"
[ -s "${SSH_CONFIG}.tmp" ] && echo "" >>"${SSH_CONFIG}.tmp"
cat >>"${SSH_CONFIG}.tmp" <<CFG
Host bootstrap
  HostName ${IP}
  User ubuntu
  IdentityFile ~/.ssh/bootstrap_ed25519
  UserKnownHostsFile ~/.ssh/known_hosts_bootstrap
  StrictHostKeyChecking accept-new
  ServerAliveInterval 30
  LogLevel ERROR
CFG
mv "${SSH_CONFIG}.tmp" "$SSH_CONFIG"

# La clé est poussée (60 s) par EC2 Instance Connect, puis autorisée durablement
JSON="{\"InstanceId\":\"${ID}\",\"InstanceOSUser\":\"ubuntu\",\"SSHPublicKey\":\"${PUB}\"}"
AUTHORIZE="grep -qxF '${PUB}' ~/.ssh/authorized_keys 2>/dev/null || echo '${PUB}' >> ~/.ssh/authorized_keys"
ready=0
for i in $(seq 1 36); do
  if aws_json ec2-instance-connect AWSEC2InstanceConnectService.SendSSHPublicKey "$JSON" | grep -q '"Success":true' \
     && ssh -n -o BatchMode=yes -o ConnectTimeout=5 bootstrap "$AUTHORIZE" 2>/dev/null; then
    ready=1; break
  fi
  [ "$i" -eq 1 ] && echo "   Attente de SSH sur ${NAME} (${IP})..."
  sleep 5
done
[ "$ready" -eq 1 ] || die "${NAME} (${IP}) ne répond pas en SSH : le port 22 sortant est-il filtré par votre réseau ?"
ok "« ssh bootstrap » fonctionne depuis votre poste."

# Clé du Learner Lab (vockey, fichier labsuser.pem de « AWS Details ») : autorisée aussi,
# pour se connecter à bootstrap depuis son PC sans créer de clé
VOCKEY="$(ec2 Action=DescribeKeyPairs KeyName.1=vockey IncludePublicKey=true 2>/dev/null | tr '\n' ' ' \
  | sed -n 's:.*<publicKey>[[:space:]]*\(ssh-[a-z0-9-]*\)[[:space:]]*\([A-Za-z0-9+/=]*\).*:\1 \2:p')" || VOCKEY=""
if [ -n "$VOCKEY" ] && ssh -n bootstrap "grep -qF '${VOCKEY}' ~/.ssh/authorized_keys || echo '${VOCKEY} vockey-labsuser' >> ~/.ssh/authorized_keys"; then
  ok "Clé labsuser.pem du Learner Lab autorisée sur bootstrap (connexion depuis votre PC)."
else
  echo "   Clé labsuser.pem non autorisée (paire vockey introuvable) : la connexion depuis votre PC ne fonctionnera pas."
fi

# ------------------------------------------------------------------------------
step 6 "Suite"
# ------------------------------------------------------------------------------
echo ""
echo "Tout se pilote depuis votre terminal avec ssh :"
echo "  ssh bootstrap                       terminal sur bootstrap (sortie : exit)"
echo "  ssh bootstrap kubectl get nodes     une commande, sans ouvrir de terminal"
echo ""
echo "Depuis votre PC (PowerShell), avec labsuser.pem téléchargé depuis AWS Details :"
echo "  ssh -i \$HOME\\Downloads\\labsuser.pem -L 8080:localhost:8080 -L 8081:localhost:8081 ubuntu@${IP}"
echo "  puis, dans le navigateur de votre PC : http://localhost:8080"
echo ""
if [ "$CREATED" -eq 1 ]; then
  if [ "$AUTO_CREATE_CLUSTER" = "1" ]; then
    echo "Installation en cours : outils, cluster kubeadm, puis outillage DevOps (environ 15 min)."
  else
    echo "Installation des outils en cours (3 min), sans cluster."
  fi
  echo "Suivi du journal ci-dessous ; il s'arrête seul à la fin (Ctrl+C pour le quitter, l'installation continue) :"
  echo ""
  ssh -n bootstrap "sed -u '/Environnement pr/q' < <(sudo tail -n +1 -F /var/log/bootstrap-ec2.log 2>/dev/null)" || true
else
  # Dépôt Git de bootstrap (~/formation) : mis à jour à chaque redémarrage
  if ssh -n bootstrap "git -C ~/formation pull --ff-only -q" 2>/dev/null; then
    ok "Dépôt ~/formation de bootstrap mis à jour (git pull)."
  else
    echo "   Dépôt ~/formation non mis à jour (modifications locales ?) : ssh bootstrap \"cd ~/formation && git status\""
  fi
  if [ "$AUTO_CREATE_CLUSTER" = "1" ]; then
    echo ""
    echo "Redémarrage du cluster (cluster-create : les étapes déjà faites sont sautées)."
    ssh -n bootstrap cluster-create || die "Redémarrage du cluster en échec : relancez la même commande."
    echo ""
    echo "==> Environnement prêt."
  fi
fi
