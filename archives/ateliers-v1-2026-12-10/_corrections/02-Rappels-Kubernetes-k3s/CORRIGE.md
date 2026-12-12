# Corrigé — Atelier 02 : Rappels Kubernetes par la pratique sur k3s

> **Confidentiel formateur.** Ne pas diffuser avant la fin de l'atelier, ne pas y renvoyer depuis un énoncé.

---

## 1. Conduite de l'atelier (60 min)

| Temps | Séquence | À surveiller |
| :---: | :--- | :--- |
| 0 – 3 | Étape 0 | Lancer `kubectl apply` **tout de suite** : le backend démarre pendant l'exercice 1 |
| 3 – 15 | Exercice 1, étapes 1 et 3 | Ne pas laisser lire tout l'encadré « Comprendre l'architecture » : il reprend l'apport de 11:05 |
| 15 – 32 | Exercice 2 | Moment clé : les endpoints vides après le selector cassé |
| 32 – 40 | Exercice 3 | Seule partie à écrire ; intervenir après 6 min de blocage |
| 40 – 52 | Exercice 4 | La mauvaise livraison surprend : le site répond toujours |
| 52 – 60 | Exercice 5, étape 1 | Finir sur le mot de passe dans `values.yaml` : c'est la transition vers l'atelier 03 |

**En retard à 40 min :** faire l'exercice 4, étape 2 en démonstration, et réduire l'exercice 5 à `cat values.yaml`.
**En avance :** exercice 5, étape 2 (Helm complet, 10 à 12 min), puis l'auto-déploiement (exercice 1), puis le runtime (exercice 1, étape 2).

---

## 2. Réponses attendues

### Exercice 1

**Étape 1**

1. Aucun pod : API server, scheduler, controller-manager, kubelet et kube-proxy tournent **dans le processus** `k3s server`, lancé par systemd. etcd est remplacé par SQLite, via kine (dans le même processus). Conséquence : leurs journaux sont dans `journalctl -u k3s`, et non dans `kubectl logs`.
2. k3s lui-même : son contrôleur Helm lit l'objet `HelmChart` déposé dans `/var/lib/rancher/k3s/server/manifests/traefik.yaml` et lance un Job `helm-install-…`, terminé (`Completed`) une fois le chart installé.
3. Non. Les conteneurs sont tenus par des processus `containerd-shim` indépendants, et l'unité systemd a `KillMode=process` : seul le processus principal est tué. Les pods continuent donc à servir, mais plus rien ne les répare. C'est ce qui permet de redémarrer k3s (ateliers 06, 11, 13) sans couper le Campus. Pour tout arrêter : `k3s-killall.sh`.

**Étape 2 (facultative)**

1. Docker et k3s utilisent chacun **leur** containerd : deux démons (`/run/containerd/containerd.sock` et `/run/k3s/containerd/containerd.sock`), deux magasins d'images. Une image construite avec `docker build` n'est donc **pas** visible de k3s (elle le sera par un registre, atelier 05, ou par `k3s ctr images import`).
2. Non. Un outil de détection doit regarder le containerd de k3s, ou mieux, les appels système (Falco, atelier 11).

**Étape 3**

