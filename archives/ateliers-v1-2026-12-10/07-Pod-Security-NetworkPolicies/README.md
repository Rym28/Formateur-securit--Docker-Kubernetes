# Atelier 07 : Durcir les pods (Pod Security Admission) et cloisonner le réseau (NetworkPolicies)

### Objectifs Pédagogiques :
* **Démontrer** qu'un pod mal configuré, accepté sans question par un cluster par défaut, donne root sur le nœud.
* **Imposer** les profils `baseline` puis `restricted` à un namespace avec Pod Security Admission, sans couper l'application.
* **Écrire** le `securityContext` complet d'un Deployment et **vérifier** que l'application fonctionne toujours.
* **Cloisonner** le réseau du Campus : tout refuser, puis ouvrir les seuls flux légitimes.
* **Distinguer** la logique ET de la logique OU dans une NetworkPolicy.

> Programme Dawan CYB102776-F : Module 3 « Renforcer la sécurité d'un cluster Kubernetes » · Objectifs 1 et 2 · Durée : 75 min (dont 10 min d'apport sur la logique ET / OU)

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 redéploie le Campus dans son état de départ, non durci.
* Le libellé en gras au-dessus de chaque bloc indique où taper : ici, toujours **Terminal `lab`**.

</div>

---

## Contexte Métier

L'équipe de l'Université Horizon a fermé l'accès à l'API du cluster. Mais un stagiaire a déployé la semaine dernière un « pod de diagnostic » trouvé sur un forum : il tournait en `privileged`, et personne ne l'a vu. Au même moment, un audit montre que n'importe quel pod du cluster peut ouvrir une connexion vers la base du Campus.

Un attaquant, souvent assisté par IA, enchaîne ces étapes en quelques minutes : une faille applicative, un pod, puis la base, puis le nœud.

```text
                    (1) ÉVASION : pod privilégié ──► root sur le nœud
                    ▲                                                     Exercices 1 et 2
 faille web ──► pod compromis
                    ▼
                    (2) MOUVEMENT LATÉRAL : base, Actuator, autres applis
                                                                          Exercice 3
```

| Porte à fermer | Outil | Quand agit-il ? |
| :--- | :--- | :--- |
| Le pod demande trop de privilèges | **Pod Security Admission** (PSA) | à la **création** du pod, dans l'API server |
| Le pod parle à n'importe qui | **NetworkPolicies** | **en continu**, sur chaque nouvelle connexion |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **C'est vous qui écrivez** à deux endroits : le `securityContext` du backend (exercice 2) et le flux vers PostgreSQL (exercice 3). Remplacez les `???` ; les encadrés **« Indice »** donnent une piste.
* **Tout est donné** ailleurs : lancez, puis lisez. Ouvrez les **« Résultat attendu »** après avoir lancé les commandes.
* Pour modifier un fichier : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Repartir d'un Campus non durci

**Terminal `lab`**

```bash
# Se place dans le dossier de l'atelier
cd ~/formation/ateliers/07-Pod-Security-NetworkPolicies
# Supprime les namespaces d'un essai précédent (labels PSA et NetworkPolicies compris)
kubectl delete namespace campus pirate --ignore-not-found
# Déploie le Campus dans son état de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Attend que les trois Deployments soient prêts (le backend met environ une minute)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=240s
# Dossier de travail, avec les deux squelettes à compléter
mkdir -p ~/atelier07 && cp starter/*.yaml ~/atelier07/
```

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

Relancez simplement l'étape 0 : elle supprime les deux namespaces et redéploie le Campus. Attention, elle **remplace** aussi les squelettes de `~/atelier07` par leur version à trous.

</details>

---

## Exercice 1 : S'évader d'un pod

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un conteneur n'est isolé que par des réglages du noyau : `privileged`, `hostPID` et `hostPath` les retirent un par un.
* Par défaut, un namespace accepte **n'importe quel** pod : qui peut créer un pod peut devenir root sur le nœud.

</div>

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Démonstration d'attaque (cluster de lab uniquement)</strong></p>

Les commandes ci-dessous se contentent de **lire** des informations du nœud. Ne lancez ce pod sur aucun autre cluster.

