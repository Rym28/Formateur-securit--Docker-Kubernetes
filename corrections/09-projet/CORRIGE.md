
# Corrigé — Atelier 09 : Projet Récapitulatif — Le Campus Summer Portal en production

> 🔒 **Confidentiel formateur.** À diffuser après la restitution uniquement. Énoncé : `labs/09-Projet-Recapitulatif/README.md` (reprise de l'ancien challenge d'intégration, Atelier 08, au format actuel le 28/11/2026, avec un PVC dynamique et un exercice 5 de sauvegarde).

Grille d'observation pendant la restitution : manifests rangés et versionnables (aucun mot de passe en clair), auto-évaluation au vert, crash-test commenté (quel objet protège quoi), lien quota ↔ LimitRange expliqué.

Le 28/11/2026, la NetworkPolicy et l'exécution non-root ont été retirées du cahier des charges : hors du programme Doussou Formation.

---

## Exercice 1 — Socle (`projet/01-socle.yaml`)

Le Secret est créé à part, jamais versionné :

```bash
kubectl create namespace campus-prod --dry-run=client -o yaml | kubectl apply -f -
kubectl create secret generic prod-db-credentials -n campus-prod --from-literal=POSTGRES_DB=campus --from-literal=POSTGRES_USER=campus --from-literal='POSTGRES_PASSWORD=ProductionSecretKey2026!' --dry-run=client -o yaml | kubectl apply -f -
```

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: prod-backend-config
  namespace: campus-prod
data:
  SPRING_PROFILES_ACTIVE: "production"
  SERVER_PORT: "8080"
  LOGGING_LEVEL_COM_OKDLAB: "INFO"
  JAVA_TOOL_OPTIONS: "-XX:MaxRAMPercentage=75"
---
apiVersion: v1
kind: ResourceQuota
metadata:
  name: prod-quota
  namespace: campus-prod
spec:
  hard:
    pods: "8"
    requests.cpu: "2"
    requests.memory: 2Gi
    limits.cpu: "4"
    limits.memory: 4Gi
---
apiVersion: v1
kind: LimitRange
metadata:
  name: prod-limits
  namespace: campus-prod
spec:
  limits:
  - type: Container
    default:
      cpu: 200m
      memory: 256Mi
    defaultRequest:
      cpu: 50m
      memory: 64Mi
```

Indice : dès qu'un quota porte sur `requests.*` et `limits.*`, tout pod **sans** ces valeurs est refusé (`must specify limits.cpu…`). Le LimitRange les fournit par défaut, notamment au pod `audit-curl` du script et aux Jobs.

---

## Exercice 2 — Base persistante (`projet/02-base.yaml`)

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: prod-postgres-pvc
  namespace: campus-prod
spec:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 1Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: campus-postgres
  namespace: campus-prod
  labels:
    app: campus-postgres
spec:
  replicas: 1
  strategy:
    type: Recreate
  selector:
    matchLabels:
      app: campus-postgres
  template:
    metadata:
      labels:
        app: campus-postgres
    spec:
      containers:
      - name: postgres
        image: postgres:16-alpine
        ports:
        - containerPort: 5432
        envFrom:
        - secretRef:
            name: prod-db-credentials
        env:
        - name: PGDATA
          value: /var/lib/postgresql/data/pgdata
        resources:
          requests:
            cpu: 100m
            memory: 256Mi
          limits:
            cpu: 250m
            memory: 512Mi
        volumeMounts:
        - name: donnees
          mountPath: /var/lib/postgresql/data
      volumes:
      - name: donnees
        persistentVolumeClaim:
          claimName: prod-postgres-pvc
---
apiVersion: v1
kind: Service
metadata:
  name: postgres
  namespace: campus-prod
spec:
  type: ClusterIP
  selector:
    app: campus-postgres
  ports:
  - port: 5432
    targetPort: 5432
```

---

## Exercice 3 — API (`projet/03-backend.yaml`)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: campus-backend
  namespace: campus-prod
  labels:
    app: campus-backend
spec:
  replicas: 2
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  selector:
    matchLabels:
      app: campus-backend
  template:
    metadata:
      labels:
        app: campus-backend
    spec:
      containers:
      - name: campus-backend
        image: regaieg/campus:backend-1.0.0
        ports:
        - containerPort: 8080
        envFrom:
        - configMapRef:
            name: prod-backend-config
        env:
        - name: SPRING_DATASOURCE_URL
          value: "jdbc:postgresql://postgres:5432/campus"
        - name: SPRING_DATASOURCE_USERNAME
          valueFrom:
            secretKeyRef:
              name: prod-db-credentials
              key: POSTGRES_USER
        - name: SPRING_DATASOURCE_PASSWORD
          valueFrom:
            secretKeyRef:
              name: prod-db-credentials
              key: POSTGRES_PASSWORD
        startupProbe:
          httpGet:
            path: /actuator/health/liveness
            port: 8080
          periodSeconds: 5
          failureThreshold: 36
        readinessProbe:
          httpGet:
            path: /actuator/health
            port: 8080
          periodSeconds: 5
        livenessProbe:
          httpGet:
            path: /actuator/health/liveness
            port: 8080
          periodSeconds: 10
        resources:
          requests:
            cpu: 150m
            memory: 256Mi
          limits:
            cpu: 400m
            memory: 512Mi
