# Corrigé — Atelier 13 : Audits réguliers, vulnérabilités et mises à jour

> **Confidentiel formateur.** Ne pas diffuser avant la fin de l'atelier, ne pas y renvoyer depuis un énoncé.

---

## 1. Conduite de l'atelier (50 min)

| Temps | Séquence | À surveiller |
| :---: | :--- | :--- |
| 0 – 2 | Étape 0 | Lancer le bloc **avant** toute explication : le scan Trivy (base Java comprise) et l'image `alpine/k8s` (environ 320 Mo) se chargent pendant l'exercice 1 |
| 2 – 15 | Exercice 1 | Le `diff` avant / après est le moment clé : mesurer, corriger, remesurer |
| 15 – 21 | Exercice 2 | Ne pas lire toute la sortie : section 2 seulement |
| 21 – 33 | Exercice 3 | Faire lancer la sonde et `set image` dans le **même** collage, sinon la sonde finit avant |
| 33 – 40 | Exercice 4, étapes 1 et 2 | Étape 3 facultative : en démonstration au vidéoprojecteur |
| 40 – 50 | Exercice 5 | Intervenir après 5 min de blocage : annexe de l'énoncé |

**En retard à 25 min :** exercice 2 en démonstration, exercice 4 réduit au tableau des règles et à la sauvegarde, dérive (exercice 5, étape 3) montrée par vous.
**En avance :** montée de version de k3s, puis correction de `daemon.json`.

---

## 2. Réponses attendues

### Exercice 1

