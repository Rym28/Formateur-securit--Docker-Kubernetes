# Atelier 03 : Analyser une architecture conteneurisée et lister ses principaux risques

### Objectifs Pédagogiques :
* **Cartographier** la surface d'attaque d'une application conteneurisée : ports, flux, identités, secrets, images.
* **Prouver** chaque risque par une commande rejouable, au lieu de le supposer.
* **Rattacher** chaque risque à l'un des 7 vecteurs d'attaque et à un référentiel (CIS Docker, CIS Kubernetes, guide de durcissement k3s).
* **Prioriser** les risques avec une matrice probabilité × impact, en tenant compte des attaques automatisées.
* **Restituer** une analyse et la confronter à celle d'un pair.

> Programme Dawan CYB102776-F : Module 1 « Comprendre les risques et principes de sécurité des conteneurs » · **Atelier fil rouge** : « Analyser une architecture conteneurisée simple et lister ses principaux risques » · Objectif 1 · Durée : 60 min

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Environnement-k3s/README.md) : `ssh lab` fonctionne, `kubectl get nodes` affiche `lab` en `Ready`.
* **Atelier autonome :** l'étape 0 redéploie le Campus dans son état de départ. Aucun autre atelier n'est supposé fait.
* **Travail individuel**, puis restitution croisée à deux (5 min).
* **Livrable :** `~/livrables/RISQUES.md`, avec **au moins 8 risques prouvés et priorisés**. Gardez-le : l'atelier 14 en tire votre plan de durcissement.
* Le libellé en gras au-dessus de chaque bloc indique où taper : **PC (PowerShell)** ou **Terminal `lab`**.

</div>

---

## Contexte Métier

L'équipe de l'Université Horizon s'est formée seule. Le Campus Summer Portal tourne sur **son propre cluster k3s**, il est livré par **Bitbucket Pipelines**, et tout fonctionne. Cette semaine, un établissement voisin a été compromis : une base exposée, un mot de passe faible, trouvés par un robot en pleine nuit. La direction pose une seule question : « **Et nous ?** »

Vous êtes l'auditeur. Vous avez une heure, la machine, et une règle : **un risque sans preuve n'est qu'une opinion**. Pour chaque faiblesse, raisonnez aussi comme le robot d'en face : que voit-il, qu'en fait-il, et jusqu'où va-t-il ?

```text
        Robot d'attaque (Internet)              Pod compromis (déjà dedans)
                 │ que voit-il ?                        │ que peut-il joindre ?
                 ▼                                      ▼
 ┌────────────────────────── machine lab ─────────────────────────────────┐
 │  hôte : SSH, Docker (socket), k3s (API server, kubelet, SQLite)        │
 │                                                                        │
 │  namespace campus :  frontend ──► backend ──► postgres                 │
 │                      (Nginx)     (Spring)    (PostgreSQL)              │
 └────────────────────────────────────────────────────────────────────────┘
                 ▲
                 │ d'où viennent les images et le chart ?
          Docker Hub, dépôt Git
```

| Temps | Séquence | Durée |
| :--- | :--- | :---: |
| Étape 0 | Déployer, lancer le scan des images, ouvrir le livrable | 5 min |
| Exercice 1 | Ce que voit un robot depuis l'extérieur | 10 min |
| Exercice 2 | Ce que peut faire un pod compromis | 12 min |
| Exercice 3 | Les secrets | 8 min |
| Exercice 4 | Les images et l'hôte Docker | 10 min |
| Exercice 5 | Prioriser, face à un attaquant automatisé | 10 min |
| Exercice 6 | Restitution croisée | 5 min |

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* **C'est vous qui écrivez.** Chaque exercice donne des **pistes** sous forme de questions. À vous de trouver la commande qui répond, puis d'écrire la ligne du registre : **risque, commande, extrait**. Les réponses ne sont pas dans cet énoncé.
* **Remplissez `RISQUES.md` au fur et à mesure**, pas à la fin. Gardez un second terminal ouvert dessus.
* Huit risques suffisent : les pistes en contiennent davantage. Si une piste vous résiste plus de 4 minutes, passez à la suivante.
* Une piste peut aussi montrer que **quelque chose va bien**. Notez-le : un bon audit dit aussi ce qui est déjà protégé.
* Les encadrés **« Indice »** sont repliés. Ils donnent une commande à explorer ou un endroit où regarder, jamais la conclusion.
* Pour modifier un fichier sur `lab` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter.

