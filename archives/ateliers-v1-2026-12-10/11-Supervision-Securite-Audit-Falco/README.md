# Atelier 11 : Superviser la sécurité : audit logs, événements, Loki, Falco et alertes

### Objectifs Pédagogiques :
* **Activer** les audit logs de l'API server de k3s et **retrouver** qui a lu un Secret, ouvert un shell ou changé des droits.
* **Détecter** avec Falco un comportement anormal dans un pod : shell, lecture de `/etc/shadow`, pod privilégié, scan interne.
* **Écrire** une règle de détection propre à votre application.
* **Centraliser** ces traces dans Loki, hors de portée d'un attaquant, et **router** une alerte critique vers un webhook.

> Programme Dawan CYB102776-F : Module 4 « Intégrer la sécurité Kubernetes dans les pipelines et la supervision » · Objectif 4 · Durée : 80 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 redéploie le Campus et installe Loki et Falco.
* **Attention :** l'exercice 1 **redémarre k3s**. Les pods continuent de tourner ; `kubectl` est indisponible une trentaine de secondes.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **PC (PowerShell)**, **Terminal `lab`** ou **Navigateur**.

</div>

---

## Contexte Métier

Vendredi, l'équipe de l'Université Horizon découvre un `ClusterRoleBinding` que personne ne reconnaît. Il donne tous les droits à un compte de service. Qui l'a créé ? Quand ? Depuis quelle machine ? Les tableaux Grafana montrent du CPU et de la mémoire : aucune réponse. L'équipe surveille la **santé** de ses applications, pas ce que fait un intrus.

```text
                 CE QUI SE PASSE                              QUI LE VOIT                 OÙ VA LA TRACE
  quelqu'un parle à l'API server  (kubectl, jeton volé) ──►  audit logs k3s ──────┐
  le cluster signale un problème  (image absente, crash) ──►  événements, logs ────┼──►  Loki  (exercice 4)
  un processus agit DANS un pod   (shell, nc, fichier)   ──►  Falco (noyau, eBPF) ─┘
                                                                   │
                                                                   └──►  Falcosidekick ──►  interface, webhook (ex. 3 et 5)
```

| Source | Question à laquelle elle répond | Ce qu'elle ne voit pas |
| :--- | :--- | :--- |
| **Audit logs** | Qui a demandé quoi à l'API Kubernetes ? | ce qui se passe à l'intérieur d'un conteneur |
| **Événements, logs des pods** | Qu'est-ce qui ne démarre pas, qu'est-ce qui plante ? | un intrus discret |
| **Falco** | Quel processus fait quoi, dans quel pod ? | ce qui passe seulement par l'API |

Prometheus et Grafana, que vous avez déjà, complètent ce tableau par des mesures. Cet atelier ne les réinstalle pas.

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* **C'est vous qui écrivez** la politique d'audit (exercice 1, quatre niveaux) et une règle Falco (exercice 3). Le reste est donné.
* Les encadrés **« Indice »** sont repliés et donnent une piste. Les encadrés **« Résultat attendu »** s'ouvrent **après** avoir lancé les commandes.
* Ce qui est marqué **facultatif** ou « Pour aller plus loin » est hors du temps prévu.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

---

## Étape 0 : Lancer les outils (6 min)

**À faire :** connectez-vous à `lab`, remettez le Campus à l'état de départ et vérifiez la mémoire disponible.

**PC (PowerShell)**

```powershell
# Ouvre un terminal sur la machine de lab
ssh lab
```

**Terminal `lab`**

```bash
# Supprime un éventuel Campus durci : ses protections bloqueraient les démonstrations
kubectl delete namespace campus --ignore-not-found
# Redéploie le Campus dans son état de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Copie les fichiers de l'atelier dans un dossier de travail
mkdir -p ~/atelier11 && cp -r ~/formation/ateliers/11-Supervision-Securite-Audit-Falco/{starter,manifests}/. ~/atelier11/
cd ~/atelier11 && ls
# Mémoire : la colonne « available » doit indiquer au moins 2 Gi
free -h
# Releases Helm présentes : Gatekeeper et kube-prometheus-stack ne doivent pas y figurer
helm list -A
```

Si Gatekeeper est encore installé, faites le nettoyage de l'atelier 08 : il refuserait certains pods de cet atelier.

