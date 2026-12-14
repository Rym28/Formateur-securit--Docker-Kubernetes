# Corrigé — Atelier 07bis : Pods durcis et NetworkPolicies (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (85 min, version mission : environ 5 minutes de plus que l'atelier 07)** : Étape 0 : 3 · Ex. 1 évasion : 10 · Ex. 2 PSA baseline : 12 · Ex. 3 Campus restricted : 20 · Ex. 4 NetworkPolicies : 30 · marge : 5.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 a) enquête | les trois réglages dangereux | `privileged: true` (tous les pouvoirs du noyau), `hostPID: true` (voit et entre dans les processus du nœud), `hostPath: /` monté sur `/noeud` (tout le disque du nœud) |
| 1 b) mission | preuves 2 et 3 | `id -un` (ou `whoami`) → `root` ; `grep -c …` → `1` |
| 2 a) prédiction | pods refusés par `restricted` | les pods du Campus de départ : root, pas de `securityContext`, capabilities non retirées, pas de seccomp ; et `evasion` |
| 2 b) prédiction | le pod d'évasion est-il accepté ? | **non** : `hostPID`, `hostPath`, `privileged` |
| 3 c) prédiction | `test-nu` est-il accepté ? | **non** : même un pod banal doit déclarer `runAsNonRoot`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `seccompProfile` |
| 4 b) prédiction | les intrus joignent-ils la base ? | **oui, les deux** : un namespace ne sépare pas le réseau |
| 4 c) prédiction | le Campus répond-il après le socle ? | **non** : tout est fermé, y compris les flux du Campus |

> *À dire (prédiction 4 b) :* « Le namespace pirate ne change rien : sans règle réseau, un namespace range, il ne protège pas. »

### Animer la version mission

* Enquête 1 a) : faire lire le manifest **avant** de le créer, et lister les trois réglages au tableau.
* Prédictions : les faire écrire avant chaque commande, puis comparer à voix haute ; la plus souvent fausse est la 4 b).

---

## Exercice 1 : S'évader d'un pod

### Corrigé étape par étape

#### a) Repérer les réglages dangereux d'un pod, puis le créer.

```bash
cat manifests/pod-evasion.yaml
kubectl apply -f manifests/pod-evasion.yaml
kubectl wait --for=condition=Ready pod/evasion -n campus --timeout=90s
```

#### b) Prouver qu'avec ce pod, on sort du conteneur.

```bash
kubectl exec -n campus evasion -- nsenter -t 1 -a -- hostname
kubectl exec -n campus evasion -- nsenter -t 1 -a -- id -un
kubectl exec -n campus evasion -- grep -c client-key-data /noeud/etc/rancher/k3s/k3s.yaml
```

Trous complétés : `kubectl exec -n campus evasion -- nsenter -t 1 -a -- id -un` ; `kubectl exec -n campus evasion -- grep -c client-key-data /noeud/etc/rancher/k3s/k3s.yaml`

Résultat : `lab`, `root`, `1`. Depuis un pod, vous êtes root sur le nœud.

Réponses :
1. Tout titulaire de `create pods` (ou de Deployments) dans un namespace sans Pod Security : oui, il pourrait créer ce pod.
   > *À dire :* « Pouvoir créer un pod privilégié, c'est pouvoir devenir root sur le nœud. Le droit « créer un pod » est donc un droit d'administrateur, s'il n'y a pas de garde-fou. »

### Ce que démontre l'exercice : une chaîne de risques

| Maillon | Réglage du pod | Ce qu'il donne à l'attaquant | Preuve dans l'exercice |
| :--- | :--- | :--- | :--- |
| 1. Voir le nœud | `hostPID: true` | les processus du **nœud**, dont le processus 1 | `nsenter -t 1` trouve sa cible |
| 2. Agir sur le nœud | `privileged: true` | toutes les capabilities, aucun filtre seccomp : le droit d'entrer dans les espaces de noms du nœud | `nsenter -t 1 -a -- hostname` affiche `lab`, `id -un` affiche `root` |
| 3. Lire le disque du nœud | `hostPath: /` (monté sur `/noeud`) | tout le système de fichiers de l'hôte, en lecture et en écriture | `/noeud/etc/rancher/k3s/k3s.yaml` est lisible |
| 4. Prendre le cluster | (conséquence) | le kubeconfig d'administration du cluster (`client-key-data`) : un accès `cluster-admin` | `grep -c client-key-data` affiche `1` |