</div>

<div class="admonition danger" markdown>
<p class="admonition-title"><strong>Règle du jeu : votre machine de lab, et rien d'autre</strong></p>

Vous allez sonder des ports, lire des secrets et abuser du démon Docker. Faites-le **uniquement** sur votre machine `lab`. Les mêmes gestes sur un système pour lequel vous n'avez pas d'autorisation écrite, y compris celui d'un collègue ou d'un client, sont un délit (articles 323-1 et suivants du Code pénal).

</div>

---

## Étape 0 : Préparer l'audit

**À faire :** redéployez le Campus dans son état de départ, copiez le gabarit du livrable, puis lancez le scan des trois images **en arrière-plan** : il dure plusieurs minutes, vous lirez ses résultats à l'exercice 4.

**PC (PowerShell)**

```bash
# Ouvre un terminal sur la machine de lab
ssh lab
```

**Terminal `lab`**

```bash
# Remet le Campus dans son état de départ, volontairement non sécurisé
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml
# Crée le dossier des livrables et le dossier de travail de l'atelier
mkdir -p ~/livrables ~/atelier03
# Copie le gabarit du livrable (-n : n'écrase pas une version déjà commencée)
cp -n ~/formation/ateliers/03-Analyser-Risques-Architecture/starter/RISQUES.md ~/livrables/RISQUES.md
# Lance le scan des trois images en arrière-plan : un rapport JSON par image dans ~/atelier03
nohup sh -c 'for i in regaieg/campus:frontend-1.0.0 regaieg/campus:backend-1.0.0 postgres:16-alpine; do
  nom=$(echo "$i" | tr "/:" "__")
  trivy image -q --scanners vuln --severity HIGH,CRITICAL --format json -o "$HOME/atelier03/$nom.json" "$i"
done' > ~/atelier03/trivy.log 2>&1 &
# Attend que les trois Deployments soient disponibles (3 min au plus)
kubectl wait --for=condition=Available deployment --all -n campus --timeout=180s
```

| Élément | Ce qu'il fait |
| :--- | :--- |
| `nohup … &` | Laisse tourner le scan en arrière-plan, même si la session se ferme |
| `--scanners vuln` | Cherche seulement les vulnérabilités (pas les secrets ni les erreurs de configuration) |
| `--severity HIGH,CRITICAL` | Ne garde que les deux niveaux les plus graves |
| `--format json -o …` | Écrit un rapport exploitable par `jq` |