</div>

**À faire :** lisez `manifests/pod-evasion.yaml`, déployez-le, puis sortez du conteneur.

**Terminal `lab`**

```bash
# Affiche le manifest : repérez les trois réglages dangereux
cat manifests/pod-evasion.yaml
# Le déploie : aucun refus
kubectl apply -f manifests/pod-evasion.yaml
# Attend qu'il soit prêt
kubectl wait --for=condition=Ready pod/evasion -n campus --timeout=90s
# Entre dans tous les namespaces Linux du processus 1 du NŒUD, puis y affiche le nom de machine et l'utilisateur
kubectl exec -n campus evasion -- nsenter -t 1 -m -u -i -n -p -- sh -c 'hostname; id -un; systemctl is-active k3s'
# Par le disque du nœud monté dans le pod : le kubeconfig administrateur est à portée (on compte la ligne, sans l'afficher)
kubectl exec -n campus evasion -- grep -c client-key-data /noeud/etc/rancher/k3s/k3s.yaml
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `hostPID: true` | le pod voit les processus du nœud ; le processus `1` est donc le `systemd` du **nœud** |
| `privileged: true` | donne toutes les capabilities, dont celle de changer de namespace Linux |
| `nsenter -t 1 -m -u -i -n -p` | rejoint les namespaces du processus 1 : fichiers (`-m`), nom de machine (`-u`), IPC (`-i`), réseau (`-n`), processus (`-p`) |
| `hostPath: /` | monte tout le disque du nœud dans le conteneur |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
pod/evasion created
pod/evasion condition met
lab
root
active
1
```

`hostname` répond `lab`, pas `evasion` : la commande s'est exécutée sur le nœud, en root.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quel droit Kubernetes suffisait-il d'avoir pour devenir root sur le nœud ? Qui l'a, dans votre équipe et dans votre CI ?
2. Le fichier `k3s.yaml` du nœud est en mode `600`. Pourquoi cela ne l'a-t-il pas protégé ?

</div>

---

## Exercice 2 : Imposer un profil de sécurité au namespace

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* **Pod Security Admission** est intégré à Kubernetes : trois profils, activés par de simples **labels** sur le namespace. Rien à installer.
* On avance par étapes : simuler, avertir, corriger, puis bloquer.
* PSA contrôle les pods **à leur création** : les pods déjà lancés continuent de tourner.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre les profils et les modes</strong></p>

| Profil | Ce qu'il accepte |
| :--- | :--- |
| `privileged` | tout (équivaut à l'absence de label) |
| `baseline` | refuse les évasions connues : `privileged`, `hostPID`, `hostNetwork`, `hostPath`… |
| `restricted` | exige en plus : non-root, `allowPrivilegeEscalation: false`, `drop: ["ALL"]`, profil seccomp |

| Mode (label `pod-security.kubernetes.io/<mode>`) | Effet |
| :--- | :--- |
| `enforce` | le pod non conforme est **refusé** |
| `warn` | il est accepté, avec un avertissement dans le terminal |
| `audit` | il est accepté, avec une annotation dans le journal d'audit (activé à l'atelier 11) |

</div>

### Étape 1 : Simuler, puis poser `baseline`

**Terminal `lab`**

```bash
# Simulation côté serveur : que refuserait « restricted » parmi les pods actuels ? Rien n'est modifié.
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
# Pose les vrais labels : bloque au niveau baseline, avertit et journalise au niveau restricted
kubectl label --overwrite ns campus \
  pod-security.kubernetes.io/enforce=baseline \
  pod-security.kubernetes.io/warn=restricted \
  pod-security.kubernetes.io/audit=restricted
# Le pod d'évasion tourne-t-il encore ?
kubectl get pod evasion -n campus
# Le supprime, puis tente de le recréer
kubectl delete pod evasion -n campus --grace-period=1
kubectl apply -f manifests/pod-evasion.yaml
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
Warning: existing pods in namespace "campus" violate the new PodSecurity enforce level "restricted:latest"
Warning: campus-backend-... (and 2 other pods): allowPrivilegeEscalation != false, unrestricted capabilities, runAsNonRoot != true, seccompProfile
Warning: evasion: host namespaces, hostPath volumes, privileged, ...
namespace/campus labeled (server dry run)
...
evasion   1/1   Running   0   4m
pod "evasion" deleted
Error from server (Forbidden): ... pods "evasion" is forbidden: violates PodSecurity "baseline:latest": host namespaces (hostPID=true), hostPath volumes (volume "noeud"), privileged (container "shell" must not set securityContext.privileged=true)
```