1. Non. `system:masters` est autorisé avant toute évaluation RBAC : aucune règle ne peut restreindre ce groupe (et RBAC ne sait de toute façon qu'ajouter des droits, jamais en retirer).
2. Rien de ciblé : pas de révocation de certificat client dans Kubernetes. Il faut changer l'autorité de certification des clients (`k3s certificate rotate-ca`, opération lourde), ou attendre l'expiration (un an). En attendant, couper l'accès réseau au port 6443. D'où la règle : ne jamais distribuer `k3s.yaml`.
3. Non : k3s l'applique avec ses propres droits d'administrateur. Seul root écrit dans ce dossier ; donc root, un membre du groupe `docker` (montage de l'hôte) ou un pod avec un `hostPath` bien placé.

### Exercice 2

**Étape 2**

1. Oui pour le backend, **oui aussi** pour `campus-postgres:5432` : le réseau de pods est plat. Seule une **NetworkPolicy** l'en empêcherait (atelier 07).
2. `/actuator/` : santé, métriques, et surtout **tous** les endpoints d'administration, puisque le ConfigMap les expose avec `*`.

**Étape 3**

1. Nginx a résolu le nom du Service (l'IP virtuelle n'a pas changé), mais ce Service n'a plus aucun endpoint : kube-proxy rejette la connexion, d'où le 502. « Pod `Running` » et « Service qui marche » sont deux choses différentes.
2. Oui, dès qu'il est prêt : le Service ne regarde que les labels. Peut le faire quiconque a le droit de créer ou de modifier des pods dans `campus` ; c'est une raison de limiter `create pods` (atelier 06).

**Étape 4**

1. Trois chemins parmi : l'API (`get secrets`) ; une variable d'environnement du conteneur (`exec`, `/proc/1/environ`) ; créer un pod qui monte le Secret ; la base SQLite du serveur ; `campus-depart.yaml` et `values.yaml` ; une copie mémoire du backend par Actuator.
2. Tous les endpoints Actuator activés (`env`, `heapdump`, `mappings`, `threaddump`, `loggers`…), à **tout visiteur du site**, car Nginx relaie `/actuator/`.

### Exercice 3 : solution

```yaml
apiVersion: v1
kind: Service
metadata:
  name: campus-api
  namespace: campus
spec:
  type: ClusterIP
  selector:
    app.kubernetes.io/name: campus-backend
  ports:
    - name: http
      port: 80
      targetPort: 8080
```

```bash
# Applique le Service
kubectl apply -f ~/atelier02/campus-api-svc.yaml
# Une IP doit apparaître dans la colonne ENDPOINTS
kubectl get endpoints campus-api -n campus
# Le même JSON qu'à l'exercice 2
kubectl exec -n campus outil -- curl -s campus-api.campus/api/dashboard
```

1. Non : `ClusterIP` signifie « injoignable depuis l'extérieur », mais **tout pod du cluster** le joint, quel que soit son namespace.
2. `NodePort` (ou `LoadBalancer`). Le port s'ouvre sur toutes les interfaces du nœud, sans TLS ni authentification ; seul le pare-feu protège encore. Mieux : `kubectl port-forward` ou un tunnel SSH pour un besoin ponctuel, l'Ingress avec TLS pour un besoin durable.

**Erreurs fréquentes :** `port` et `targetPort` inversés (connexion refusée) ; selector `campus-api` au lieu de `campus-backend` (endpoints `<none>`) ; valeur `tier: backend` (fonctionne aussi, mais la consigne demande `app.kubernetes.io/name`).

### Exercice 4

**Étape 1**

1. Il est root **dans** le conteneur : il peut installer des outils, modifier l'application, et une faille du runtime ou du noyau lui donne root sur l'hôte. Avec un UID non privilégié, la même faille est souvent inexploitable.
2. **Une heure** par défaut (`--event-ttl`). Il faut les exporter vers un stockage central (Loki, atelier 11).

**Étape 2**

1. La stratégie `RollingUpdate` : `maxUnavailable: 25%`, arrondi à l'inférieur (0 pour 3 répliques). Aucun ancien pod ne part tant qu'un nouveau n'est pas prêt.
2. k3s l'aurait tirée et lancée sans question. Aujourd'hui, **rien** ne garantit l'origine : un tag peut être repoussé à tout moment. Réponses : digest `sha256:`, registre privé (05), liste de registres autorisés (08), signature (bonus).

### Exercice 5

**Étape 1**

1. `database.credentials.password`.
2. Le chart a des `requests`/`limits`, une sonde `liveness`, un Service postgres en `ClusterIP`, et n'expose que `health,info,metrics,prometheus`. Il n'a pas, lui non plus, de `securityContext`, de ServiceAccount dédié ni de NetworkPolicy. Remarque à faire : **deux sources de vérité** (manifest et chart) qui divergent, c'est déjà un risque.

**Étape 2 (facultative)**

1. L'historique n'est jamais réécrit : on voit qu'une révision a été installée, puis annulée, et quand.
2. Toute personne (ou tout ServiceAccount) avec `get secrets` dans le namespace. Décodage : `kubectl get secret sh.helm.release.v1.campus.v1 -n campus-helm -o jsonpath='{.data.release}' | base64 -d | base64 -d | gunzip | jq .chart.values.database`.

---

## 3. Pièges et dépannage

| Symptôme | Cause | Remède |
| :--- | :--- | :--- |
| Backend `CrashLoopBackOff` au premier démarrage | PostgreSQL n'était pas prêt : Spring Boot s'arrête | Attendre : le redémarrage suivant réussit |
| `outil` : `Completed` après une heure | `sleep 3600` est terminé | Le supprimer et le recréer |
| `kubectl run outil` : `AlreadyExists` | Reste d'un essai | `kubectl delete pod outil -n campus --now` |
| 502 persistant après la réparation du selector | Le backend n'est pas encore prêt | `kubectl get endpoints campus-backend -n campus` |
| `ErrImagePull` / `toomanyrequests` | Limite de téléchargement anonyme de Docker Hub (IP partagée) | Attendre, ou déclarer un compte ; bonne transition vers l'atelier 05 |
| Helm : backend en redémarrage | Limite CPU à 500m et sonde `liveness` dès 20 s : Java démarre lentement | Attendre un ou deux redémarrages ; sans effet sur l'exercice |
| `lab` en `t3.large` qui ralentit pendant Helm | Deux Campus complets en parallèle | Remettre d'abord le frontend à une réplique |

**Remise en état :** `kubectl delete ns campus campus-helm --ignore-not-found`, puis étape 0.