**À faire :** ouvrez le livrable dans un **second** terminal `lab` (`micro ~/livrables/RISQUES.md`). Lisez les échelles du §2 et la ligne d'exemple n° 0, puis complétez l'en-tête.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
deployment.apps/campus-backend condition met
deployment.apps/campus-frontend condition met
deployment.apps/campus-postgres condition met
```

</details>

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**Terminal `lab`**

```bash
# Supprime le Campus et les pods d'essai qu'il contient
kubectl delete namespace campus --ignore-not-found
# Supprime les rapports de scan et les fichiers d'essai
rm -rf ~/atelier03
# Seulement si vous voulez aussi recommencer le livrable (votre travail est conservé en .bak)
mv ~/livrables/RISQUES.md ~/livrables/RISQUES.md.bak
```

Puis reprenez l'étape 0.

</details>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre les 7 vecteurs d'attaque</strong></p>

| | Vecteur | La question à se poser |
| :---: | :--- | :--- |
| V1 | Images malveillantes | Qui a fabriqué cette image, et que contient-elle vraiment ? |
| V2 | Permissions excessives | De quels droits ce processus ou cet utilisateur dispose-t-il sans en avoir besoin ? |
| V3 | Isolation limitée | Que peut atteindre un conteneur compromis : ses voisins, le réseau, le noyau, l'hôte ? |
| V4 | RBAC laxiste | Quelle identité porte-t-il auprès de l'API server, et avec quels droits ? |
| V5 | Registres non sécurisés | D'où viennent les images, par quel canal, et qui peut y écrire ? |
| V6 | Supply chain compromise | Par où un tiers pourrait-il modifier ce qui est livré : dépendance, build, dépôt, tag ? |
| V7 | Fuites de secrets | Où le secret est-il écrit, et qui peut le lire ? |

Un même risque touche souvent deux vecteurs : choisissez celui que l'attaquant exploite **en premier**. Une exposition réseau se range en V3.

</div>

<details class="tip" markdown>
<summary><strong>Aide-mémoire : où trouver une référence CIS</strong></summary>

Les numéros changent d'une version du benchmark à l'autre : citez toujours **la section et l'intitulé**.

| Référentiel | Sections utiles |
| :--- | :--- |
| **CIS Docker Benchmark** | 1 « Host Configuration » (qui contrôle le démon) · 2 « Docker daemon configuration » · 4 « Container Images and Build File » (utilisateur, images de confiance, correctifs, secrets) · 5 « Container Runtime Configuration » (mémoire, CPU, privilèges, montages) |
| **CIS Kubernetes Benchmark** | 1.2 « API Server » · 3 « Control Plane Configuration » (authentification, journalisation) · 4.2 « Kubelet » · 5.1 « RBAC and Service Accounts » · 5.2 « Pod Security Standards » · 5.3 « Network Policies and CNI » · 5.4 « Secrets Management » · 5.5 « Extensible Admission Control » · 5.7 « General Policies » |
| **k3s** | « CIS Hardening Guide » et « CIS Self-Assessment Guide », rubrique *Security* de <https://docs.k3s.io/security> |

Certains risques n'ont pas d'entrée CIS directe : écrivez « hors CIS » et citez une autre source (guide NSA/CISA, ANSSI, OWASP).

</details>

---

## Exercice 1 : Ce que voit un robot depuis l'extérieur

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* La surface exposée n'est pas ce que vous **pensez** avoir ouvert, mais ce qui **répond**.
* Une porte fermée par le seul pare-feu du cloud reste une porte : une règle de trop, et elle s'ouvre.

</div>

**À faire :** répondez à chaque piste par une commande, puis écrivez les risques trouvés dans `RISQUES.md`.

* **Piste 1.1 : les ports.** Quels ports de `lab` écoutent sur **toutes** les interfaces, et non sur `127.0.0.1` seulement ? Lesquels appartiennent à k3s ?
* **Piste 1.2 : les Services.** Quels Services du cluster sont joignables **depuis l'extérieur** du cluster ? Pour chacun : « est-ce voulu, et par qui ? » Prouvez que le plus surprenant accepte une connexion sur l'adresse IP du nœud.
* **Piste 1.3 : l'application.** Le frontend relaie plus que `/api/`. Qu'obtient un visiteur **anonyme** en suivant l'autre chemin relayé ? Trouvez ce qui, dans la liste, est le plus dangereux, et prouvez ce qu'il livre.
* **Piste 1.4 : le transport.** Un étudiant dépose sa candidature par l'Ingress. Ses données sont-elles chiffrées entre son navigateur et Traefik ?
* **Piste 1.5 : la porte d'entrée.** L'API server et le kubelet répondent-ils à un inconnu, sans certificat ? Que peut-il tout de même apprendre ?

<details class="tip" markdown>
<summary><strong>Indice 1.1 et 1.2 : les ports à l'écoute, et ceux qui ne se voient pas</strong></summary>

* `sudo ss -tlnp` liste les sockets TCP à l'écoute (`-l`), en numérique (`-n`), avec le processus (`-p`). Une adresse `*` ou `0.0.0.0` signifie « toutes les interfaces ».
* Les ports des Services n'apparaissent en général **pas** dans `ss` : ce sont des règles iptables posées par kube-proxy, pas des sockets. Cherchez-les du côté de `kubectl get services`, dans tous les namespaces, et lisez la colonne `PORT(S)`.
* Tester un port sans rien installer : `timeout 3 bash -c '</dev/tcp/<ip>/<port>' && echo OUVERT`. L'adresse du nœud : `hostname -I`.

</details>

<details class="tip" markdown>
<summary><strong>Indice 1.3 : suivre le chemin relayé</strong></summary>

La configuration de Nginx est dans `~/formation/campus-app/frontend/nginx.conf`. Spring Boot Actuator publie son propre sommaire à sa racine (`/actuator`) : passez-le à `jq '._links | keys'`.

Nginx ne relaie que les chemins qui commencent par `/actuator/` : si le sommaire ne répond pas à travers lui, demandez-le au backend depuis un pod du cluster (`campus-backend:8080/actuator`), puis vérifiez chaque endpoint **à travers le frontend** (`/actuator/<nom>`) : c'est ce que voit le visiteur. `env` masque ses valeurs par des `******`, mais un autre endpoint livre **toute la mémoire** du programme. Enregistrez sa réponse dans `~/atelier03/`, puis cherchez-y du texte lisible avec `strings` et `grep`. Que chercher ? Le nom d'une variable sensible du backend.

</details>

<details class="tip" markdown>
<summary><strong>Indice 1.4 et 1.5 : TLS, API server, kubelet</strong></summary>

* `kubectl describe ingress` indique si une section TLS existe.
* `curl -sk https://<ip>:<port>/…` interroge en HTTPS sans vérifier le certificat. Essayez `/version` sur l'API server, `/pods` sur le kubelet, et lisez le **code** de la réponse.
* Le certificat présenté par un serveur est public : `openssl s_client -connect …`, puis `openssl x509 -noout -issuer`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le groupe de sécurité du cloud ne laisse passer que SSH vers `lab`. Faut-il tout de même inscrire ces expositions au registre ? Avec quelle probabilité ?
2. Quel réglage, dans quel fichier, rend les endpoints de la piste 1.3 visibles ? Était-ce une décision, ou un confort de développement ?