(messages abrégés ; l'ordre et le détail peuvent varier). Le vrai label `baseline` signale aussi `evasion`, déjà en place, sans l'arrêter.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Après la pose du label, `evasion` tournait toujours. Pourquoi ? Qu'en déduisez-vous pour un namespace de production que vous venez d'étiqueter ?
2. Pourquoi avoir choisi `enforce=baseline` et `warn=restricted`, plutôt que `enforce=restricted` tout de suite ?

</div>

### Étape 2 : Durcir la base et le frontend (donnés)

**À faire :** déployez les deux manifests durcis fournis. Commencez par la base : le backend, redéployé ensuite, y recréera ses tables.

**Terminal `lab`**

```bash
# Base puis frontend, conformes au profil restricted
kubectl apply -f manifests/postgres-durci.yaml -f manifests/frontend-durci.yaml
# Attend les nouveaux pods
kubectl rollout status deployment/campus-postgres -n campus --timeout=120s
kubectl rollout status deployment/campus-frontend -n campus --timeout=120s
# Affiche le bloc de sécurité du frontend
grep -n -A6 -i "securityContext" manifests/frontend-durci.yaml
```

| Réglage | Risque évité |
| :--- | :--- |
| `runAsNonRoot: true`, `runAsUser` | un processus root dans le conteneur reste root s'il trouve une faille d'évasion |
| `allowPrivilegeEscalation: false` | un binaire `setuid` ne peut pas rendre plus de droits au processus |
| `capabilities.drop: ["ALL"]` | aucun privilège noyau inutile (Nginx écoute sur 8080, pas sur 80) |
| `readOnlyRootFilesystem: true` + `emptyDir` | l'attaquant ne peut ni déposer d'outil ni modifier l'application ; seuls les dossiers nécessaires restent inscriptibles (`restricted` ne l'exige pas, nous si) |
| `seccompProfile: RuntimeDefault` | les appels système dangereux sont filtrés |
| `requests` / `limits` | un pod détourné (minage) n'épuise pas le nœud |

`postgres:16-alpine` tourne en UID 70 et écrit dans trois dossiers : ses données, son socket (`/var/run/postgresql`) et `/tmp`. D'où trois `emptyDir`, et `PGDATA` dans un sous-dossier dont PostgreSQL est propriétaire.

### Étape 3 : Durcir le backend (c'est vous qui écrivez)

**À faire :** ouvrez `~/atelier07/backend-durci.yaml` (`micro ~/atelier07/backend-durci.yaml`) et remplacez chaque `???`.

* Le pod utilise le compte `campus-backend`, créé en tête du fichier, **sans** monter de jeton d'API.
* L'image tourne en root (pas de `USER`) : imposez un utilisateur **non root** d'UID et de GID `10001`.
* Le filtre d'appels système est celui **par défaut du runtime**.
* Le conteneur ne peut pas gagner de privilèges, n'a **aucune** capability et ne peut pas écrire dans son système de fichiers.
* Java et Tomcat ont besoin d'un seul dossier inscriptible, celui des fichiers temporaires de Linux, fourni par un volume **vide et éphémère**.

<details class="tip" markdown>
<summary><strong>Indice : où trouver la forme exacte ?</strong></summary>

`manifests/frontend-durci.yaml` a la même structure. Pour les valeurs possibles d'un champ : `kubectl explain pod.spec.securityContext.seccompProfile.type`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le pod redémarre en boucle</strong></summary>

`kubectl logs -n campus deploy/campus-backend --tail=30`. Un message `Read-only file system` nomme le dossier qui doit être inscriptible. Si le pod n'apparaît même pas, regardez les événements : `kubectl get events -n campus --sort-by=.lastTimestamp | tail`.

