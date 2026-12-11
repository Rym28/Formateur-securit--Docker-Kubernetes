
# Corrigé — Atelier 08 : Helm — Packager et livrer le Campus Summer Portal

> 🔒 **Confidentiel formateur.** À diffuser en fin d'atelier uniquement. Énoncé : `labs/08-Helm/README.md`. Chart : `labs/08-Helm/campus-chart` (vérifié avec `helm lint` et `helm template`, Helm 3.17).

---

## Exercice 1 — Découvrir le chart du Campus

### Étape 1 — Installer Helm

`helm version` affiche `version.BuildInfo{Version:"v3.x.y", …}`. Helm 3 n'a plus de composant serveur (Tiller) : c'est un client qui parle à l'API Server avec le kubeconfig, comme `kubectl`.

### Étape 2 — Structure du chart

1. `replicas: {{ .Values.backend.replicaCount }}` ; valeur par défaut `2`, dans `values.yaml`, sous `backend.replicaCount`.
2. `version` : version du **paquet** (le chart), à incrémenter à chaque modification des templates. `appVersion` : version de l'**application** déployée (ici `1.0.0`), purement informative.
3. Le mot de passe serait lisible par toute personne ayant accès au dépôt Git et à son historique. En pratique : `--set database.password=…` à l'installation, un fichier de valeurs non versionné, ou un Secret géré hors du chart (coffre-fort externe).

### Étape 3 — Générer les manifests

1. **7 objets** : Secret `campus-db-credentials`, Services `postgres`, `campus-backend`, `campus-frontend-svc`, Deployments `campus-postgres`, `campus-backend`, `campus-frontend`. Ce sont les objets des Ateliers 03 (base, backend), 04 (Services) et 05 (Secret).
2. Remplacée par les 5 étiquettes communes (`app.kubernetes.io/part-of`, `instance`, `managed-by: Helm`, `helm.sh/chart`, `environment`), indentées de 4 espaces. Un seul endroit à modifier pour tous les objets : pas d'oubli ni d'incohérence.
3. Dans le Deployment `campus-backend` : `replicas: 2` devient `replicas: 4`.

---

## Exercice 2 — Installer le Campus en une commande

### Étape 2 — Observer la release

1. `STATUS: deployed`, `REVISION: 1`.
2. `kubectl get deployment,pods,service -n campus-helm` (ou `kubectl get all -n campus-helm`) ; `-w` pour suivre. Comptez environ 1 minute pour l'API.
3. `app.kubernetes.io/managed-by=Helm` : `kubectl get all -n campus-helm -l app.kubernetes.io/managed-by=Helm`.

### Étape 3 — Ouvrir le portail

1. Oui. Navigateur → NodePort `30090` → Service `campus-frontend-svc` → pods `campus-frontend` (Nginx) → `/api/` vers le Service `campus-backend` → pods `campus-backend` → Service `postgres` → pod `campus-postgres` ; identifiants lus dans le Secret `campus-db-credentials`.
2. Un NodePort est **global au cluster** : `30088` est déjà pris par `campus-frontend-svc` de `campus-dev` (Atelier 04). Deux Services ne peuvent pas réserver le même NodePort, même dans des namespaces différents. `30089` est réservé à `campus-prod` (Atelier 09).

---

## Exercice 3 — Mettre à jour et revenir en arrière

### Étape 1 — Fichier de valeurs

1. 3 pods `campus-backend` (et 3 `campus-frontend`). Pas d'interruption : `RollingUpdate` avec `maxUnavailable: 0` dans le template du backend (Atelier 03) ; pour une simple montée en charge, aucun pod existant n'est d'ailleurs remplacé.
2. `helm get values` n'affiche que les valeurs **fournies par l'utilisateur** (le fichier). Les autres viennent du `values.yaml` du chart (`helm get values campus -n campus-helm --all` affiche le tout).

### Étape 2 — Livraison défectueuse