---
apiVersion: v1
kind: Service
metadata:
  name: campus-backend
  namespace: campus-prod
spec:
  type: ClusterIP
  selector:
    app: campus-backend
  ports:
  - port: 8080
    targetPort: 8080
```

Ce qui manque au backend du chart de l'Atelier 08 : le ConfigMap de production (`envFrom`), le Secret `prod-db-credentials` et les ressources du cahier des charges.

---

## Exercice 4 — Frontend et validation (`projet/04-frontend.yaml`)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: campus-frontend
  namespace: campus-prod
  labels:
    app: campus-frontend
spec:
  replicas: 2
  selector:
    matchLabels:
      app: campus-frontend
  template:
    metadata:
      labels:
        app: campus-frontend
    spec:
      containers:
      - name: campus-frontend
        image: regaieg/campus:frontend-1.0.0
        ports:
        - containerPort: 8080
        resources:
          requests:
            cpu: 50m
            memory: 64Mi
          limits:
            cpu: 150m
            memory: 128Mi
---
apiVersion: v1
kind: Service
metadata:
  name: campus-frontend-svc
  namespace: campus-prod
spec:
  type: NodePort
  selector:
    app: campus-frontend
  ports:
  - port: 80
    targetPort: 8080
    nodePort: 30089
```

### Crash-test

1. Oui : les données sont sur le PV lié à `prod-postgres-pvc` ; le pod n'est qu'un processus qui les monte.
2. Le **ReplicaSet** de `campus-postgres` constate 0 pod sur 1 et en recrée un ; le **scheduler** le place sur le nœud du volume (volume `local-path` attaché à un nœud) ; le **kubelet** remonte le **PVC** ; le **Service** `postgres` met à jour ses endpoints quand le pod est prêt ; le backend se reconnecte (pool HikariCP).
3. Oui, sur l'API seulement : pendant la reconstruction de la base (10 à 30 secondes), les appels `/api/` échouent ; la page du frontend, elle, reste servie. Les sondes `readiness` du backend peuvent le retirer brièvement du Service.

---

## Exercice 5 — Sauvegarde planifiée (`projet/05-sauvegarde.yaml`)

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: campus-sauvegarde
  namespace: campus-prod
  labels:
    app: campus-sauvegarde
spec:
  schedule: "0 2 * * *"
  concurrencyPolicy: Forbid
  successfulJobsHistoryLimit: 3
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
            image: postgres:16-alpine
            command:
            - sh
            - -c
            - pg_dump -h postgres -U "$POSTGRES_USER" "$POSTGRES_DB" | gzip | wc -c
            envFrom:
            - secretRef:
                name: prod-db-credentials
            env:
            - name: PGPASSWORD
              valueFrom:
                secretKeyRef:
                  name: prod-db-credentials
                  key: POSTGRES_PASSWORD
```

```bash
kubectl apply -f projet/05-sauvegarde.yaml
kubectl create job sauvegarde-test -n campus-prod --from=cronjob/campus-sauvegarde
kubectl logs job/sauvegarde-test -n campus-prod
kubectl describe resourcequota prod-quota -n campus-prod
```

1. Le CronJob ne déclare pas de `resources` : le **LimitRange** `prod-limits` lui affecte `requests` (50m / 64Mi) et `limits` (200m / 256Mi) à la création du pod, ce qui le rend acceptable pour le quota.
2. Pendant la sauvegarde : 6 pods (2 backend, 2 frontend, 1 base, 1 sauvegarde). Une fois le Job terminé, son pod `Completed` n'est plus compté : 5.

---

## Pour aller plus loin — Helm

`values-prod.yaml` :

```yaml
environment: production
backend:
  replicaCount: 2
frontend:
  replicaCount: 2
  service:
    nodePort: 30091
backup:
  enabled: true
  schedule: "0 2 * * *"
```

```bash
helm install campus-prod labs/08-Helm/campus-chart -n campus-prod-helm --create-namespace -f values-prod.yaml --set database.password='ProductionSecretKey2026!'
```

Le chart ne couvre pas : le PVC (base en `emptyDir`), le ResourceQuota et le LimitRange. On les ajoute comme le CronJob de l'Atelier 08 : un template par objet, activé par une valeur (`persistence.enabled`, `quota.enabled`…).