**À faire :** installez Loki et Falco. Ils démarrent pendant que vous faites l'exercice 1.

**Terminal `lab`**

```bash
# Déclare les deux dépôts de charts, puis télécharge leur index
helm repo add grafana https://grafana.github.io/helm-charts
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm repo update
# Loki (stockage des logs) et Promtail (collecte)
helm upgrade --install loki grafana/loki-stack --version 2.10.3 \
  -n monitoring --create-namespace -f loki/valeurs-loki.yaml
# Crée un mot de passe aléatoire pour l'interface des alertes, lisible par vous seul
(umask 077; openssl rand -hex 8 > ~/atelier11/mdp-ui)
# Falco (détection), Falcosidekick (routage) et son interface web
helm upgrade --install falco falcosecurity/falco --version 9.2.2 \
  -n falco --create-namespace -f falco/valeurs-falco.yaml \
  --set falcosidekick.webui.user="admin:$(cat ~/atelier11/mdp-ui)"
```

| Réglage de `falco/valeurs-falco.yaml` | Ce qu'il fait |
| :--- | :--- |
| `driver.kind: modern_ebpf` | écoute les appels système du noyau, sans module à compiler |
| `falco-incubating-rules` | ajoute aux règles stables celles en cours de mûrissement : outils réseau, gestionnaires de paquets, pods privilégiés |
| `rule_matching: all` | une action peut déclencher **plusieurs** règles. Par défaut, Falco s'arrête à la première, et vos règles passeraient après les siennes |
| `falcosidekick.config.loki` | envoie chaque alerte à Loki |

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**Terminal `lab`**

```bash
# Supprime les deux installations, le binding de démonstration et le dossier de travail
helm uninstall falco -n falco ; helm uninstall loki -n monitoring
kubectl delete namespace falco monitoring --ignore-not-found
kubectl delete clusterrolebinding porte-derobee --ignore-not-found
cd ~ && rm -rf ~/atelier11
```

Puis reprenez l'étape 0. L'audit, s'il est déjà activé, peut le rester.

</details>

---

## Exercice 1 : Savoir qui parle à l'API server (22 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Toute action passe par l'API server : lui seul peut dire **qui** a fait **quoi**, **quand** et **d'où**.
* Par défaut, k3s n'écrit **aucun** audit log : après une intrusion, il n'y a rien à lire.
* Une bonne politique trie : le bruit dehors, les actions sensibles en détail, et jamais le contenu d'un Secret.

</div>

### Étape 1 : Compléter la politique d'audit

| Niveau | Ce qui est écrit |
| :--- | :--- |
| `None` | rien |
| `Metadata` | qui, quoi, quand, d'où, résultat. Pas le contenu |
| `Request` | en plus, le contenu **envoyé** |
| `RequestResponse` | en plus, la **réponse** de l'API server |

**À faire :** ouvrez `micro audit/audit-policy.yaml`. Remplacez les quatre `???` :

* règle 1, Secrets et ConfigMaps : savoir qui les touche, **sans jamais** écrire leur contenu dans un fichier de log ;
* règle 2, entrée dans un pod, et règle 3, changements de droits RBAC : le maximum de détails ;
* règle 4, sondes de santé : rien.

<details class="tip" markdown>
<summary><strong>Indice : pourquoi la règle 1 est-elle la plus délicate ?</strong></summary>

Lire un Secret, c'est recevoir sa valeur **dans la réponse**. Créer un Secret, c'est l'envoyer **dans la requête**. Quels niveaux recopieraient le mot de passe dans le fichier d'audit ?

</details>

### Étape 2 : Activer l'audit dans k3s

**À faire :** vérifiez votre politique, installez-la, puis redémarrez k3s.

**Terminal `lab`**