</details>

**À faire :** validez sans rien créer, appliquez, puis vérifiez.

**Terminal `lab`**

```bash
# Validation par l'API server : aucun avertissement PodSecurity ne doit apparaître
kubectl apply --dry-run=server -f ~/atelier07/backend-durci.yaml
# Déploiement réel
kubectl apply -f ~/atelier07/backend-durci.yaml
kubectl rollout status deployment/campus-backend -n campus --timeout=240s
# Sous quel utilisateur tourne l'API ? Peut-elle écrire hors de /tmp ?
kubectl exec -n campus deploy/campus-backend -- sh -c 'id -u; touch /app/pirate'
# L'application répond-elle, base comprise ?
curl -s localhost:30080/api/departments | head -c 120; echo
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
10001
touch: cannot touch '/app/pirate': Read-only file system
command terminated with exit code 1
[{"id":2,"code":"PLAT","name":"Equipe plateforme OKD",...
```

</details>

Bloqué après les indices ? Voir « Annexe A ».

### Étape 4 : Verrouiller en `restricted`

**Terminal `lab`**

```bash
# Simulation : plus aucun avertissement attendu (un ancien pod en cours d'arrêt peut encore être cité : relancez)
kubectl label --dry-run=server --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
# Passage réel
kubectl label --overwrite ns campus pod-security.kubernetes.io/enforce=restricted
# Test de rejet : un pod ordinaire, sans securityContext
kubectl run test-nu -n campus --image=busybox:1.37 -- sleep 60
# Le même, caché dans un Deployment
kubectl create deployment test-deploy -n campus --image=busybox:1.37 -- sleep 60
# Combien de pods ce Deployment a-t-il ? Et que disent les événements ?
kubectl get deployment test-deploy -n campus
kubectl get events -n campus --field-selector reason=FailedCreate | tail -1
# Supprime l'essai
kubectl delete deployment test-deploy -n campus
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
namespace/campus labeled (server dry run)
namespace/campus labeled
Error from server (Forbidden): pods "test-nu" is forbidden: violates PodSecurity "restricted:latest": ...
Warning: would violate PodSecurity "restricted:latest": ...
deployment.apps/test-deploy created
NAME          READY   UP-TO-DATE   AVAILABLE
test-deploy   0/1     0            0
... Error creating: pods "test-deploy-..." is forbidden: violates PodSecurity ...
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le Deployment non conforme a été **créé**, mais n'a aucun pod. Pourquoi PSA ne l'a-t-il pas refusé ? Que verrait votre pipeline s'il se contentait de `kubectl apply` ?
2. Quelle commande du pipeline ferait échouer la livraison dans ce cas ?

</div>

---

## Exercice 3 : Cloisonner le réseau du Campus

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le réseau Kubernetes est **plat** : un namespace n'est pas une frontière réseau.
* Méthode : **tout refuser**, rouvrir le DNS, puis ouvrir chaque flux légitime **des deux côtés** (sortie de la source, entrée de la destination).
* Les NetworkPolicies s'additionnent : un flux passe dès qu'une règle l'autorise.

</div>

### Étape 1 : Prouver le mouvement latéral

**À faire :** déployez deux pods « intrus », l'un dans `campus`, l'autre dans un namespace sans rapport (`pirate`), et testez la base et l'Actuator du backend.

**Terminal `lab`**

```bash
# Deux pods identiques, conformes à restricted : bien configurés, et pourtant hostiles
kubectl apply -f manifests/intrus.yaml
kubectl wait --for=condition=Ready pod/intrus -n campus --timeout=60s
kubectl wait --for=condition=Ready pod/intrus -n pirate --timeout=60s
# Teste la base depuis les deux namespaces, puis l'Actuator du backend depuis pirate
tester() {
  for ns in campus pirate; do
    echo "--- intrus de $ns vers campus-postgres:5432"
    kubectl exec -n $ns intrus -- nc -zv -w 3 campus-postgres.campus.svc.cluster.local 5432
  done
  echo "--- intrus de pirate vers l'Actuator du backend"
  kubectl exec -n pirate intrus -- wget -qO- -T 3 http://campus-backend.campus.svc.cluster.local:8080/actuator/env | head -c 150; echo
}
tester
```

`nc -zv -w 3` ouvre une connexion TCP sans rien envoyer et abandonne au bout de 3 secondes. Vous rejouerez `tester` après chaque étape ; dans un nouveau terminal, recollez la fonction.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
--- intrus de campus vers campus-postgres:5432
campus-postgres.campus.svc.cluster.local (10.43.x.x:5432) open
--- intrus de pirate vers campus-postgres:5432
campus-postgres.campus.svc.cluster.local (10.43.x.x:5432) open
--- intrus de pirate vers l'Actuator du backend
{"activeProfiles":[],"defaultProfiles":["default"],"propertySources":[...
```