Un seul réglage ne suffit pas toujours ; les trois ensemble suppriment toute isolation entre le conteneur et le nœud. D'où l'exercice 2 : le profil `baseline` refuse chacun d'eux (`hostPID`, `privileged`, `hostPath`).

> *À dire :* « Voir, agir, lire, puis prendre le cluster : quatre maillons, et chacun est une ligne du YAML. Casser un seul maillon suffit à arrêter l'attaque ; Pod Security les casse tous. »

---

## Exercice 2 : Interdire les pods dangereux

### Corrigé étape par étape

#### a) Poser une première barrière sur le namespace : simuler le profil strict, bloquer au niveau de base, avertir au niveau strict.

```bash
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=baseline
kubectl label --overwrite ns campus pod-security.kubernetes.io/warn=restricted
```

> *À dire, commande par commande :*
> * `kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted` : « On pose une étiquette sur le namespace `campus`, mais pour de faux : `--dry-run=server` demande à l'API de faire le calcul sans rien enregistrer. Elle répond : voici les pods qui seraient refusés si on passait au profil strict. On mesure avant de toucher. `--overwrite` : si l'étiquette existe déjà, on la remplace. »
> * `kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=baseline` : « Cette fois, c'est pour de vrai. `enforce` veut dire bloquer, `baseline` est le profil de base : plus de pod privilégié, plus d'accès aux processus ni au disque du nœud. Exactement les trois réglages du pod d'évasion. Les pods déjà lancés continuent : la règle joue à la création. »
> * `kubectl label --overwrite ns campus pod-security.kubernetes.io/warn=restricted` : « Une deuxième étiquette, sur le même namespace. `warn` veut dire avertir sans bloquer, au profil strict. À chaque création, Kubernetes dira ce qui manque pour être conforme. C'est la liste de travail de l'exercice 3. »
> * En résumé : « Une étiquette = un mode et un profil. On peut en poser plusieurs : bloquer au minimum, avertir au strict. »

Trous complétés : `kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=baseline`

#### b) Vérifier que le pod d'évasion ne peut plus être créé.

```bash
kubectl delete pod evasion -n campus --grace-period=1
kubectl apply -f manifests/pod-evasion.yaml
```

Résultat : la simulation affiche `Warning: existing pods in namespace "campus" violate…` avec la liste des pods non conformes ; le passage en `baseline` signale le pod `evasion` ; `pods "evasion" is forbidden: violates PodSecurity "baseline:latest": host namespaces (hostPID=true), hostPath volumes…`.

### Ce que démontre l'exercice : une barrière posée sur le namespace