```bash
# Il ne doit rester aucun « level: ??? »
grep -n 'level: ?' audit/audit-policy.yaml || echo "politique complète"
# Crée le dossier du journal et celui des réglages complémentaires de k3s
sudo mkdir -p /var/lib/rancher/k3s/server/logs /etc/rancher/k3s/config.yaml.d
# Installe la politique et les arguments de l'API server (lisibles par root seul)
sudo install -m 600 audit/audit-policy.yaml /var/lib/rancher/k3s/server/audit-policy.yaml
sudo install -m 600 audit/20-audit.yaml /etc/rancher/k3s/config.yaml.d/20-audit.yaml
# Affiche les arguments ajoutés
sudo cat /etc/rancher/k3s/config.yaml.d/20-audit.yaml
# Redémarre k3s, puis attend que l'API réponde à nouveau
sudo systemctl restart k3s
until kubectl get nodes >/dev/null 2>&1; do sleep 2; done; kubectl get nodes
# Le journal existe et grossit
sudo ls -lh /var/lib/rancher/k3s/server/logs/
```

k3s lit `/etc/rancher/k3s/config.yaml`, **puis** tous les fichiers de `config.yaml.d/`. Un fichier à part évite d'abîmer les réglages existants (comme le chiffrement des Secrets), et le `+` de `kube-apiserver-arg+` **ajoute** ces arguments au lieu de remplacer les vôtres.

<details class="tip" markdown>
<summary><strong>Indice : k3s ne redémarre pas</strong></summary>

La cause est presque toujours une erreur dans la politique. Lisez-la avec `sudo journalctl -u k3s -n 50 --no-pager | grep -i audit`. Pour revenir en arrière : `sudo rm /etc/rancher/k3s/config.yaml.d/20-audit.yaml`, puis `sudo systemctl restart k3s`. Les quatre niveaux attendus sont en annexe.

</details>

### Étape 3 : Jouer l'attaque

Un attaquant a pris le contrôle du pod `campus-postgres`. Il utilise le jeton de compte de service monté dans ce pod.

**À faire :** jouez les quatre actions, dans l'ordre.

**Terminal `lab`**

```bash
# La commande de l'attaquant : depuis le pod, demander les Secrets du namespace avec le jeton du pod
VOL='wget -qO- --no-check-certificate --header "Authorization: Bearer $(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" https://kubernetes.default.svc/api/v1/namespaces/campus/secrets'
# 1. Premier essai : refusé (403), ce compte n'a aucun droit
kubectl -n campus exec deploy/campus-postgres -- sh -c "$VOL"
# 2. Avec un accès administrateur volé, il s'ouvre une porte dérobée : tous les droits pour ce compte
kubectl create clusterrolebinding porte-derobee --clusterrole=cluster-admin --serviceaccount=campus:default
# 3. Second essai : les Secrets du Campus s'affichent
kubectl -n campus exec deploy/campus-postgres -- sh -c "$VOL" | head -c 300; echo
# 4. Refermez la porte
kubectl delete clusterrolebinding porte-derobee
```

### Étape 4 : Mener l'enquête

Chaque ligne du journal est un objet JSON ; `jq` filtre et met en forme.

**Terminal `lab`**

```bash
# Le chemin du journal, pour raccourcir la suite
AUDIT=/var/lib/rancher/k3s/server/logs/audit.log
# Qui a touché aux Secrets du Campus ? (sans le nœud, qui les lit pour démarrer les pods)
sudo cat $AUDIT | jq -c 'select(.objectRef.resource=="secrets" and .objectRef.namespace=="campus") | select(.user.username | startswith("system:node") | not)
  | {quand: .requestReceivedTimestamp[11:19], qui: .user.username, verbe: .verb, code: .responseStatus.code, depuis: .sourceIPs[0]}' | tail -5
# Qui a changé les droits, et au profit de qui ?
sudo cat $AUDIT | jq -c 'select(.objectRef.resource=="clusterrolebindings" and .objectRef.name=="porte-derobee")
  | {quand: .requestReceivedTimestamp[11:19], qui: .user.username, verbe: .verb, role: .requestObject.roleRef.name, pour: .requestObject.subjects}'
# Qui est entré dans un pod, et avec quelle commande ?
sudo cat $AUDIT | jq -r 'select(.objectRef.subresource=="exec" and .stage=="ResponseStarted")
  | "\(.requestReceivedTimestamp[11:19])  \(.user.username)  \(.objectRef.name)  \(.requestURI)"' | cut -c1-160
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
{"quand":"07:28:40","qui":"system:serviceaccount:campus:default","verbe":"list","code":403,"depuis":"10.42.0.7"}
{"quand":"07:29:33","qui":"system:serviceaccount:campus:default","verbe":"list","code":200,"depuis":"10.42.0.7"}
{"quand":"07:29:31","qui":"system:admin","verbe":"create","role":"cluster-admin","pour":[{"kind":"ServiceAccount","name":"default","namespace":"campus"}]}
…
07:29:33  system:admin  campus-postgres-594b8cb4fd-sw89n  /api/v1/namespaces/campus/pods/…/exec?command=sh&command=-c…
```