</details>

### Étape 2 : Tout fermer, puis rouvrir le DNS

**Terminal `lab`**

```bash
# Affiche puis applique le socle : default-deny + sortie DNS
cat manifests/netpol-01-socle.yaml
kubectl apply -f manifests/netpol-01-socle.yaml
# Laisse au contrôleur réseau le temps d'écrire ses règles, puis rejoue les tests
sleep 5; tester
# L'API du Campus, par l'Ingress Traefik (port 80 du nœud)
curl -s -m 10 -o /dev/null -w 'API du Campus : HTTP %{http_code}\n' http://localhost/api/departments
```

| Politique | Ce qu'elle fait |
| :--- | :--- |
| `default-deny` | `podSelector: {}` vise **tous** les pods du namespace ; `policyTypes` sans aucune règle : ni entrée ni sortie |
| `sortie-dns` | sans elle, `campus-backend` ne se résout plus en adresse IP : tout casse avec des erreurs trompeuses. On n'autorise que CoreDNS, pas « le port 53 vers Internet » (canal d'exfiltration classique) |

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Les trois tests échouent : `nc` se termine sans un mot (`command terminated with exit code 1`), `wget` affiche `Connection refused` (kube-router **rejette** la connexion). L'API du Campus aussi : `HTTP 502`. L'intrus est bloqué, et l'application également : c'est normal, il reste à ouvrir ses flux.

La page d'accueil (`http://localhost/`) peut répondre encore une à deux minutes : Traefik réutilise une connexion **déjà ouverte**, et les règles ne portent que sur les **nouvelles**.

</details>

### Étape 3 : Ouvrir les flux web (donnés)

```text
 navigateur ──80──► Traefik (kube-system) ──8080──► campus-frontend ──8080──► campus-backend ──5432──► campus-postgres
                                          netpol-02                netpol-02                 netpol-03 (à écrire)
```

**Terminal `lab`**

```bash
# Traefik → frontend, frontend → backend (sortie et entrée)
cat manifests/netpol-02-web.yaml
kubectl apply -f manifests/netpol-02-web.yaml
```

### Étape 4 : Écrire le flux vers la base (c'est vous qui écrivez)

**À faire :** complétez `~/atelier07/netpol-03-base.yaml`. Il contient deux politiques pour **un seul** flux :

* `backend-sortie` s'applique au **backend** et l'autorise à **sortir** vers PostgreSQL, sur son port ;
* `postgres` s'applique à la **base** et n'autorise à **entrer** que le backend, sur ce même port.

<details class="tip" markdown>
<summary><strong>Indice : qui va dans quel sélecteur ?</strong></summary>

`spec.podSelector` désigne toujours le pod **à qui la règle s'applique**, dans les deux sens. L'autre extrémité du flux est dans `to` (sortie) ou `from` (entrée). Les labels : `kubectl get pods -n campus --show-labels`.

</details>

**Terminal `lab`**