| Maillon | Réglage | Ce qu'il change | Preuve dans l'exercice |
| :--- | :--- | :--- | :--- |
| 1. Mesurer avant d'agir | `--dry-run=server` | l'API calcule les pods qui seraient refusés, sans rien modifier | `Warning: existing pods … violate…` |
| 2. Bloquer le dangereux | étiquette `enforce=baseline` | refuse à la création `hostPID`, `privileged`, `hostPath` : les trois maillons de l'exercice 1 | `pods "evasion" is forbidden: violates PodSecurity "baseline:latest"` |
| 3. Préparer la suite | étiquette `warn=restricted` | avertit pour ce que le profil strict refuserait, sans bloquer | les `Warning` à chaque création |
| 4. Limite | (règle d'admission) | les pods **déjà lancés** ne sont pas arrêtés : la règle joue à la création | le pod `evasion` tourne jusqu'à sa suppression |

Le droit « créer un pod » n'est plus un droit d'administrateur : une seule étiquette sur le namespace casse toute la chaîne de l'exercice 1.

> *À dire :* « Simuler, bloquer le minimum, avertir pour le strict : on durcit par étapes, sans casser la production. »

---

## Exercice 3 : Passer le Campus en `restricted`

### Corrigé étape par étape

#### a) Écrire le bloc de sécurité que le profil strict exige, puis déployer la base et le frontend durcis.

Fichier complet (`solutions/backend-durci.yaml`) :

```yaml
# Atelier 07 : campus-backend conforme au profil « restricted »
apiVersion: v1
kind: ServiceAccount
metadata:
  name: campus-backend
  namespace: campus
automountServiceAccountToken: false
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: campus-backend
  namespace: campus
  labels:
    app.kubernetes.io/name: campus-backend
    tier: backend
spec:
  replicas: 1
  selector:
    matchLabels:
      app.kubernetes.io/name: campus-backend
  template:
    metadata:
      labels:
        app.kubernetes.io/name: campus-backend
        tier: backend
    spec:
      serviceAccountName: campus-backend
      automountServiceAccountToken: false
      securityContext:
        runAsNonRoot: true
        runAsUser: 10001
        runAsGroup: 10001
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: backend
          image: regaieg/campus:backend-1.0.0
          ports:
            - containerPort: 8080
          envFrom:
            - configMapRef:
                name: campus-backend-config
          env:
            - name: SPRING_DATASOURCE_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: campus-postgres-secret
                  key: POSTGRES_PASSWORD
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities:
              drop: ["ALL"]
          resources:
            requests:
              cpu: 250m
              memory: 384Mi
            limits:
              cpu: "1"
              memory: 768Mi
          readinessProbe:
            httpGet:
              path: /actuator/health/readiness
              port: 8080
            initialDelaySeconds: 20
            periodSeconds: 10
          volumeMounts:
            - name: tmp
              mountPath: /tmp          # seul dossier inscriptible
      volumes:
        - name: tmp
          emptyDir: {}
```

```bash
grep -c '???' manifests/backend-durci.yaml
kubectl apply -f manifests/postgres-durci.yaml -f manifests/frontend-durci.yaml
kubectl rollout status deployment/campus-postgres -n campus --timeout=120s
```

> *À dire, commande par commande :*
> * `grep -c '???' manifests/backend-durci.yaml` : « On compte les trous qui restent. `0` : le fichier est complet, on peut avancer. »
> * `kubectl apply -f manifests/postgres-durci.yaml -f manifests/frontend-durci.yaml` : « Deux fichiers en une commande : la base et le frontend, déjà durcis pour vous. Ils servent de modèle au backend que vous venez d'écrire. »
> * `kubectl rollout status deployment/campus-postgres …` : « On attend que la nouvelle base soit prête. Le backend en a besoin : à son démarrage, il y recrée ses tables. »

#### b) Déployer le backend durci, et prouver qu'il ne tourne pas en root, qu'il ne peut pas écrire, et que le Campus répond.

```bash
kubectl apply -f manifests/backend-durci.yaml
kubectl rollout status deployment/campus-backend -n campus --timeout=240s
kubectl exec -n campus deploy/campus-backend -- id -u
kubectl exec -n campus deploy/campus-backend -- touch /app/pirate
curl -s -i localhost:30080/api/dashboard | head -1
```

> *À dire, commande par commande :*
> * `kubectl apply -f manifests/backend-durci.yaml` : « On remplace le backend par votre version durcie. Kubernetes recrée ses pods avec le nouveau bloc `securityContext`. »
> * `kubectl rollout status deployment/campus-backend …` : « On attend la fin du remplacement. S'il bloque, c'est souvent un réglage du bloc : le pod ne démarre pas. »
> * `kubectl exec … -- id -u` : « Preuve 1 : on demande au backend qui il est. `10001` : pas root. Un attaquant qui entre par l'application n'a que les droits de ce compte. »
> * `kubectl exec … -- touch /app/pirate` : « Preuve 2 : on essaie d'écrire dans le code. `Read-only file system` : impossible de modifier l'application ou d'y déposer un outil. »
> * `curl -s -i localhost:30080/api/dashboard | head -1` : « Preuve 3, la plus importante : le Campus répond toujours, `200`. La sécurité n'a rien cassé. »

#### c) Verrouiller le namespace au profil strict, puis voir ce qui arrive à un pod ordinaire.

```bash
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
kubectl run test-nu -n campus --image=busybox:1.37 -- sleep 60
```

> *À dire, commande par commande :*
> * `kubectl label --dry-run=server … enforce=restricted` : « La même simulation qu'à l'exercice 2. Cette fois, plus aucun avertissement : tous les pods du Campus sont conformes. On peut verrouiller sans risque. »
> * `kubectl label --overwrite … enforce=restricted` : « On verrouille pour de vrai : le namespace passe du profil de base au profil strict. »
> * `kubectl run test-nu …` : « On essaie un pod ordinaire, sans bloc de sécurité. Refusé : dans `campus`, seul un pod durci peut maintenant entrer. »

#### d) Comprendre un piège : un Deployment non conforme est accepté, mais aucun de ses pods ne démarre.

```bash
kubectl create deployment test-deploy -n campus --image=busybox:1.37 -- sleep 60
kubectl get deployment test-deploy -n campus
kubectl get events -n campus | grep FailedCreate
kubectl delete deployment test-deploy -n campus
```

> *À dire, commande par commande :*
> * `kubectl create deployment test-deploy …` : « Même pod non conforme, mais dans un Deployment. Surprise : il est accepté. Pod Security contrôle les **pods**, pas les Deployments. »
> * `kubectl get deployment test-deploy -n campus` : « `0/1` : le Deployment existe, mais aucun pod ne tourne. »
> * `kubectl get events -n campus | grep FailedCreate` : « L'explication est dans les événements : chaque création de pod est refusée. C'est là qu'il faut regarder, pas dans le message de `kubectl apply`. »
> * `kubectl delete deployment test-deploy -n campus` : « On fait le ménage. »


Résultat : `10001`, puis `touch: /app/pirate: Read-only file system`, puis `HTTP/1.1 200` ; `namespace/campus labeled`, puis `pods "test-nu" is forbidden: violates PodSecurity "restricted:latest"…` ; `test-deploy 0/1`, puis `FailedCreate … forbidden: violates PodSecurity "restricted:latest"…`.

Réponses :
1. Dans les événements (`FailedCreate`) et le statut du ReplicaSet, pas dans `kubectl apply`. Dans le pipeline : `kubectl rollout status --timeout` échoue, ou l'analyse statique (atelier 09) l'aurait vu avant.
   > *À dire :* « Le Deployment est accepté, mais ses pods sont refusés en silence. Il faut regarder le résultat, pas seulement la commande. »
2. Ouverte.
   > *À dire :* « Chaque namespace sans profil, c'est un endroit où un pod dangereux passe sans contrôle. »

### Ce que démontre l'exercice : le pod conforme au profil strict

| Maillon | Réglage du pod | Ce qu'il retire à l'attaquant | Preuve dans l'exercice |
| :--- | :--- | :--- | :--- |
| 1. Pas root | `runAsNonRoot: true`, `runAsUser: 10001` | un compte sans privilège, même en cas d'intrusion dans l'application | `id -u` affiche `10001` |
| 2. Pas d'écriture | `readOnlyRootFilesystem: true` | modifier le code ou déposer un outil dans l'image | `touch /app/pirate` : `Read-only file system` |
| 3. Pas de privilège en plus | `allowPrivilegeEscalation: false`, `capabilities: drop: ["ALL"]`, `seccompProfile: RuntimeDefault` | regagner des droits (`sudo`, binaire setuid), appeler les fonctions noyau dangereuses | le profil `restricted` accepte le pod |
| 4. Le service tient | (les trois maillons ensemble) | rien : l'application fonctionne | `HTTP/1.1 200` |
| 5. Le verrou | étiquette `enforce=restricted` | tout pod sans ce bloc est refusé ; un Deployment est accepté, mais ses pods non | `test-nu` refusé, `test-deploy 0/1` et `FailedCreate` |

Durcir le pod d'abord, verrouiller le namespace ensuite : dans l'autre ordre, le Campus s'arrêtait à son prochain redémarrage.

> *À dire :* « Pas root, pas d'écriture, pas de privilège en plus, et le Campus répond toujours. La sécurité n'a rien cassé. »

---

## Exercice 4 : Cloisonner le réseau

### Corrigé étape par étape

#### a) Placer deux pods « intrus », un dans `campus`, un dans un autre namespace (`pirate`).

```bash
kubectl apply -f manifests/intrus.yaml
kubectl wait --for=condition=Ready pod/intrus -n campus --timeout=60s
kubectl wait --for=condition=Ready pod/intrus -n pirate --timeout=60s
```

> *À dire, commande par commande :*
> * `kubectl apply -f manifests/intrus.yaml` : « Un seul fichier crée le namespace `pirate` et deux pods intrus : l'un dans `campus`, l'autre dans `pirate`. Ils jouent l'attaquant qui a déjà un pied dans le cluster. »
> * `kubectl wait … pod/intrus -n campus` puis `-n pirate` : « On attend que les deux intrus soient prêts, sinon le test dirait `fermé` pour une mauvaise raison. »

#### b) Mesurer si chaque intrus joint la base.

```bash
cat scripts/tester.sh
bash scripts/tester.sh campus campus-postgres 5432
bash scripts/tester.sh pirate campus-postgres 5432
```

> *À dire, commande par commande :*
> * `cat scripts/tester.sh` : « On lit le script avant de le lancer : il tente une connexion depuis l'intrus vers un service et un port, et affiche `OUVERT` ou `fermé`. »
> * `bash scripts/tester.sh campus campus-postgres 5432` : « L'intrus du namespace `campus` joint-il la base ? `OUVERT`. »
> * `bash scripts/tester.sh pirate campus-postgres 5432` : « Et depuis un autre namespace ? `OUVERT` aussi : sans NetworkPolicy, le réseau du cluster est plat. Les namespaces ne cloisonnent rien. »

#### c) Tout fermer (sauf le DNS), et constater l'effet sur les intrus et sur le Campus.

```bash
cat manifests/netpol-01-socle.yaml
kubectl apply -f manifests/netpol-01-socle.yaml
sleep 5
bash scripts/tester.sh pirate campus-postgres 5432
curl -s -m 10 -i http://localhost/api/dashboard | head -1
```

> *À dire, commande par commande :*
> * `cat manifests/netpol-01-socle.yaml` : « Le socle : `podSelector: {}` vise tous les pods de `campus`. Plus rien n'entre, plus rien ne sort, sauf les questions au DNS. »
> * `kubectl apply -f manifests/netpol-01-socle.yaml` : « On applique : à partir de maintenant, tout est interdit par défaut. »
> * `sleep 5` : « On laisse cinq secondes au contrôleur réseau pour poser la règle. »
> * `bash scripts/tester.sh pirate …` : « L'intrus est coupé : `fermé`. »
> * `curl -s -m 10 -i http://localhost/api/dashboard | head -1` : « Mais le Campus aussi est coupé : rien, ou une erreur `50x`. C'est normal : on a tout fermé. Maintenant, on rouvre seulement ce qui est nécessaire. `-m 10` : on n'attend pas plus de 10 secondes. »

#### d) Rouvrir seulement les flux dont le Campus a besoin, un fichier à la fois.

Fichier complet (`solutions/netpol-03-base.yaml`) :

```yaml
# Atelier 07 : le flux backend → PostgreSQL (sortie du backend ET entrée de la base)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-sortie
  namespace: campus
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: campus-backend
  policyTypes: ["Egress"]
  egress:
    - to:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: campus-postgres
      ports:
        - protocol: TCP
          port: 5432
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: postgres
  namespace: campus
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: campus-postgres
  policyTypes: ["Ingress"]
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: campus-backend
      ports:
        - protocol: TCP
          port: 5432
```

```bash
kubectl apply -f manifests/netpol-02-web.yaml
```

> *À dire, commande par commande :*
> * `kubectl apply -f manifests/netpol-02-web.yaml` : « Premier flux rouvert : Traefik vers le frontend, puis le frontend vers le backend, sur le port 8080. Rien d'autre. »

```bash
grep -c '???' manifests/netpol-03-base.yaml
kubectl apply -f manifests/netpol-03-base.yaml
```

> *À dire, commande par commande :*
> * `grep -c '???' manifests/netpol-03-base.yaml` : « `0` : votre fichier est complet. »
> * `kubectl apply -f manifests/netpol-03-base.yaml` : « Deuxième flux : le backend vers la base, port 5432. Deux règles pour un seul flux : la sortie du backend, et l'entrée de la base. »

#### e) Passer les tests d'acceptation. Votre cloisonnement est accepté si les trois tests passent (le backend redémarre d'abord, pour des connexions neuves) :

```bash
kubectl rollout restart deployment/campus-backend -n campus
kubectl rollout status deployment/campus-backend -n campus --timeout=240s
curl -s -i http://localhost/api/dashboard | head -1
bash scripts/tester.sh campus campus-postgres 5432
bash scripts/tester.sh pirate campus-postgres 5432
```

> *À dire, commande par commande :*
> * `kubectl rollout restart deployment/campus-backend …` : « On redémarre le backend : ses anciennes connexions à la base dataient d'avant les règles. Il en ouvre des neuves, qui passent par les nouvelles portes. »
> * `kubectl rollout status …` : « On attend la fin du redémarrage. »
> * `curl -s -i http://localhost/api/dashboard | head -1` : « `200` : le Campus fonctionne, avec seulement les flux autorisés. »
> * `bash scripts/tester.sh campus …` puis `pirate …` : « Les deux intrus restent `fermé`. Même dans le namespace `campus`, un pod que personne n'a autorisé ne joint pas la base. »


Résultat : `OUVERT` deux fois ; `fermé`, puis rien ou `HTTP/1.1 50x` : tout est coupé, Campus compris ; `HTTP/1.1 200`, puis `fermé` deux fois.

Réponses :
1. Une NetworkPolicy ne s'applique qu'aux pods qu'elle **sélectionne** : la sortie du backend et l'entrée de la base sont deux décisions sur deux pods ; en default-deny, il faut ouvrir les deux.
   > *À dire :* « Il faut une porte de sortie chez l'un, et une porte d'entrée chez l'autre. Une seule ne suffit pas, comme pour un appel : il faut appeler et décrocher. »
2. Ouverte.
   > *À dire :* « Un namespace sans NetworkPolicy, c'est un étage sans portes intérieures. »

### Ce que démontre l'exercice : le réseau cloisonné

| Maillon | Fichier | Ce qu'il change | Preuve dans l'exercice |
| :--- | :--- | :--- | :--- |
| 1. Le réseau plat | (rien) | sans NetworkPolicy, tout pod joint la base, **même depuis un autre namespace** | `OUVERT` deux fois |
| 2. Tout fermer | `netpol-01-socle.yaml` (`podSelector: {}`) | plus rien n'entre ni ne sort des pods de `campus`, sauf le DNS | `fermé`, et le Campus est coupé aussi |
| 3. Rouvrir le web | `netpol-02-web.yaml` | Traefik → frontend → backend, sur le port 8080 | (le Campus répond, mais sans sa base) |
| 4. Rouvrir la base | `netpol-03-base.yaml` | sortie du backend **et** entrée de la base, port 5432 : deux règles pour un flux | `HTTP/1.1 200` |
| 5. Les intrus restent dehors | (aucune règle ne les cite) | ce qui n'est pas autorisé est refusé | `fermé` deux fois |

Une base de données compromise ne sert plus à rien si personne ne peut la joindre : seul le backend y parle, sur un seul port.

> *À dire :* « Tout fermer, puis rouvrir flux par flux : chaque ligne ouverte a une raison, et l'intrus n'en a aucune. »

---

## Pièges fréquents

* `drop: ALL` sans crochets (`cannot unmarshal string into … []Capability`) ; `Egress` et `Ingress` inversés (le Campus renvoie 500 : la base reste injoignable).

---

## Pour le formateur

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| backend `CrashLoopBackOff` en restricted | `/tmp` non monté | vérifier le volume `emptyDir` |
| la simulation `restricted` avertit encore | un ancien pod non durci s'arrête encore | attendre quelques secondes et relancer |
| Campus 504 après netpol 02 et 03 | anciennes connexions à la base | `rollout restart` du backend |
| intrus encore `OUVERT` | contrôleur réseau lent | attendre 5 s et relancer `bash scripts/tester.sh …` |
| `tester.sh` affiche `fermé` dès le début | pod `intrus` pas prêt | relancer les `kubectl wait` |