</div>

---

## Exercice 2 : Ce que peut faire un pod compromis

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* La question n'est pas seulement « peut-on entrer ? » mais « **une fois entré, jusqu'où va-t-on ?** » : utilisateur, jeton, réseau, ressources.

</div>

**À faire :** supposez qu'une faille de l'application donne un shell à l'attaquant dans un pod du namespace `campus`. Répondez aux pistes et complétez `RISQUES.md`.

* **Piste 2.1 : l'utilisateur.** Sous quel utilisateur tourne chacun des trois conteneurs ? Le manifest pose-t-il un `securityContext` ?
* **Piste 2.2 : l'identité.** Quel ServiceAccount portent les pods ? Son jeton est-il monté dans le conteneur, alors que l'application n'appelle jamais l'API Kubernetes ? Quels droits donne-t-il **aujourd'hui** ?
* **Piste 2.3 : le voisinage.** Un pod sans aucun rapport avec le Campus, lancé dans un **autre** namespace, peut-il ouvrir une connexion vers la base de données ? Combien de NetworkPolicies le cluster contient-il ?
* **Piste 2.4 : les ressources.** Qu'arrive-t-il si le pod compromis se met à miner de la cryptomonnaie ? Quelle classe de qualité de service (QoS) Kubernetes a-t-il donnée aux pods du Campus ?
* **Piste 2.5 : la garde à l'entrée.** Que se passe-t-il si l'on demande au namespace `campus` d'accepter un conteneur **privilégié** ?