```bash
# Applique vos deux politiques
kubectl apply -f ~/atelier07/netpol-03-base.yaml
# Repart avec des connexions neuves vers la base : prouve que le flux est vraiment ouvert
kubectl rollout restart deployment/campus-backend -n campus
kubectl rollout status deployment/campus-backend -n campus --timeout=240s
# L'application complète, par l'Ingress
curl -s http://localhost/api/departments | head -c 120; echo
# Les intrus
tester
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
[{"id":2,"code":"PLAT","name":"Equipe plateforme OKD",...
--- intrus de campus vers campus-postgres:5432      → échec
--- intrus de pirate vers campus-postgres:5432      → échec
--- intrus de pirate vers l'Actuator du backend     → échec
```

Si le `rollout` n'aboutit pas, le backend n'atteint pas sa base : `kubectl logs -n campus deploy/campus-backend --tail=20`, puis relisez vos labels et vos ports. Bloqué ? Voir « Annexe B ».

</details>

### Étape 5 : Refermer les NodePorts

La base est aussi publiée sur le port **30432** du nœud (« pour pgAdmin »). Sur ce k3s, votre politique arrête bien un client **extérieur** qui vise ce port. Mais le trafic venant du **nœud lui-même** est toujours accepté, sans quoi les sondes de santé du kubelet échoueraient : un compte SSH, un runner ou un tunnel `ssh -L` atteignent donc encore la base. De plus, selon le CNI et le nombre de nœuds, l'adresse du client peut être remplacée par celle d'un nœud (SNAT) : la politique ne voit plus qui appelle. Le remède : ne pas publier.

**Terminal `lab`**

```bash
# Depuis le nœud, la base répond encore malgré la politique
nc -zv -w 3 localhost 30432
# Repasse la base et le frontend en ClusterIP, et retire leur nodePort
for svc in campus-postgres campus-frontend; do
  kubectl patch svc $svc -n campus --type=json \
    -p '[{"op":"replace","path":"/spec/type","value":"ClusterIP"},{"op":"remove","path":"/spec/ports/0/nodePort"}]'
done
# Vérifie : trois Services ClusterIP
kubectl get svc -n campus
# Quelques secondes plus tard, la base n'est plus publiée ; le Campus l'est toujours, par l'Ingress
sleep 3
nc -zv -w 3 localhost 30432
curl -s -o /dev/null -w 'Campus : HTTP %{http_code}\n' http://localhost/
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

Le premier `nc` répond `succeeded!`. Ensuite, les trois Services sont en `ClusterIP`, sans port `3xxxx`, et `nc` répond `Connection refused` ; le Campus répond `HTTP 200`.

</details>

Et pgAdmin ? `kubectl port-forward -n campus svc/campus-postgres 5432:5432`, à travers un tunnel SSH : l'accès passe par l'API server, donc par l'authentification et RBAC.

### Étape 6 : ET ou OU ?

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre : un tiret change tout</strong></p>

Chaque **tiret** sous `from` (ou `to`) est une source autorisée : entre les tirets, c'est **OU**. Dans **un même** tiret, les sélecteurs doivent tous être vrais : c'est **ET**. Un `podSelector` seul cherche dans le namespace **de la politique**.

</div>

Deux collègues proposent chacun une règle d'entrée pour `campus-frontend`.

**Version A**

```yaml
ingress:
  - from:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: kube-system
        podSelector:
          matchLabels:
            app.kubernetes.io/name: traefik
```

**Version B**

```yaml
ingress:
  - from:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: kube-system
      - podSelector:
          matchLabels:
            app.kubernetes.io/name: traefik
