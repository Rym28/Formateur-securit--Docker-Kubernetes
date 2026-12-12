#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# etat-securite.sh — Photographie de l'état de sécurité d'un cluster k3s
#
# LECTURE SEULE : seules des commandes « kubectl get » et une lecture du
# journal de k3s sont lancées. Rien n'est créé, modifié ni supprimé.
# Relisez-le avant de le lancer sur un autre cluster que le lab.
#
# Usage :
#   bash etat-securite.sh                    # contexte kubectl courant
#   DETAILS=20 bash etat-securite.sh         # plus de lignes par écart (5 par défaut)
#   NS_EXCLUS="kube-system,falco" bash etat-securite.sh   # namespaces ignorés
#
# Hors du nœud serveur k3s, les contrôles 9 et 10 sont « non vérifiables » et
# ne comptent pas dans le score. Dépendances : kubectl, jq.
# ---------------------------------------------------------------------------
set -uo pipefail

NS_EXCLUS="${NS_EXCLUS:-kube-system,kube-public,kube-node-lease}"
DETAILS="${DETAILS:-5}"
REUSSIS=0
EVALUES=0

for outil in kubectl jq; do
  command -v "$outil" >/dev/null 2>&1 || { echo "Outil manquant : $outil" >&2; exit 2; }
done

# --- Collecte : une seule lecture de chaque type d'objet ---------------------
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for objet in namespaces pods networkpolicies services clusterrolebindings; do
  if ! kubectl get "$objet" -A -o json > "$TMP/$objet.json" 2> "$TMP/erreur"; then
    echo "Lecture impossible de « $objet » : $(head -1 "$TMP/erreur")" >&2
    echo "Un contrôle sur des données manquantes serait faussement rassurant : arrêt." >&2
    exit 2
  fi
done