<details class="tip" markdown>
<summary><strong>Indice 2.1 et 2.2 : utilisateur et jeton</strong></summary>

* `kubectl exec -n campus deploy/<nom> -- <commande>` exécute une commande dans un conteneur. Quelle commande Linux affiche l'utilisateur courant ? Pour `postgres`, distinguez l'utilisateur du `exec` et celui du serveur : la commande `ps` les montre.
* Le jeton est monté sous `/var/run/secrets/kubernetes.io/serviceaccount/`.
* `kubectl auth can-i --list --as=system:serviceaccount:<namespace>:<compte> -n <namespace>` liste les droits d'un ServiceAccount.

</details>

<details class="tip" markdown>
<summary><strong>Indice 2.3 : joindre la base depuis un pod étranger</strong></summary>

Lancez un pod jetable dans le namespace `default` avec `kubectl run … --rm -i --restart=Never --image=curlimages/curl:8.11.1 -- <arguments de curl>`. `curl` sait ouvrir une simple connexion TCP : `-sv -m 3 telnet://<hôte>:<port>` ; la ligne utile contient `Connected` (la commande se termine ensuite par un délai dépassé : c'est normal). Depuis un autre namespace, le nom court du Service ne suffit pas.

</details>

<details class="tip" markdown>
<summary><strong>Indice 2.4 et 2.5 : QoS et pod privilégié</strong></summary>

* La classe est dans le champ `.status.qosClass` de chaque pod : `kubectl get pods -o custom-columns=…`. Cherchez dans la documentation ce que signifie `BestEffort`, et qui est évincé en premier quand la mémoire manque.
* `kubectl get namespace campus --show-labels` : cherchez une étiquette `pod-security.kubernetes.io/…`.
* Inutile de laisser tourner un vrai pod privilégié : `--dry-run=server` envoie la demande à l'API server, qui la contrôle entièrement **sans rien créer**. Écrivez un pod minimal avec `securityContext.privileged: true`.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le jeton trouvé à la piste 2.2 a peu de droits. Pourquoi est-ce tout de même un risque dans six mois ?
2. Parmi vos constats, lequel transforme la compromission **d'un** pod en compromission **de toute l'application** ?

</div>

---

## Exercice 3 : Où sont les secrets ?

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un secret se protège partout où il est **copié** : fichier source, chart, API, variable d'environnement, base du cluster, mémoire.

</div>

**À faire :** suivez le mot de passe de la base à la trace. Combien d'endroits différents trouvez-vous ?

* **Piste 3.1 : dans l'API.** Que faut-il faire pour lire le mot de passe quand on a le droit `get secrets` ?
* **Piste 3.2 : dans le dépôt.** Où le mot de passe est-il écrit en clair dans les fichiers du projet ? Que vaut-il face à un dictionnaire ?
* **Piste 3.3 : sur le disque du serveur.** k3s range l'état du cluster dans une base SQLite. Le mot de passe y est-il lisible ?
* **Piste 3.4 : les clés du cluster.** Quelle identité porte votre `~/.kube/config` ? Combien de temps une copie volée resterait-elle valable ?

<details class="tip" markdown>
<summary><strong>Indice 3.1 et 3.2</strong></summary>

* `kubectl get secret … -o jsonpath=…` renvoie une valeur encodée. Un encodage se défait sans clé.
* `grep -rn "password" <dossier>` sur `~/formation/campus-app/campus-chart` et `~/formation/ateliers/commun` (`-i` : sans tenir compte des majuscules). Un fichier versionné dans Git garde aussi ses **anciennes** valeurs.

</details>

<details class="tip" markdown>
<summary><strong>Indice 3.3 : lire la base SQLite</strong></summary>

La base est `/var/lib/rancher/k3s/server/db/state.db`, accompagnée d'un journal `state.db-wal` où se trouvent les écritures récentes. Le dossier est réservé à root : `sudo sh -c 'strings …/state.db*'` lit les deux ; filtrez avec `grep`.

Pour viser la bonne ligne : table `kine`, colonne `name`, clé `/registry/secrets/<namespace>/<nom>`. La colonne `value` est binaire : demandez `hex(value)` à `sqlite3`, puis décodez avec `xxd -r -p | strings`.

</details>

<details class="tip" markdown>
<summary><strong>Indice 3.4 : lire son propre certificat</strong></summary>

Le certificat est dans le kubeconfig, en base64 : `kubectl config view --raw -o jsonpath='{.users[0].user.client-certificate-data}'`, puis `base64 -d`, puis `openssl x509 -noout -subject -enddate`. Cherchez ce que signifie le groupe (champ `O`).

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Changer le mot de passe dans `values.yaml` et committer suffit-il à clore le risque ? Pourquoi ?
2. Une sauvegarde quotidienne de `lab` part vers un stockage cloud. Que contient-elle de sensible ?

</div>

---

## Exercice 4 : Les images et l'hôte Docker

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un tag est une **étiquette mobile** ; seul un digest `sha256:` désigne toujours le même contenu.
* Le démon Docker tourne en root : y avoir accès n'est jamais un droit anodin.

</div>

**À faire :** exploitez les rapports lancés à l'étape 0, puis regardez la machine elle-même.

* **Piste 4.1 : les vulnérabilités.** Combien de CVE `HIGH` et `CRITICAL` par image ? Choisissez **une** CVE critique qui a une version corrigée, et notez le paquet, la version installée et la version corrigée.
* **Piste 4.2 : la provenance.** Les images sont-elles désignées par tag ou par digest ? De quel registre viennent-elles, et qui peut y pousser un nouveau `backend-1.0.0` ?
* **Piste 4.3 : le groupe docker.** Votre compte est-il dans le groupe `docker` ? Prouvez qu'il suffit, **sans `sudo`**, pour lire un fichier réservé à root. Quel fichier intéresserait le plus un attaquant sur un serveur k3s ?
* **Piste 4.4 : les traces.** Si un intrus a utilisé l'API server cette nuit, où le verriez-vous ?

<details class="tip" markdown>
<summary><strong>Indice 4.1 : exploiter un rapport JSON de Trivy</strong></summary>

`ls -lh ~/atelier03` montre les rapports déjà écrits ; `cat ~/atelier03/trivy.log` explique une éventuelle erreur. Les vulnérabilités sont rangées sous `.Results[].Vulnerabilities[]?`, avec les champs `VulnerabilityID`, `PkgName`, `InstalledVersion`, `FixedVersion`, `Severity`. Pour compter :

```bash
# Nombre de vulnérabilités par gravité dans un rapport (changez le nom du fichier pour les autres images)
jq -r '.Results[].Vulnerabilities[]?.Severity' ~/atelier03/regaieg_campus_backend-1.0.0.json | sort | uniq -c
```

Pour choisir une CVE : `select(.Severity=="CRITICAL" and .FixedVersion!=null)`. Aucune critique corrigeable dans une image ? Prenez une `HIGH`.

</details>

<details class="tip" markdown>
<summary><strong>Indice 4.3 : le démon Docker tourne en root</strong></summary>

Qui a accès au démon peut lui demander de monter **n'importe quel** dossier de l'hôte dans un conteneur (`docker run --rm -v <hôte>:<conteneur> alpine:3.21 …`), où il est root. Cherchez dans `/etc/rancher/k3s/` un fichier en `600 root` : que contient-il ? Contentez-vous de prouver que vous le **lisez** (par exemple en comptant une ligne avec `grep -c`) : n'en recopiez jamais le contenu dans le livrable.

</details>

<details class="tip" markdown>
<summary><strong>Indice 4.4 : chercher un journal d'audit</strong></summary>

L'API server n'écrit un journal d'audit que si on le lui demande, par l'option `audit-log-path`. Sur k3s, les options se donnent dans `/etc/rancher/k3s/config.yaml` ou sur la ligne de commande du service (`systemctl cat k3s`). L'absence d'un fichier est aussi une preuve.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Toutes les CVE `CRITICAL` du rapport sont-elles **exploitables** sur le Campus ? Que regarder pour les départager ?
2. Le compte Docker Hub de l'équipe est compromis et `backend-1.0.0` est remplacé. Que faudrait-il pour que k3s tire la nouvelle image ? Et avec un digest ?

</div>

---

## Exercice 5 : Prioriser, face à un attaquant automatisé

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une liste de risques n'aide personne tant qu'elle n'est pas **ordonnée**.
* L'automatisation fait monter la **probabilité** de tout ce qui est visible de l'extérieur et reconnaissable par une machine.

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Comprendre les attaques automatisées par IA</strong></p>

```text
 Balayer ───► Reconnaître ───► Choisir l'attaque ───► Exploiter ───► Rebondir
 tout IPv4    bannière,        CVE ou mot de          essais en       jeton, secrets,
 en continu   certificat,      passe par défaut       parallèle       réseau interne
              chemins connus
 ◄─ automatisé depuis longtemps ─►◄─── ce que les modèles de langage accélèrent ───►
```

| Constat | Ce que cela change |
| :--- | :--- |
| Des moteurs comme Shodan ou Censys indexent en continu les services exposés | « Personne ne connaît notre adresse » n'est pas une protection |
| En décembre 2021, Log4Shell a été exploitée massivement **dans les heures et les jours** suivant sa publication ; Mandiant a mesuré pour 2023 un délai moyen d'exploitation d'environ **5 jours**, contre une trentaine les deux années précédentes | Un cycle de correctifs mensuel laisse une fenêtre ouverte |
| En 2024, des chercheurs de l'université de l'Illinois ont montré qu'un agent bâti sur un grand modèle de langage exploitait la plupart des failles connues d'un petit échantillon **à partir de leur seule description CVE** | Écrire l'exploit n'est plus l'étape lente : le délai de correctif devient une défense majeure |
| Un robot n'a ni fatigue ni cible préférée | Une « petite » université est une cible comme une autre |

L'IA n'invente pas ici de nouvelle faille : elle raccourcit le temps entre **votre erreur** et **son exploitation**.

</div>

**À faire :** dans `RISQUES.md` :

1. Notez **P** et **I** de chaque risque (échelles du §2), calculez la criticité et la priorité.
2. Placez les numéros dans la matrice du §4. Si tout est en P1, vos notes ne trient rien : reprenez-les en comparant les risques **deux à deux**.
3. Choisissez les **trois** risques à traiter en premier (§5), avec une phrase de justification et une première mesure.
4. Répondez au §6 : que trouverait un robot **en premier** sur votre Campus, si le pare-feu du cloud était ouvert ?
5. Vérifiez au §7 combien de vecteurs vous couvrez : visez **au moins 5 sur 7**.

<details class="tip" markdown>
<summary><strong>Indice : noter sans se tromper d'échelle</strong></summary>

* **Probabilité :** de quel accès l'attaquant a-t-il besoin **avant** de pouvoir exploiter ce risque ? Aucun, ou n'importe quel pod : 3. Un compte, un composant précis ou le réseau interne : 2. Root sur l'hôte : 1.
* **Impact :** imaginez l'attaque réussie. Qui appelez-vous ? Personne : 1. L'équipe : 2. La direction et la CNIL (données personnelles d'étudiants) : 3.
* Des risques s'**enchaînent** : une exposition moyenne qui livre le mot de passe d'une base exposée n'a plus rien de moyen.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Racontez en trois phrases la **chaîne d'attaque** la plus courte entre un visiteur anonyme et les données des étudiants. Quels numéros de votre registre relie-t-elle ?
2. Quelle **seule** correction casse cette chaîne au plus tôt ?

</div>

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Chez vous : k3s et Bitbucket</strong></p>

Quatre vérifications à faire sur vos serveurs, en lecture seule, dès votre retour :

* `kubectl get svc -A | grep -E "NodePort|LoadBalancer"` : chaque ligne a-t-elle un propriétaire et une raison ?
* `sudo ls -l /etc/rancher/k3s/k3s.yaml` : toujours `600 root` ? Combien de copies, dont une dans les variables Bitbucket ?
* `kubectl get networkpolicy -A` : une réponse vide signifie que tous vos pods se parlent.
* Depuis une connexion extérieure (4G) : les ports 6443 et 10250 de vos serveurs répondent-ils ?

</div>

---

## Exercice 6 : Restitution croisée

**À faire :** à deux, 2 minutes chacun, puis 1 minute de synthèse.

1. Présentez vos **trois** risques prioritaires, preuve à l'appui. Votre binôme joue la direction : il demande « et alors ? » jusqu'à ce que l'impact soit compréhensible sans vocabulaire technique.
2. Comparez vos registres : quel risque l'autre a-t-il trouvé et pas vous ? **Ajoutez-le**, avec sa preuve rejouée sur votre machine.
3. Trouvez un risque noté différemment et mettez-vous d'accord sur sa note.

---

## À retenir

* Un risque s'écrit avec une **preuve rejouable** : elle servira aussi à vérifier la correction.
* La surface d'attaque se mesure : `ss` pour l'hôte, `kubectl get svc -A` pour les ports que `ss` ne montre pas.
* Les réglages par défaut privilégient la facilité de démarrage, pas le cloisonnement : réseau entre pods, jetons, admission des pods, stockage des Secrets et journalisation sont **à votre charge**.
* Sur un serveur k3s, qui est **root sur l'hôte** est **administrateur du cluster**.
* La priorité vient de la **probabilité × impact** et des **enchaînements**, pas de la gravité d'une CVE isolée.
* Face à un attaquant automatisé, deux leviers dominent : **exposer moins** et **corriger vite**.

Vous savez ce qui ne va pas, preuves en main. Rien n'est encore corrigé : l'atelier 04 commence par le premier maillon, l'image et l'exécution des conteneurs.

---

## Critères de Validation (Checklist)

- [ ] `~/livrables/RISQUES.md` contient **au moins 8 risques**, sans compter l'exemple n° 0.
- [ ] Chaque risque a une **commande** et un **extrait de résultat** obtenus sur votre machine.
- [ ] Au moins **5 vecteurs** sur 7 sont représentés, et chaque ligne cite une référence (ou « hors CIS » et une autre source).
- [ ] Chaque risque a ses notes P et I, et figure dans la matrice ; les trois priorités sont justifiées.
- [ ] Le §6 (robot d'attaque) est rempli.
- [ ] Un risque trouvé par votre binôme a été ajouté et rejoué.
- [ ] Le livrable ne contient **ni clé, ni jeton, ni certificat** recopié.

---

## Nettoyage

**À faire :** supprimez les fichiers d'essai. L'un d'eux peut contenir toute la mémoire du backend, mot de passe compris. **Gardez** `~/livrables/RISQUES.md`, et laissez le namespace `campus`.

**Terminal `lab`**

```bash
# Supprime les rapports de scan et la copie de la mémoire du backend
rm -rf ~/atelier03
# Vérifie que le livrable est toujours là
ls -l ~/livrables/RISQUES.md
# Vérifie qu'aucun pod d'essai ne reste dans default (ni dans campus, hormis les trois du Campus)
kubectl get pods -n default
kubectl get pods -n campus
```