```

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pour chaque version, dites qui peut joindre le frontend : (a) Traefik dans `kube-system` ; (b) `metrics-server` dans `kube-system` ; (c) un pod de `campus` portant le label `app.kubernetes.io/name: traefik` ; (d) un pod de `pirate` portant ce même label.
2. Laquelle est dans `netpol-02-web.yaml` ? Pourquoi l'autre passerait-elle tous vos tests fonctionnels sans qu'on remarque l'erreur ?
3. Un attaquant peut créer des pods dans `campus`. Quel label lui ouvre la base ? Quel mécanisme, vu à l'atelier 06, l'en empêche ?

</div>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin (facultatif) : usurper un label</strong></summary>

Vérifiez votre réponse 3 : remplacez le label de l'intrus, rejouez le test, puis rétablissez-le.

```bash
# L'intrus de campus se déclare « backend »
kubectl label pod intrus -n campus app.kubernetes.io/name=campus-backend
sleep 5; tester
# Retire le label usurpé
kubectl label pod intrus -n campus app.kubernetes.io/name-
```

Ne tardez pas à retirer ce label : le Service `campus-backend` envoie aussi du trafic à l'intrus tant qu'il le porte.

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

* **k3s applique les NetworkPolicies sans rien installer** : Flannel seul ne sait pas le faire, mais k3s embarque un contrôleur dérivé de kube-router. Exception : un serveur lancé avec `--disable-network-policy` accepte les politiques… et les ignore en silence. Vérifiez, puis testez toujours avec un intrus :

```bash
# Ne doit rien afficher
sudo grep -rn "disable-network-policy" /etc/rancher/k3s/ /etc/systemd/system/k3s.service
# Vos namespaces sans profil PSA : colonne vide = tout pod accepté
kubectl get ns -L pod-security.kubernetes.io/enforce
# Vos namespaces qui ont au moins une NetworkPolicy
kubectl get networkpolicy -A
```

* **Ordre conseillé en production :** `warn` + `audit` en `restricted` partout, corriger, puis `enforce`. Ne posez pas `restricted` sur `kube-system` : Traefik, ServiceLB et CoreDNS ont besoin de privilèges.
* **Dans Bitbucket Pipelines**, faites suivre `kubectl apply` d'un `kubectl rollout status --timeout=…` : c'est lui qui échoue quand PSA refuse les pods.

</div>

---

## À retenir

* Par défaut, qui peut créer un pod peut devenir root sur le nœud : `privileged`, `hostPID` et `hostPath` suppriment l'isolation.
* PSA s'active avec des labels de namespace ; on simule (`--dry-run=server`), on avertit (`warn`), on corrige, puis on bloque (`enforce`).
* PSA juge les pods à leur **création** : supprimez les pods non conformes déjà en place, et surveillez les Deployments sans pod.
* Réseau : `default-deny` en entrée et en sortie, DNS vers CoreDNS, puis chaque flux ouvert des deux côtés.
* Un tiret de trop transforme un ET en OU : une politique se teste avec un intrus, pas seulement avec l'application.
* Une NetworkPolicy n'arrête pas le trafic du nœud lui-même : on expose par l'Ingress, et on ne publie jamais la base sur un NodePort.

PSA ne sait pas tout exiger : il laisse passer une image `:latest`, un registre inconnu ou un pod sans limites. L'atelier 08 ajoute vos **propres** règles avec Gatekeeper.

---

## Critères de Validation (Checklist)

- [ ] `kubectl apply -f manifests/pod-evasion.yaml` est refusé (`violates PodSecurity`).
- [ ] `kubectl get ns campus -L pod-security.kubernetes.io/enforce` affiche `restricted`, et les trois pods du Campus sont `Running`.
- [ ] `kubectl exec -n campus deploy/campus-backend -- id -u` affiche `10001`.
- [ ] `kubectl get networkpolicy -n campus` liste six politiques.
- [ ] `curl -s http://localhost/api/departments` répond, et `tester` échoue trois fois.
- [ ] `kubectl get svc -n campus` ne montre aucun NodePort.
- [ ] Vous savez dire, sans hésiter, laquelle des versions A et B est un ET.

---

## Nettoyage

**Terminal `lab`**

```bash
# Supprime le Campus, l'intrus et toutes leurs politiques
kubectl delete namespace campus pirate
# Supprime le dossier de travail
rm -rf ~/atelier07
```

---

## Annexe A : `backend-durci.yaml`, en cas de blocage

À n'utiliser qu'après les indices. Seules les parties à trous sont données ; le reste du fichier ne change pas.

```yaml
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
          # … image, ports, envFrom, env : inchangés
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities:
              drop: ["ALL"]
          # … resources, readinessProbe : inchangés
          volumeMounts:
            - name: tmp
              mountPath: /tmp
      volumes:
        - name: tmp
          emptyDir: {}
```

## Annexe B : `netpol-03-base.yaml` complet, en cas de blocage

```yaml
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