(heures en UTC ; votre kubeconfig k3s porte l'identité `system:admin`)

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Racontez l'attaque en trois lignes : qui, quoi, quand. Quelle ligne aurait dû déclencher une alerte **avant** le vol ?
2. Le binding a été créé par `system:admin`, l'identité du kubeconfig partagé par toute l'équipe. Que vous apprend le journal sur la **personne** ? Que faut-il changer ?
3. Que se passerait-il si la règle 1 était en `RequestResponse` ?

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

Ces deux fichiers se posent tels quels sur vos serveurs k3s, un nœud *server* après l'autre. Surveillez la taille du journal les premiers jours (`maxsize`, `maxbackup`), et donnez une identité par personne et une pour Bitbucket : sans cela, l'audit désigne toujours le même compte.

</div>

---

## Exercice 2 : Lire les événements et les logs d'un pod mort (6 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Les événements `Warning` disent ce qui échoue dans tout le cluster, mais Kubernetes les efface au bout d'**une heure** par défaut.
* Un conteneur qui redémarre perd ses logs, sauf ceux de sa vie **précédente** (`--previous`).

</div>

**À faire :** provoquez deux pannes, attendez trente secondes, puis cherchez leur trace.

**Terminal `lab`**

```bash
# Une image qui n'existe pas
kubectl -n campus run image-fantome --image=regaieg/campus:backend-9.9.9 --restart=Never
# Un programme qui écrit un message, puis s'arrête en erreur, en boucle
kubectl -n campus run plantage --image=alpine:3.20 -- sh -c 'echo "FATAL: mot de passe refuse pour campus"; sleep 3; exit 1'
# Laisse aux pannes le temps d'apparaître
sleep 30
# Tous les avertissements du cluster, les plus récents à la fin
kubectl get events -A --field-selector type=Warning --sort-by=.lastTimestamp | tail -8
# Les logs de la vie précédente du conteneur
kubectl -n campus logs plantage --previous
# Supprime les deux pods
kubectl -n campus delete pod image-fantome plantage --now
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
campus   12s   Warning   Failed    pod/image-fantome   Failed to pull image "regaieg/campus:backend-9.9.9": …
campus   5s    Warning   BackOff   pod/plantage        Back-off restarting failed container plantage …
FATAL: mot de passe refuse pour campus
```

Si `--previous` répond `previous terminated container … not found`, le conteneur n'a pas encore redémarré : attendez dix secondes et relancez.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le pod `plantage` est supprimé : où retrouver son message demain matin ?
2. Une image introuvable est-elle toujours une simple faute de frappe ? Quelle hypothèse de sécurité faut-il écarter ?

</div>

---

## Exercice 3 : Détecter une intrusion avec Falco (28 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Falco écoute les **appels système** du noyau : ouvrir un fichier, lancer un programme, se connecter. Un intrus peut effacer des logs, pas agir sans appels système.
* Falco **détecte**, il ne bloque pas. Et sans règle, pas d'alerte.

</div>

### Étape 1 : Vérifier Falco et préparer la lecture des alertes

**Terminal `lab`**

```bash
# Attend que Falco, son routeur et son interface soient prêts
kubectl -n falco rollout status daemonset/falco --timeout=180s
kubectl -n falco get pods
# Raccourci : les alertes du Campus des 2 dernières minutes (heure, gravité, règle, pod)
alertes() {
  kubectl -n falco logs daemonset/falco -c falco --since="${1:-2m}" \
    | jq -rR 'fromjson? | select(.output_fields["k8s.ns.name"]=="campus") | [.time[11:19], .priority, .rule, .output_fields["k8s.pod.name"]] | @tsv'
}
```

Falco surveille **toute la machine**, vous compris. Le raccourci ne garde que les pods du Campus. (Nouveau terminal ? Recollez la fonction.)

### Étape 2 : Déclencher des alertes

Le pod `campus-postgres` est toujours aux mains de l'attaquant. Chaque commande est inoffensive, mais ressemble à ce qu'il ferait.

**Terminal `lab`**

```bash
# 1. Il ouvre un shell interactif (tapez « exit » pour en sortir)
kubectl -n campus exec -it deploy/campus-postgres -- sh
```

```bash
# 2. Il lit les empreintes de mots de passe du système
kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null
# 3. Il utilise le gestionnaire de paquets, pour installer ses outils
kubectl -n campus exec deploy/campus-postgres -- apk info > /dev/null
# 4. Il cherche quels ports répondent sur un voisin : un scan interne
kubectl -n campus exec deploy/campus-postgres -- sh -c 'for p in 22 443 8080; do nc -z -w 1 campus-backend $p && echo "port $p : ouvert" || echo "port $p : ferme"; done'
# 5. Il dépose un fichier dans /etc
kubectl -n campus exec deploy/campus-postgres -- touch /etc/porte-derobee
# 6. Il lance un pod privilégié, d'où l'on voit les périphériques du nœud
kubectl apply -f pod-privilegie.yaml
kubectl -n campus wait --for=condition=Ready pod/pod-privilegie --timeout=60s
kubectl -n campus exec pod-privilegie -- ls /dev | wc -l
# Laisse quelques secondes à Falco, puis affiche les alertes
sleep 5; alertes 5m
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
07:29:30	Notice	Terminal shell in container	campus-postgres-…
07:29:22	Warning	Read sensitive file untrusted	campus-postgres-…
07:29:23	Error	Launch Package Management Process in Container	campus-postgres-…
07:29:27	Notice	Launch Suspicious Network Tool in Container	campus-postgres-…
07:32:41	Informational	Launch Privileged Container	pod-privilegie
```

(extrait ; d'autres lignes peuvent apparaître)

</details>

| Action | Règle déclenchée | Ce qu'elle trahit |
| :--- | :--- | :--- |
| shell interactif | `Terminal shell in container` | quelqu'un travaille **dans** le conteneur |
| `/etc/shadow` | `Read sensitive file untrusted` | recherche d'identifiants |
| `apk` | `Launch Package Management Process in Container` | l'image change en cours d'exécution |
| `nc` | `Launch Suspicious Network Tool in Container` | exploration du réseau interne |
| pod privilégié | `Launch Privileged Container` | tentative de sortie vers le nœud |
| fichier dans `/etc` | **aucune** | regardez bien : il manque une alerte |

**À faire :** le pod privilégié se voit aussi dans l'audit, avec **l'auteur** de la demande.

**Terminal `lab`**

```bash
# Les pods créés avec privileged: true, et par qui
sudo cat /var/lib/rancher/k3s/server/logs/audit.log | jq -c 'select(.objectRef.resource=="pods" and .verb=="create") | select(any(.requestObject.spec.containers[]?; .securityContext.privileged==true))
  | {quand: .requestReceivedTimestamp[11:19], qui: .user.username, pod: .objectRef.name, ns: .objectRef.namespace}'
# Supprime le pod privilégié
kubectl -n campus delete pod pod-privilegie --now
```

### Étape 3 : Écrire votre règle

`Launch Suspicious Network Tool in Container` est de gravité `Notice`, noyée parmi beaucoup d'autres. Or aucun pod du Campus n'a de raison de lancer `nc` : chez vous, c'est **critique**.

**C'est vous qui écrivez.** Le fichier `falco/regles-campus.yaml` contient une règle complète, qui couvre le fichier déposé dans `/etc`, et le squelette de la vôtre.

**À faire :** ouvrez `micro falco/regles-campus.yaml` et remplacez les `???`.

* la **liste** `campus_outils_reseau` contient au moins `nc`, `ncat`, `netcat`, `nmap` et `socat` ;
* la **condition** est vraie quand un processus **démarre**, dans un conteneur, dans le namespace `campus`, et que son nom figure dans la liste ;
* le **message** donne la ligne de commande complète et le nom du pod ;
* la **gravité** est `CRITICAL`.

| Brique | Ce qu'elle veut dire |
| :--- | :--- |
| `open_write` / `open_read` | un fichier est ouvert en écriture / en lecture |
| `spawned_process` | un programme vient d'être lancé |
| `container` | l'action a lieu dans un conteneur, pas sur le nœud |
| `%proc.cmdline`, `%proc.name` | la commande complète, le nom du programme |
| `%k8s.pod.name`, `%k8s.ns.name` | le pod et son namespace |

<details class="tip" markdown>
<summary><strong>Indice : utiliser la liste</strong></summary>

Dans la condition, une liste s'écrit par son **nom**, entre parenthèses, après `in`. Les valeurs, elles, ne sont écrites qu'une fois, dans `items`.

</details>

**À faire :** faites valider le fichier par Falco **avant** de le charger.

**Terminal `lab`**

```bash
# Envoie le fichier dans le pod Falco, qui le vérifie (-V) avec ses propres règles
kubectl -n falco exec -i daemonset/falco -c falco -- sh -c 'cat > /tmp/r.yaml && falco -V /etc/falco/falco_rules.yaml -V /tmp/r.yaml' < falco/regles-campus.yaml 2>/dev/null \
  | grep falco_load_results | jq -c '.falco_load_results[] | {name, successful, erreurs: [.errors[].message]}'
```

Résultat attendu : `"successful":true` sur les deux lignes. Sinon, le message d'erreur nomme ce que Falco n'a pas compris.

**À faire :** chargez la règle, puis recommencez les actions 4 et 5.

**Terminal `lab`**

```bash
# Ajoute votre fichier à l'installation (--reuse-values : garde tous les autres réglages)
helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values \
  --set-file 'customRules.regles-campus\.yaml=falco/regles-campus.yaml'
# Falco redémarre avec la nouvelle règle
kubectl -n falco rollout status daemonset/falco --timeout=180s
# Le scan interne et le fichier déposé (un nouveau nom : le précédent existe déjà)
kubectl -n campus exec deploy/campus-postgres -- sh -c 'nc -z -w 1 campus-backend 8080; touch /etc/porte-derobee-2'
sleep 5; alertes | grep Campus
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
07:32:22	Critical	Campus - Outil de reconnaissance reseau	campus-postgres-…
07:32:22	Error	Campus - Ecriture sous etc	campus-postgres-…
```

Rien ? Attendez une dizaine de secondes : juste après son démarrage, Falco relève encore les informations des pods. Puis relancez les deux dernières commandes, avec un autre nom de fichier.

</details>

### Étape 4 : Ouvrir l'interface des alertes

**À faire :** affichez le mot de passe, puis ouvrez l'accès depuis `lab`.

**Terminal `lab`**

```bash
# Le mot de passe de l'utilisateur admin
cat ~/atelier11/mdp-ui
# Rend l'interface accessible sur lab seulement (127.0.0.1), en arrière-plan
kubectl -n falco port-forward svc/falco-falcosidekick-ui 2802:2802 >/dev/null 2>&1 &
```

**PC (PowerShell)**, dans une **nouvelle** fenêtre à laisser ouverte :

```powershell
# Tunnel : le port 2802 de votre PC mène au port 2802 de lab
ssh -L 2802:localhost:2802 lab
```

**Navigateur :** ouvrez `http://localhost:2802`, connectez-vous avec `admin` et ce mot de passe, puis retrouvez votre règle dans la liste des événements.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Votre règle cherche un programme nommé `nc`. Comment un attaquant y échapperait-il ? Quel contrôle, vu aux ateliers précédents, rendrait ce scan inutile de toute façon ?
2. Vos sauvegardes lancent `kubectl exec … pg_dump` chaque nuit. Cela déclenche-t-il `Terminal shell in container` ? Que feriez-vous d'une règle qui sonne toutes les nuits pour rien ?

</div>

---

## Exercice 4 : Mettre les traces hors de portée (10 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* **Un log non centralisé est un log perdu** : un attaquant root sur le nœud commence par effacer les traces.
* Loki rassemble les logs des pods, l'audit et les alertes Falco : une seule requête croise les trois.

</div>

Promtail envoie déjà à Loki les logs de tous les pods **et** le fichier d'audit (`loki/valeurs-loki.yaml`) ; Falcosidekick y envoie les alertes.

**À faire :** ouvrez l'accès à Loki et interrogez les trois sources.

**Terminal `lab`**

```bash
# Rend Loki accessible sur lab, en arrière-plan
kubectl -n monitoring port-forward svc/loki 3100:3100 >/dev/null 2>&1 &
sleep 2
# Raccourci : exécute une requête LogQL sur la dernière heure et affiche les lignes trouvées
logql() {
  curl -sG http://localhost:3100/loki/api/v1/query_range --data-urlencode "query=$1" --data-urlencode "limit=${2:-5}" \
    | jq -r '.data.result[].values[][1]'
}
# 1. Audit : qui a touché aux Secrets du Campus ?
logql '{job="k3s-audit"} | json | objectRef_resource="secrets" | objectRef_namespace="campus" | user_username!~"system:node.*" | line_format "{{.verb}} {{.user_username}} {{.responseStatus_code}}"'
# 2. Falco : les alertes critiques
logql '{source="syscall", priority="Critical", k8s_ns_name="campus"}' | cut -c1-200
# 3. Logs applicatifs : le message du pod « plantage », supprimé depuis
logql '{namespace="campus"} |= "FATAL"'
```

| Morceau de LogQL | Ce qu'il fait |
| :--- | :--- |
| `{job="k3s-audit"}` | choisit une source par ses étiquettes |
| `\|= "FATAL"` | garde les lignes qui contiennent ce texte |
| `\| json` | découpe la ligne JSON : `user.username` devient `user_username` |

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Effacer les traces (sur votre machine de lab uniquement)</strong></p>

L'attaquant est root sur le nœud. Il vide le journal d'audit. Que reste-t-il ?

**Terminal `lab`**

```bash
# Vide le journal local
sudo truncate -s 0 /var/lib/rancher/k3s/server/logs/audit.log
# Cherche la porte dérobée dans le fichier : elle a disparu
sudo grep -c porte-derobee /var/lib/rancher/k3s/server/logs/audit.log
# La même recherche dans Loki
logql '{job="k3s-audit"} |= "porte-derobee"' 50 | wc -l
```

Résultat attendu : `0` dans le fichier, plusieurs lignes dans Loki.

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Ici, Loki tourne sur la **même** machine que k3s. La preuve est-elle vraiment à l'abri ? Que changez-vous en production ?

</div>

---

## Exercice 5 : Router une alerte critique (8 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une alerte que personne ne reçoit ne sert à rien ; une alerte toutes les cinq minutes non plus. On route **peu**, et seulement le grave.

</div>

**À faire :** déployez un récepteur de test, qui écrit dans ses logs tout ce qu'il reçoit, puis branchez-y Falcosidekick à partir de la gravité `critical`.

**Terminal `lab`**

```bash
# Le récepteur : il joue le rôle de Discord, Slack ou Teams
kubectl apply -f recepteur-webhook.yaml
kubectl -n falco rollout status deployment/recepteur-alertes --timeout=90s
# Les réglages ajoutés : l'adresse et la gravité minimale
cat falco/valeurs-webhook.yaml
# Applique ces réglages, en gardant les précédents
helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values -f falco/valeurs-webhook.yaml
kubectl -n falco rollout status deployment/falco-falcosidekick --timeout=90s
# Une action « Warning », puis une action « Critical »
kubectl -n campus exec deploy/campus-postgres -- cat /etc/shadow > /dev/null
kubectl -n campus exec deploy/campus-postgres -- nc -z -w 1 campus-backend 8080
# Qu'a reçu le récepteur ?
sleep 5; kubectl -n falco logs deployment/recepteur-alertes | grep -oE 'Campus - [A-Za-z ]+|Read sensitive file untrusted' | sort | uniq -c
```

Résultat attendu : seule `Campus - Outil de reconnaissance reseau` apparaît. La lecture de `/etc/shadow` (`Warning`) reste dans l'interface et dans Loki, sans déranger personne.

<details class="tip" markdown>
<summary><strong>Chez vous : envoyer l'alerte dans Discord, Slack ou Teams (facultatif)</strong></summary>

L'adresse d'un webhook est un **secret** : qui la connaît peut écrire dans votre salon. Ne l'écrivez dans aucun fichier du dépôt. Dans Bitbucket, c'est une variable **Secured**.

**Terminal `lab`**

```bash
# Saisit l'adresse sans l'afficher ni la laisser dans l'historique du terminal
read -rsp "Adresse du webhook Discord : " URL; echo
# Branche Discord, pour les alertes critiques seulement (slack.webhookurl et teams.webhookurl existent aussi)
helm upgrade falco falcosecurity/falco --version 9.2.2 -n falco --reuse-values \
  --set falcosidekick.config.discord.webhookurl="$URL" \
  --set falcosidekick.config.discord.minimumpriority=critical
unset URL
```

</details>

<details class="tip" markdown>
<summary><strong>Pour aller plus loin : une alerte Prometheus sur les refus de l'API (facultatif)</strong></summary>

Dans votre Prometheus existant, cette règle signale un robot ou un jeton volé qui essaie toutes les portes. À adapter à votre niveau normal de refus.

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: api-refus-anormaux
  namespace: monitoring
  labels:
    release: kube-prometheus-stack   # l'étiquette attendue par votre installation
spec:
  groups:
    - name: securite-api
      rules:
        - alert: RefusAPIAnormaux
          expr: sum(rate(apiserver_request_total{code=~"401|403"}[5m])) > 0.5
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "Beaucoup de requêtes refusées par l'API server"
```

N'installez pas `kube-prometheus-stack` sur `lab` en plus de Loki et Falco : la mémoire manquerait.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Choisissez **trois** alertes de cet atelier qui doivent réveiller quelqu'un la nuit. Pour chacune : qui la reçoit, et quel est son premier geste ?

</div>

---

## À retenir

* Trois regards complémentaires : l'**audit** dit qui a parlé à l'API, les **événements** ce qui échoue, **Falco** ce que fait un processus dans un pod.
* k3s n'écrit aucun audit log par défaut : une politique et quelques arguments suffisent. Jamais `Request` ni `RequestResponse` sur les Secrets.
* Sans règle, pas d'alerte : ajoutez aux règles de Falco celles que **votre** application rend évidentes.
* Un log qui reste sur la machine attaquée est un log perdu : envoyez-le ailleurs.
* Routez peu d'alertes, mais des vraies, vers quelqu'un qui sait quoi faire.

Vous savez maintenant contrôler les fichiers **avant** le déploiement (atelier 10) et surveiller **après**. Il reste à relier les deux : l'atelier 12 construit la chaîne de contrôle complète, de la build à la production.

---

## Critères de Validation (Checklist)

- [ ] `/var/lib/rancher/k3s/server/logs/audit.log` existe et contient la création de `porte-derobee` (ou Loki, après l'exercice 4).
- [ ] Vous avez retrouvé dans l'audit un accès refusé (`403`), puis réussi (`200`), du compte `system:serviceaccount:campus:default`.
- [ ] `alertes` montre un shell, une lecture de `/etc/shadow` et un outil réseau dans `campus-postgres`.
- [ ] Votre règle `Campus - Outil de reconnaissance reseau` se déclenche en `Critical` et se voit dans l'interface.
- [ ] Loki renvoie encore la trace de `porte-derobee` quand le fichier local est vide.
- [ ] Le récepteur de webhook a reçu l'alerte critique, et pas l'avertissement.

---

## Nettoyage

**L'audit reste activé** : c'est le bon réglage. Le reste libère la mémoire pour les ateliers suivants.

**Terminal `lab`**

```bash
# Arrête les accès ouverts en arrière-plan
pkill -f "port-forward svc/"
# Désinstalle Falco, Loki et leurs namespaces
helm uninstall falco -n falco
helm uninstall loki -n monitoring
kubectl delete namespace falco monitoring
# Supprime le Campus et, par sécurité, le binding de démonstration
kubectl delete namespace campus
kubectl delete clusterrolebinding porte-derobee --ignore-not-found
# Supprime le dossier de travail (gardez une copie de falco/regles-campus.yaml)
cd ~ && rm -rf ~/atelier11
```

---

## Annexe : les niveaux de `audit-policy.yaml`, en cas de blocage

| Règle | Niveau |
| :--- | :--- |
| 1. Secrets, ConfigMaps, jetons | `Metadata` |
| 2. `pods/exec`, `attach`, `portforward` | `RequestResponse` |
| 3. Changements RBAC | `RequestResponse` |
| 4. Sondes de santé | `None` |