1. Nouveau pod en `ErrImagePull` puis `ImagePullBackOff`. Le portail reste disponible : `maxUnavailable: 0` garde les 3 anciens pods tant que le nouveau n'est pas prêt.
2. 3 révisions : `1 Install complete`, `2 Upgrade complete`, `3 Upgrade complete`. Statuts : 1 et 2 `superseded`, 3 `deployed`.
3. Sans `--wait`, Helm vérifie seulement que l'API Server a **accepté** les objets, pas que les pods démarrent. `--wait --timeout 3m` attend que les ressources soient prêtes (révision `failed` sinon) ; `--atomic` revient en plus automatiquement en arrière.

### Étape 3 — Rollback

1. Révision **4**, `Rollback to 2` : Helm rejoue les manifests de la révision 2 (image `backend-1.0.0`, 3 réplicas) sous un nouveau numéro, l'historique n'est jamais réécrit.
2. `kubectl rollout status deployment/campus-backend -n campus-helm`, `kubectl get pods -n campus-helm -l app=campus-backend`, `kubectl get deployment campus-backend -n campus-helm -o jsonpath="{.spec.template.spec.containers[0].image}"`.

---

## Exercice 4 — Ajouter la sauvegarde au chart

### Étape 2 — Template

1. `???1` → `{{- if .Values.backup.enabled }}` ; `???2` → `{{ .Values.backup.schedule | quote }}` ; `???3` → `{{ .Values.database.image }}`.
2. `{{- if }}` ouvre un bloc que `{{- end }}` doit fermer ; sans lui, `helm lint` échoue (`unexpected EOF`).

Template complet attendu (`campus-chart/templates/sauvegarde-cronjob.yaml`, en-tête de commentaires omis) :

```yaml
{{- if .Values.backup.enabled }}
apiVersion: batch/v1
kind: CronJob
metadata:
  name: campus-sauvegarde
  labels:
    app: campus-sauvegarde
    {{- include "campus.labels" . | nindent 4 }}
spec:
  schedule: {{ .Values.backup.schedule | quote }}
  concurrencyPolicy: Forbid
  successfulJobsHistoryLimit: 3
  failedJobsHistoryLimit: 1
  jobTemplate:
    metadata:
      labels:
        app: campus-sauvegarde
    spec:
      backoffLimit: 1
      template:
        metadata:
          labels:
            app: campus-sauvegarde
        spec:
          restartPolicy: OnFailure
          containers:
          - name: campus-sauvegarde
            image: {{ .Values.database.image }}
            command:
            - sh
            - -c
            - pg_dump -h postgres -U "$POSTGRES_USER" "$POSTGRES_DB" | gzip | wc -c
            envFrom:
            - secretRef:
                name: campus-db-credentials
            env:
            - name: PGPASSWORD
              valueFrom:
                secretKeyRef:
                  name: campus-db-credentials
                  key: POSTGRES_PASSWORD
            resources:
              requests:
                cpu: 50m
                memory: 32Mi
              limits:
                cpu: 200m
                memory: 64Mi
{{- end }}
```

### Étape 3 — Vérifier puis activer

1. 7 objets sans la sauvegarde, **8** avec (`cronjob.batch/campus-sauvegarde created (dry run)`).
2. `kubectl get cronjob -n campus-helm`, `kubectl get jobs -n campus-helm -l app=campus-sauvegarde`, `kubectl logs job/<nom> -n campus-helm` : un nombre d'octets, quelques milliers (base de démonstration).
3. `helm template` vérifie la syntaxe des templates et produit du YAML ; `kubectl apply --dry-run=client` valide en plus chaque objet contre le **schéma de l'API** (champs inconnus, types).

### Étape 4 — Désinstaller

1. Les 8 objets de la release (et les Jobs et pods créés par le CronJob, supprimés en cascade). Helm conserve l'inventaire de chaque révision dans un Secret `sh.helm.release.v1.campus.vN` du namespace ; il le supprime aussi.
2. `--create-namespace` crée le namespace mais ne l'enregistre pas dans la release : Helm ne supprime jamais un namespace qu'il n'a pas listé dans ses objets.

Historique attendu avant la désinstallation : révisions 1 (install), 2 (montée en charge), 3 (image erronée), 4 (rollback vers 2), 5 (sauvegarde activée).