1. **Non**, le Campus ne respecte pas ces règles : backend en root, jeton du compte `default` monté, aucune NetworkPolicy. kube-bench classe ces contrôles en « manuel » parce que la réponse dépend du contexte (Falco a besoin d'être privilégié, par exemple). C'est le rôle de l'audit de l'exercice 5 et du script de l'atelier 14.
2. **Non.** Exemples acceptables : `1.2.9` EventRateLimit (demande un fichier de réglage, utile surtout sur un cluster partagé) ; `1.2.11` AlwaysPullImages (rend le registre indispensable à chaque démarrage de pod). Il faut écrire : le contrôle, la raison, qui accepte, la date de réexamen.
3. Le chiffrement des Secrets, pour cette équipe : une sauvegarde volée suffit. `FAIL` / `WARN` dit seulement si l'outil sait conclure, **pas** la gravité. À retenir : le niveau de l'outil n'est pas votre priorité.

### Exercice 2

1. **Non.** `docker ps` ne montre aucun conteneur du Campus : k3s utilise son propre containerd (`sudo k3s crictl ps`).
2. Réponse ouverte. Proposition : `live-restore` d'abord (faible risque, incompatible avec Swarm), puis `no-new-privileges` (tester les images qui utilisent `sudo` ou `setuid`). `icc: false` demande de vérifier qu'aucun conteneur ne dépend du réseau `bridge` par défaut ; les réseaux créés par Compose ne sont pas touchés.

### Exercice 3

**Étape 1**

1. Le **frontend** est le plus exposé ; le **backend** est atteint à travers lui et contient le code et les bibliothèques Java, donc souvent le plus de CVE exploitables. PostgreSQL est aussi exposé (NodePort 30432) : fermer ce port se fait en une minute et réduit le risque **avant** tout correctif. Accepter tout ordre argumenté par l'exposition, refuser un ordre fondé sur le seul nombre de CVE.
2. Backend et frontend : images **de l'équipe**, donc reconstruire sur une image de base à jour et monter les bibliothèques (le pipeline). PostgreSQL : image **tierce**, donc prendre la version corrective suivante, sans changer de version majeure.

**Étape 2**

1. Son volume est un `emptyDir` : le pod remplacé perd **toutes** les données. De plus, deux PostgreSQL tourneraient brièvement en même temps. Il faut un volume persistant, une stratégie `Recreate` (ou un StatefulSet) et une sauvegarde.
2. Le pipeline : après le build et le scan, il récupère le digest poussé et le passe au déploiement (atelier 12). Pour les images tierces, un outil comme Renovate ouvre une pull request. Sans cela, épingler par digest **fige les failles**.

### Exercice 4

1. Réponse propre à leur production. Méthode : (mineure stable − mineure installée) = nombre de montées successives. Exemple du lab : la stable était `v1.37.3+k3s1` au moment de la rédaction (10/12/2026), soit **cinq** montées depuis 1.32. La branche 1.32 n'est plus maintenue en amont : le dire clairement, c'est une action de leur plan.
2. Réponse propre à leur production. Une sauvegarde jamais restaurée n'est pas une sauvegarde : viser une restauration d'essai par trimestre.

**Restaurer sur le lab (si la question est posée)** : `sudo systemctl stop k3s`, remettre `state.db` en place et **supprimer** `state.db-wal` et `state.db-shm`, remettre `token`, `cred/` et `tls/`, puis `sudo systemctl start k3s`. À ne faire qu'en démonstration, sur votre propre machine.

### Exercice 5

1. Personne. Trois pistes : Loki (atelier 11) collecte les journaux du pod, et une règle d'alerte porte sur `{namespace="audit"} |= "ALERTE"` ; un appel au webhook en fin de script ; ou faire **échouer** le Job s'il y a une alerte, et alerter sur les Jobs en échec.
2. L'**audit log** de l'API server (atelier 11) : il enregistre la création et la suppression du `ClusterRoleBinding`. L'audit nocturne est une photographie, l'audit log est un film : il faut les deux.

---

## 3. `audit-nocturne.yaml` complété

```yaml
# Atelier 13 — Audit nocturne (corrigé)
apiVersion: v1
kind: Namespace
metadata:
  name: audit
  labels:
    # Le namespace d'audit applique lui-même le profil le plus strict
    pod-security.kubernetes.io/enforce: restricted
    pod-security.kubernetes.io/enforce-version: latest
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: auditeur
  namespace: audit
# Ce compte DOIT parler à l'API : son jeton reste monté (valeur par défaut)
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: audit-lecture
rules:
  # Lire les pods de tous les namespaces (contrôles root et images)
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list"]
  # Lire les liaisons de rôles à l'échelle du cluster (contrôle cluster-admin)
  - apiGroups: ["rbac.authorization.k8s.io"]
    resources: ["clusterrolebindings"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: audit-lecture
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: audit-lecture
subjects:
  - kind: ServiceAccount
    name: auditeur
    namespace: audit
---
apiVersion: batch/v1
kind: CronJob
metadata:
  name: audit-nocturne
  namespace: audit
spec:
  schedule: "0 2 * * *"                    # chaque nuit à 2 h 00
  timeZone: "Europe/Paris"
  concurrencyPolicy: Forbid             # jamais deux audits en parallèle
  successfulJobsHistoryLimit: 7      # une semaine de rapports conservés
  failedJobsHistoryLimit: 3
  jobTemplate:
    spec:
      backoffLimit: 1
      activeDeadlineSeconds: 300     # un audit bloqué est tué au bout de 5 min
      template:
        spec:
          serviceAccountName: auditeur
          restartPolicy: Never
          securityContext:
            runAsNonRoot: true
            runAsUser: 65534         # utilisateur « nobody »
            runAsGroup: 65534
            seccompProfile:
              type: RuntimeDefault
          containers:
            - name: audit
              image: alpine/k8s:1.32.3   # kubectl 1.32 + jq, version épinglée
              env:
                - name: HOME             # kubectl écrit son cache dans $HOME/.kube
                  value: /tmp
              command: ["/bin/sh", "-c"]
              args:
                - |
                  # Un droit manquant doit faire ÉCHOUER l'audit, pas le rendre muet
                  set -euo pipefail
                  echo "=== Audit nocturne du $(date -u +%Y-%m-%dT%H:%M:%SZ) ==="
                  echo "--- 1. Liaisons cluster-admin (hors system:masters et kube-system) ---"
                  kubectl get clusterrolebindings -o json | jq -r '
                    .items[] | select(.roleRef.name == "cluster-admin") | .metadata.name as $b
                    | .subjects[]? | select(.name != "system:masters" and (.namespace // "") != "kube-system")
                    | "  ALERTE \($b) -> \(.kind) \(.namespace // "-")/\(.name)"'
                  echo "--- 2. Conteneurs sans runAsNonRoot (hors kube-system) ---"
                  kubectl get pods -A -o json | jq -r '
                    .items[] | select(.metadata.namespace != "kube-system") | . as $p
                    | .spec.containers[]
                    | (if .securityContext.runAsNonRoot != null then .securityContext.runAsNonRoot
                       else ($p.spec.securityContext.runAsNonRoot // false) end) as $nr
                    | select($nr != true)
                    | "  ALERTE \($p.metadata.namespace)/\($p.metadata.name) conteneur \(.name)"'
                  echo "--- 3. Images sans digest (hors kube-system) ---"
                  kubectl get pods -A -o json | jq -r '
                    [.items[] | select(.metadata.namespace != "kube-system") | .spec.containers[].image]
                    | unique[] | select(contains("@sha256:") | not) | "  ALERTE \(.)"'
                  echo "=== Fin de l'audit ==="
              securityContext:
                allowPrivilegeEscalation: false
                readOnlyRootFilesystem: true
                capabilities:
                  drop: ["ALL"]
              resources:
                requests:
                  cpu: 50m
                  memory: 64Mi
                limits:
                  cpu: 200m
                  memory: 256Mi
              volumeMounts:
                - name: tmp
                  mountPath: /tmp
          volumes:
            - name: tmp
              emptyDir:
                sizeLimit: 50Mi
```

Points à vérifier dans les copies :

* pas de joker `*`, pas de `watch` ni de `secrets` (inutiles ici) ;
* `clusterrolebindings` et non `rolebindings` ;
* `automountServiceAccountToken` **non** désactivé : ce pod doit parler à l'API. C'est l'exception qui confirme la règle de l'atelier 06 ;
* `set -euo pipefail` (déjà fourni) : sans lui, un droit manquant donnerait un rapport **vide**, donc faussement rassurant. À faire remarquer.

---

## 4. Pièges fréquents

| Symptôme | Cause | Solution |
| :--- | :--- | :--- |
| kube-bench : presque tout en `FAIL` | pas de ligne « Running kube-apiserver » dans le journal, ou lancement sans `sudo` | redémarrer k3s, relancer avec `sudo` |
| k3s ne redémarre pas après `30-cis.yaml` | indentation, argument mal écrit | supprimer le fichier, `sudo systemctl restart k3s` |
| L'audit log de l'atelier 11 a disparu | `kube-apiserver-arg:` sans le `+` | remettre `kube-apiserver-arg+:` dans **chaque** fichier de `config.yaml.d/` |
| Trivy : `TOOMANYREQUESTS` | limite du registre qui distribue la base | attendre, ou scanner image par image |
| La sonde affiche quelques `000` | requêtes reçues pendant l'arrêt d'un pod | normal, expliqué dans l'énoncé (`preStop`) |
| Job d'audit sans pod | PSA `restricted` : champ du `securityContext` oublié | `kubectl describe job audit-1 -n audit` |
| Campus refusé à l'étape 0 | PSA ou Gatekeeper des ateliers 07 et 08 | encadré « Repartez de zéro » |

## 5. À vérifier avant la session

* **L'atelier n'a pas été déroulé de bout en bout sur un cluster.** Faire un passage complet sur une VM `lab`, en notant les compteurs kube-bench et docker-bench et la durée du scan Trivy.
* Versions relevées en ligne le 10/12/2026 : kube-bench `v0.17.0`, docker-bench-security `v1.6.1`, system-upgrade-controller `v0.21.1`, k3s `v1.32.13+k3s1`.
* Faire la montée de version facultative sur une machine d'essai avant de la proposer.