# Interroge un fichier collecté. Les filtres disposent de :
#   $exclus : la liste des namespaces ignorés ; applicatif : vrai hors de cette liste
interroge() {
  local fichier="$1"; shift
  local filtre="$1"; shift
  jq -r --arg ex "$NS_EXCLUS" "$@" '
    ($ex | split(",")) as $exclus
    | def applicatif: .metadata.namespace as $n | ($exclus | index($n)) == null;
      def conteneurs: (.spec.containers + (.spec.initContainers // []));
      '"$filtre" "$TMP/$fichier.json" | tr -d '\r'
}

# Pods réellement actifs (les Jobs terminés ne comptent pas)
ACTIFS='.items[] | select(applicatif) | select(.status.phase != "Succeeded" and .status.phase != "Failed")'

compte() { if [ -z "$1" ]; then echo 0; else printf '%s\n' "$1" | wc -l | tr -d ' '; fi; }

# controle <n°> <état attendu> <liste des écarts, vide si conforme>
controle() {
  local ecarts; ecarts="$(compte "$3")"
  EVALUES=$((EVALUES + 1))
  if [ "$ecarts" -eq 0 ]; then
    REUSSIS=$((REUSSIS + 1))
    printf '✔ %2s. %s\n' "$1" "$2"
  else
    printf '✘ %2s. %s : %s écart(s)\n' "$1" "$2" "$ecarts"
    printf '%s\n' "$3" | head -n "$DETAILS" | sed 's/^/        - /'
    if [ "$ecarts" -gt "$DETAILS" ]; then
      echo "        … et $((ecarts - DETAILS)) autre(s) (DETAILS=$ecarts pour tout voir)"
    fi
  fi
}
non_verifiable() { printf '?  %2s. %s : non vérifiable ici (%s)\n' "$1" "$2" "$3"; }

echo "=============================================================="
echo " État de sécurité — contexte : $(kubectl config current-context 2>/dev/null || echo '?')"
echo " Date : $(date '+%Y-%m-%d %H:%M')   Namespaces ignorés : $NS_EXCLUS"
echo "=============================================================="

# Les namespaces applicatifs jugés sont ceux qui contiennent au moins un pod actif
NS_APP="$(interroge pods "$ACTIFS | .metadata.namespace" | sort -u)"
if [ -z "$NS_APP" ]; then
  echo "Aucun pod hors des namespaces ignorés : rien à évaluer." >&2
  exit 2
fi
echo "Namespaces évalués : $(echo "$NS_APP" | tr '\n' ' ')"

echo; echo "--- Pods ---"
controle 1 "Conteneurs garantis non root (runAsNonRoot)" "$(interroge pods "$ACTIFS"'
  | . as $p | conteneurs[]
  | (if .securityContext.runAsNonRoot != null then .securityContext.runAsNonRoot
     else ($p.spec.securityContext.runAsNonRoot // false) end) as $nonroot
  | select($nonroot != true)
  | "\($p.metadata.namespace)/\($p.metadata.name) (\(.name))"')"

controle 2 "Aucun conteneur privilégié" "$(interroge pods "$ACTIFS"'
  | . as $p | conteneurs[] | select(.securityContext.privileged == true)
  | "\($p.metadata.namespace)/\($p.metadata.name) (\(.name))"')"

controle 3 "Aucun jeton de ServiceAccount monté" "$(interroge pods "$ACTIFS"'
  | select([.spec.volumes[]? | .projected.sources[]? | select(.serviceAccountToken != null)] | length > 0)
  | "\(.metadata.namespace)/\(.metadata.name) (compte \(.spec.serviceAccountName // "default"))"')"

controle 4 "Limites CPU et mémoire sur chaque conteneur" "$(interroge pods "$ACTIFS"'
  | . as $p | .spec.containers[]
  | select(.resources.limits.cpu == null or .resources.limits.memory == null)
  | "\($p.metadata.namespace)/\($p.metadata.name) (\(.name))"')"

controle 5 "Images épinglées par digest (jamais latest)" "$(interroge pods "[$ACTIFS"' | conteneurs[].image]
  | unique[] | select(contains("@sha256:") | not)
  | if (test(":latest$") or (test(":[^/]+$") | not)) then "\(.)  <- latest" else . end')"

echo; echo "--- Cloisonnement ---"
PSA_OK="$(interroge namespaces '.items[]
  | select(.metadata.labels["pod-security.kubernetes.io/enforce"] as $l | $l == "baseline" or $l == "restricted")
  | .metadata.name' | sort -u)"
controle 6 "Label PSA enforce sur chaque namespace (baseline ou restricted)" \
  "$(comm -23 <(echo "$NS_APP") <(echo "$PSA_OK"))"

# default-deny : tous les pods (podSelector vide), entrées concernées, aucune règle d'ouverture
NETPOL_OK="$(interroge networkpolicies '.items[]
  | select((.spec.podSelector.matchLabels // {}) == {} and (.spec.podSelector.matchExpressions // []) == [])
  | select((.spec.policyTypes // ["Ingress"]) | index("Ingress"))
  | select((.spec.ingress // []) == [])
  | .metadata.namespace' | sort -u)"
controle 7 "NetworkPolicy default-deny dans chaque namespace (entrées)" \
  "$(comm -23 <(echo "$NS_APP") <(echo "$NETPOL_OK"))"

controle 8 "Aucun Service exposé en NodePort" "$(interroge services '.items[] | select(applicatif)
  | select(.spec.type == "NodePort")
  | "\(.metadata.namespace)/\(.metadata.name) (port \([.spec.ports[].nodePort | tostring] | join(", ")))"')"

echo; echo "--- Cluster ---"
# k3s écrit les arguments de l'API server dans son journal, à chaque démarrage
LIGNE=""
if [ -d /var/lib/rancher/k3s ] && command -v journalctl >/dev/null 2>&1; then
  LIGNE="$( { sudo -n journalctl -u k3s --no-pager 2>/dev/null || journalctl -u k3s --no-pager 2>/dev/null; } \
            | grep 'Running kube-apiserver' | tail -n 1)"
fi
if [ -n "$LIGNE" ]; then
  E=""; [[ "$LIGNE" == *--encryption-provider-config=* ]] || E="secrets-encryption absent de /etc/rancher/k3s/config.yaml"
  controle 9 "Secrets chiffrés dans le datastore k3s" "$E"
  E=""; [[ "$LIGNE" == *--audit-log-path=* ]] || E="audit-log-path absent des arguments de l'API server"
  controle 10 "Audit log de l'API server actif" "$E"
else
  RAISON="à lancer sur le nœud serveur k3s, avec accès à son journal"
  non_verifiable 9 "Secrets chiffrés dans le datastore k3s" "$RAISON"
  non_verifiable 10 "Audit log de l'API server actif" "$RAISON"
fi

ADMIN="$(interroge clusterrolebindings '.items[]
  | select(.roleRef.kind == "ClusterRole" and .roleRef.name == "cluster-admin") | .metadata.name as $b | .subjects[]?
  | select(.name != "system:masters" and (.namespace // "") != "kube-system")
  | "\($b) -> \(.kind) \(.namespace // "-")/\(.name)"')"
controle 11 "Aucune liaison cluster-admin hors système" "$ADMIN"

# --- Indicateurs de suivi, à reporter dans le plan ----------------------------
TOTAL="$(interroge pods "[$ACTIFS] | length")"
NONROOT="$(interroge pods "[$ACTIFS"'
  | . as $p | select([conteneurs[]
      | if .securityContext.runAsNonRoot != null then .securityContext.runAsNonRoot
        else ($p.spec.securityContext.runAsNonRoot // false) end] | all(. == true))] | length')"
NB_NS="$(compte "$NS_APP")"
NB_NETPOL="$(compte "$(comm -12 <(echo "$NS_APP") <(echo "$NETPOL_OK"))")"

echo; echo "--- Indicateurs (à reporter dans PLAN-DURCISSEMENT.md) ---"
echo "Pods garantis non root      : $NONROOT / $TOTAL ($((100 * NONROOT / TOTAL)) %)"
echo "Couverture default-deny     : $NB_NETPOL / $NB_NS namespace(s)"
echo "Liaisons cluster-admin      : $(compte "$ADMIN") (hors système)"
echo
echo "SCORE : $REUSSIS / $EVALUES ($((100 * REUSSIS / EVALUES)) %)"
