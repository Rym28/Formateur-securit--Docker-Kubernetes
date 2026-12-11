# Atelier 08 : Observabilité avec Prometheus et Grafana

### Objectifs Pédagogiques :
* **Exposer** les métriques de l'API Padel365 au format Prometheus (`/actuator/prometheus`) en ajoutant une dépendance Micrometer.
* **Configurer** la collecte de ces métriques par Prometheus avec un `ServiceMonitor`, et **vérifier** la cible.
* **Construire** un tableau de bord Grafana : importer le tableau RED de l'équipe, puis y ajouter un panneau.

> Programme MG7080 : chapitre 9 « Observabilité avec Prometheus, Grafana et OpenTelemetry » · Objectif 8

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Prérequis et modalités</strong></p>

* **Environnement :** celui de l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md). Le Learner Lab est démarré, AWS CloudShell est ouvert en région `us-east-1`, `ssh bootstrap` fonctionne et `kubectl get nodes` affiche 3 nœuds `Ready`. Tous les outils (Docker, `kubectl`, Helm, `k6`) sont déjà sur `bootstrap`.
* **Fournis par le formateur :** votre identifiant GitLab.
* **Créé à l'Atelier 00 :** votre jeton d'accès GitLab (exercice 1, étape 4).
* Les adresses de l'usine (`$GITLAB_URL`, `$REGISTRE`) ont été enregistrées à l'[Atelier 00](../00-Installation-Cluster-CloudShell/README.md) ; si `echo $GITLAB_URL` n'affiche rien, fermez puis rouvrez le terminal `bootstrap`.
* **Jeton GitLab :** il doit avoir les portées `read_repository`, `read_registry` et `write_registry`. Celui de l'[Atelier 01](../01-Git-Workflow-Collaboratif/README.md) (`read_repository`, `write_repository`) ne donne pas accès au registre : créez-en un nouveau (avatar → *Edit profile* → *Access* → *Personal access tokens* → *Generate token* → *Legacy token*).
* **Branche de départ :** `pratique-9.1-depart`.
* Le libellé en gras au-dessus de chaque bloc indique le terminal : **AWS CloudShell** ou **Terminal `bootstrap`**. Les pages Prometheus et Grafana s'ouvrent dans votre navigateur.

</div>

---

## Contexte Métier

L'Atelier 07 a bloqué les failles et la dette **avant** la mise en production : Quality Gate SonarQube, scan Trivy, SBOM, image signée. Reste un angle mort : **une fois en production, personne ne voit ce qui se passe**. Samedi soir, pic de fréquentation des clubs : le classement a mis dix secondes à s'afficher, puis a renvoyé des erreurs. L'équipe l'a appris le lundi, par les messages des joueurs.

L'équipe décide de rendre l'API **observable** :

1. l'API **expose** ses métriques (requêtes, erreurs, latence, mémoire, et une métrique métier : le nombre de matchs enregistrés) ;
2. **Prometheus** les collecte toutes les 15 secondes ;
3. **Grafana** les affiche selon la méthode **RED** (*Rate*, *Errors*, *Duration*).

```text
API Padel365 (/actuator/prometheus)  <-- collecte toutes les 15 s --  Prometheus  -->  Grafana (tableau RED)
```

| Composant | Rôle | Équivalent côté logs (pile ELK) |
| :--- | :--- | :--- |
| **API Padel365** + Micrometer | **Mesure** et **expose** ses métriques sur `/actuator/prometheus` | L'application qui écrit ses logs |
| **Prometheus** | **Collecte** les métriques toutes les 15 s, les **stocke** | Logstash (collecte) + Elasticsearch (stockage) |
| **Grafana** | **Visualise** les métriques dans des tableaux de bord | Kibana |

**En résumé :** l'API **mesure**, Prometheus **collecte** et garde les mesures, Grafana les **affiche** : la même chaîne que la pile ELK, mais pour les chiffres au lieu des logs.

Les **logs** racontent chaque événement ; les **métriques** comptent et mesurent dans le temps (combien, à quel rythme, en combien de temps). Les deux se complètent : on repère un problème sur un graphique de métriques, on l'explique dans les logs.

<div class="admonition tip" markdown>
<p class="admonition-title"><strong>Mode d'emploi</strong></p>

* Les encadrés rouges **« À vous de répondre »** contiennent les questions : notez vos réponses, elles sont reprises en fin d'atelier.
* Les encadrés **« Indice »** sont repliés : ouvrez-les seulement si vous bloquez.
* **C'est vous qui écrivez.** Un tableau vous dit ce qu'il faut obtenir ; les encadrés **« Indice »** vous aident par paliers. Cherchez d'abord. Une commande déjà vue n'est plus donnée : retrouvez-la dans le cours ou avec `--help`.
* Remplacez partout `<prenom>` par votre prénom en minuscules, sans accent (exemple : `lea`) et `<identifiant>` par votre identifiant GitLab.
* Pour modifier un fichier sur `bootstrap` : `micro fichier`, puis `Ctrl+S` pour enregistrer et `Ctrl+Q` pour quitter (`Ctrl+C` / `Ctrl+V` pour copier-coller, la souris pour sélectionner). Dans CloudShell, collez avec `Ctrl+Maj+V`.

</div>

---

## Étape 0 : Préparer l'environnement

### 0.1 Installer la pile de supervision dans le cluster

La pile **kube-prometheus-stack** installe Prometheus, son opérateur et Grafana. Lancez-la tout de suite : ses pods démarrent pendant que vous construisez l'image (exercice 1).

**À faire :** ouvrez le terminal `bootstrap`.

**AWS CloudShell**

```bash
# Ouvre une session sur bootstrap (le prompt devient ubuntu@bootstrap)
ssh bootstrap
```

**À faire :** installez la pile de supervision dans le namespace `monitoring` ; la commande rend la main sans attendre que les pods démarrent.

**Terminal `bootstrap`**

```bash
# Déclare le dépôt Helm de la communauté Prometheus
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
# Télécharge la liste à jour des charts de ce dépôt
helm repo update
# Installe (ou met à jour) la pile Prometheus + Grafana, version figée, avec les réglages de l'atelier
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --version 94.4.0 --namespace monitoring --create-namespace \
  --set alertmanager.enabled=false \
  --set grafana.adminPassword=padel365 \
  --set grafana.sidecar.dashboards.provider.allowUiUpdates=true \
  --set grafana.service.type=NodePort --set grafana.service.nodePort=30300 \
  --set prometheus.service.type=NodePort --set prometheus.service.nodePort=30090 \
  --set prometheus.prometheusSpec.retention=1d
```

| Option | Rôle |
| :--- | :--- |
| `--version 94.4.0` | Version du chart figée : tout le monde installe la même chose |
| `alertmanager.enabled=false` | Pas d'envoi de notifications dans l'atelier : les alertes restent visibles dans Prometheus |
| `allowUiUpdates=true` | Les tableaux de bord importés depuis Kubernetes restent modifiables dans Grafana (exercice 3) |
| `grafana.service…`, `prometheus.service…` | Grafana sur le port `30300` et Prometheus sur le port `30090` de chaque nœud |
| `retention=1d` | Les métriques sont gardées un jour : économise le disque des nœuds |

**En résumé :** une version figée pour tous, un mot de passe pour Grafana, des tableaux modifiables, deux portes d'entrée (Grafana sur `30300`, Prometheus sur `30090`) et des mesures gardées un jour.

Le nom de la release, `kube-prometheus-stack`, compte : Prometheus ne collecte que les `ServiceMonitor` qui portent l'étiquette `release: kube-prometheus-stack`.

<details class="tip" markdown>
<summary><strong>Indice : <code>provided port is already allocated</code></strong></summary>

Un autre Service utilise déjà le port `30300` ou `30090` sur ce cluster. Retrouvez-le avec `kubectl get svc -A` (colonne `PORT(S)`), puis supprimez-le, ou relancez la commande avec un autre port (`30301`, `30091`) et utilisez ce port dans la suite.

</details>

### 0.2 Récupérer Padel365

**À faire :** clonez Padel365 depuis l'usine GitLab et placez-vous sur la branche de départ de l'atelier.

**Terminal `bootstrap`**

```bash
# Clone Padel365 (si Git répond « already exists », il est déjà cloné : passez à la ligne suivante)
git clone "$GITLAB_URL/padel365/padel365.git" ~/padel365
# Entre dans le dépôt
cd ~/padel365
# Récupère les branches à jour
git fetch origin
# Se place sur la branche de départ de l'atelier
git switch pratique-9.1-depart
```

Git ne demande plus rien si vous avez enregistré vos identifiants (Atelier 01, étape 1) ; sinon, saisissez votre identifiant GitLab, puis votre **jeton** comme mot de passe. Si `git switch` refuse de changer de branche à cause de fichiers modifiés, suivez « Repartez de zéro » ci-dessous.

<details class="warning" markdown>
<summary><strong>🔄 Repartez de zéro (atelier déjà commencé)</strong></summary>

**À faire :** supprimez le déploiement et le clone de la tentative précédente.

**Terminal `bootstrap`**

```bash
# Désinstalle Padel365 du namespace padel365-dev
helm uninstall padel365 -n padel365-dev
# Supprime la ConfigMap du tableau de bord (si elle existe)
kubectl -n monitoring delete configmap padel365-red
# Supprime le clone local du dépôt (sudo : l'analyse SonarQube de l'Atelier 07 y a laissé des fichiers appartenant à root)
sudo rm -rf ~/padel365
```

Puis reprenez l'étape 0.2. La pile de supervision peut rester installée : la commande de l'étape 0.1 est relançable.

</details>

---

## Exercice 1 : Exposer les métriques de l'application

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Spring Boot **mesure** déjà l'application (bibliothèque Micrometer) ; il manque seulement un **format d'exposition** que Prometheus sait lire.
* Une métrique **métier** (les matchs enregistrés) se déclare dans le code, comme une métrique technique.

</div>

### Étape 1 : Lire la configuration existante

Pas besoin d'être développeur : l'équipe a déjà préparé presque tout. Voici les **trois passages** à connaître, déjà extraits pour vous, puis expliqués. Si vous voulez les voir dans les vrais fichiers, les commandes sont en fin d'étape.

**1. La configuration de l'API** (`api/src/main/resources/application.yaml`, section `management`)

```yaml
management:
  endpoints:
    web:
      exposure:
        include: health,info,prometheus        # les pages de surveillance rendues visibles
  metrics:
    tags:
      application: ${spring.application.name} # une étiquette ajoutée à TOUTES les métriques : application=padel365-api
```

* L'**Actuator** est un module de Spring Boot qui ajoute à l'API des **pages de surveillance**, sous l'adresse `/actuator/…`. La ligne `include` choisit lesquelles sont visibles : `/actuator/health` (l'API va-t-elle bien ?), `/actuator/info` (des informations sur l'API), et `/actuator/prometheus` (**les métriques**, au format que Prometheus sait lire).
* La ligne `application:` colle une **étiquette** sur chaque métrique : `application="padel365-api"`. Plus tard, dans Prometheus et Grafana, elle permettra de ne garder que les métriques de Padel365, si plusieurs applications sont surveillées.

**2. Le compteur des matchs** (`api/src/main/java/fr/padel365/match/MatchService.java`, ligne 28)

```java
this.matchsEnregistres = Counter.builder("padel365.matchs.enregistres")
        .description("Nombre de matchs enregistrés depuis le démarrage")
        .register(registry);
```

* Ce sont des lignes de **code** écrites par l'équipe : elles créent un **compteur** nommé `padel365.matchs.enregistres`. À chaque match enregistré, l'API lui ajoute 1.
* C'est une **métrique métier** : elle ne mesure pas la machine (mémoire, processeur), mais l'**activité** de l'application, ce qui intéresse le service commercial.
* Dans Prometheus, son nom change un peu : les points deviennent des `_`, et un compteur reçoit le suffixe `_total`. Vous le chercherez donc sous le nom **`padel365_matchs_enregistres_total`**.

**3. La liste des bibliothèques** (`api/pom.xml`)

```xml
<!-- Observabilité : /actuator/health et /actuator/prometheus (pratique 9.1) -->
<dependency>
  <groupId>org.springframework.boot</groupId>
  <artifactId>spring-boot-starter-actuator</artifactId>
</dependency>
```

* L'Actuator est bien là : c'est lui qui **mesure** l'application. Mais il manque la bibliothèque qui **écrit** ces mesures au format de Prometheus : sans elle, la page `/actuator/prometheus` est annoncée dans la configuration, mais n'existe pas. Vous l'ajouterez à l'étape 2.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong> (les réponses sont dans les trois passages ci-dessus)</p>

1. Quelle page de surveillance donnera les métriques à Prometheus ?
2. Quelle étiquette est collée sur toutes les métriques ?
3. Sous quel nom chercherez-vous le compteur des matchs dans Prometheus ?
4. Ce compteur mesure-t-il la machine, ou l'activité de l'application ?
5. Que manque-t-il dans `pom.xml` pour que la page des métriques existe ?

</div>

<details class="tip" markdown>
<summary><strong>Pour voir ces passages dans les vrais fichiers</strong></summary>

**Terminal `bootstrap`**

```bash
# La configuration de l'API : cherchez la section management
cat api/src/main/resources/application.yaml
# La ligne qui crée le compteur des matchs
grep -n "Counter.builder" api/src/main/java/fr/padel365/match/MatchService.java
# La bibliothèque Actuator dans la liste des bibliothèques
grep -n "actuator" api/pom.xml
```

</details>

### Étape 2 : Ajouter le format Prometheus

`/actuator/prometheus` est déclaré, mais rien ne le produit : il manque la bibliothèque qui écrit les métriques au format texte de Prometheus.

`api/pom.xml` est la liste des bibliothèques de l'API : Maven les télécharge pendant la construction de l'image. Le bloc à ajouter est fourni par l'équipe de développement :

```xml
    <dependency>
      <groupId>io.micrometer</groupId>
      <artifactId>micrometer-registry-prometheus</artifactId>
    </dependency>
```

**À faire :** ouvrez `api/pom.xml`, collez ce bloc juste **avant** la ligne `</dependencies>` (vers la fin du fichier), enregistrez et quittez.

**Terminal `bootstrap`**

```bash
# Ouvre le pom.xml de l'API dans l'éditeur micro
micro api/pom.xml
# Vérifie l'ajout : affiche la ligne ajoutée et son numéro
grep -n "micrometer-registry-prometheus" api/pom.xml
```

<details class="tip" markdown>
<summary><strong>Indice : se déplacer dans micro</strong></summary>

`Ctrl+F` puis `</dependencies>` et `Entrée` place le curseur sur la ligne ; collez au-dessus avec `Ctrl+Maj+V`.

</details>

Pas de numéro de version : Spring Boot fixe celle qui lui correspond.

### Étape 3 : Construire et publier l'image

**À faire :** construisez l'image de l'API avec la nouvelle dépendance et publiez-la dans le registre de l'usine, sous votre tag personnel.

**Terminal `bootstrap`**

```bash
# Mémorise le nom de l'image dans le registre de l'usine
export IMAGE=$REGISTRE/padel365/padel365/api
# Mémorise votre tag personnel
export TAG=metriques-<prenom>
# S'authentifie auprès du registre (le mot de passe est votre jeton GitLab)
docker login $REGISTRE -u <identifiant>
# Construit l'image à partir du Dockerfile multi-stage du dossier api
docker build -t $IMAGE:$TAG api
# Publie l'image dans le registre
docker push $IMAGE:$TAG
```

`docker login` ne demande rien si vous vous êtes déjà connecté au registre (identifiants enregistrés dans `~/.docker/config.json`) ; sinon, il demande votre identifiant GitLab, puis votre jeton comme mot de passe. La construction (Dockerfile multi-stage de l'Atelier 02) prend trois à quatre minutes : Maven télécharge les dépendances et compile.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Et le pipeline ?</strong></p>

En temps normal, c'est le pipeline Jenkins de l'Atelier 04 qui construit et publie l'image après une Merge Request. Ici, vous la construisez à la main, avec un tag personnel, pour rester indépendant des autres stagiaires.

</div>

<details class="tip" markdown>
<summary><strong>Indice : <code>docker login</code> ou <code>docker push</code> échoue</strong></summary>

* `unauthorized` ou `denied` : le jeton n'a pas la portée `write_registry`, ou l'identifiant est faux.
* `permission denied … docker.sock` : relancez `ssh bootstrap` (votre compte vient d'être ajouté au groupe `docker`), ou préfixez les commandes `docker` par `sudo`.

</details>

---

## Exercice 2 : Configurer la collecte Prometheus

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Avec l'opérateur Prometheus, on ne modifie pas la configuration de Prometheus : on **déclare** dans Kubernetes ce qu'il faut collecter, avec un `ServiceMonitor`.

</div>

### Étape 1 : Déployer l'API

Le cluster doit pouvoir télécharger votre image dans le registre de l'usine, qui demande une authentification. Le secret ci-dessous est attaché au compte de service `default` du namespace : tous les pods du namespace l'utilisent.

**À faire :** autorisez le namespace `padel365-dev` à télécharger votre image, puis déployez Padel365 avec votre image, jusqu'à obtenir un déploiement prêt.

**Terminal `bootstrap`**

```bash
# Crée le namespace padel365-dev (s'il existe déjà : AlreadyExists, continuez)
kubectl create namespace padel365-dev
# Range votre jeton GitLab dans la variable JETON : collez-le, puis Entrée (rien ne s'affiche, c'est voulu)
read -s JETON
# Crée le secret d'accès au registre de l'usine (s'il existe déjà : AlreadyExists, continuez)
kubectl -n padel365-dev create secret docker-registry registre-usine \
  --docker-server=$REGISTRE --docker-username=<identifiant> --docker-password="$JETON"
# Attache ce secret au compte de service default : tous les pods du namespace l'utilisent
kubectl -n padel365-dev patch serviceaccount default -p '{"imagePullSecrets":[{"name":"registre-usine"}]}'
# Déploie Padel365 avec votre image ; le frontend est publié sur le port 30365 des nœuds
helm upgrade --install padel365 charts/padel365 -n padel365-dev \
  --set db.password=formation \
  --set api.image.repo=$IMAGE --set api.image.tag=$TAG \
  --set web.image.repo=$REGISTRE/padel365/padel365/web   --set web.service.type=NodePort --set web.service.nodePort=30365
# Attend que le pod de l'API soit prêt (5 minutes au plus)
kubectl -n padel365-dev rollout status deploy/padel365-api --timeout=300s
# Attend que le pod du frontend soit prêt
kubectl -n padel365-dev rollout status deploy/padel365-web --timeout=300s
```

| Option | Rôle |
| :--- | :--- |
| `api.image.repo`, `api.image.tag` | Votre image, publiée à l'exercice 1 |
| `web.image.repo` | L'image du frontend publiée dans le registre de l'usine (tag `1.4.0` du chart) |
| `web.service…` | Le frontend, joignable sur le port `30365` de chaque nœud, relaie `/api` vers l'API : c'est par lui que passeront vos requêtes |

**En résumé :** on déploie Padel365 avec **votre** image d'API, l'image du site fournie par l'usine, et un site joignable sur le port `30365`.

Résultat attendu : `deployment "padel365-api" successfully rolled out`, puis la même ligne pour `padel365-web`.

<details class="tip" markdown>
<summary><strong>Indice : le pod reste en <code>ImagePullBackOff</code></strong></summary>

`kubectl -n padel365-dev describe pod -l app=padel365-api` affiche la raison en bas, dans `Events` :

* `unauthorized` : le secret `registre-usine` est faux (identifiant ou jeton) ; supprimez-le (`kubectl -n padel365-dev delete secret registre-usine`), recréez-le avec la commande ci-dessus, puis `kubectl -n padel365-dev delete pod -l app=padel365-api`.
* `provided port is already allocated` : un autre Service utilise le port `30365` (Atelier 03 ou 06 encore déployé) ; supprimez-le, puis relancez `helm upgrade`.
* `not found` : l'image ou le tag n'existe pas ; vérifiez `echo $IMAGE:$TAG` (variables perdues si vous avez rouvert le terminal) et le `docker push` de l'exercice 1.

</details>

### Étape 2 : Relever les deux adresses du nœud `k8s-control`

Dans la suite, vous allez joindre le cluster de **deux endroits différents**, avec **deux adresses différentes** du **même nœud**, `k8s-control` :

| Depuis… | Adresse à utiliser | Pourquoi |
| :--- | :--- | :--- |
| le **terminal `bootstrap`** (commandes `curl`, `k6`) | l'adresse **interne** de `k8s-control`, rangée dans `NOEUD` | `bootstrap` est dans le même réseau AWS que le cluster : il passe par l'intérieur |
| votre **navigateur** (pages Prometheus et Grafana) | l'adresse **publique** de `k8s-control` | votre poste est sur Internet, hors d'AWS : il doit passer par l'adresse publique |

**En résumé :** le terminal utilise l'adresse **interne** (`$NOEUD`), le navigateur l'adresse **publique** : c'est le même nœud, `k8s-control`.

Le **port** dit ensuite **quel service** vous joignez sur ce nœud : `30365` le site Padel365, `30090` Prometheus, `30300` Grafana.

**À faire :** relevez l'adresse **interne** de `k8s-control`, et rangez-la dans `NOEUD`.

**Terminal `bootstrap`**

```bash
# Affiche les nœuds avec leur adresse interne : lisez la colonne INTERNAL-IP de la ligne k8s-control
kubectl get nodes -o wide
```

**Terminal `bootstrap`**

```bash
# Range l'adresse interne de k8s-control dans NOEUD : remplacez 10.0.1.23 par la valeur lue
NOEUD=10.0.1.23
```

La variable `NOEUD` disparaît si vous fermez le terminal : notez l'adresse.

**À faire :** relevez l'adresse **publique** de `k8s-control`, pour votre navigateur. Dans la console AWS : **EC2** → **Instances**, ligne **`k8s-control`**, colonne **Adresse IPv4 publique** (comme dans l'annexe « Ouvrir une application du cluster dans votre navigateur » de l'Atelier 00). Notez-la : dans la suite, elle est écrite `<IP publique de k8s-control>`.

### Étape 3 : Écrire le ServiceMonitor

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Service et ServiceMonitor : qui pointe vers qui ?</strong></p>

Ce sont deux objets différents, qui se suivent comme une chaîne :

```text
ServiceMonitor  --(étiquette app: padel365-api)-->  Service padel365-api  --(étiquette app: padel365-api)-->  pods de l'API
 « Prometheus,                                       « l'adresse stable                                     « l'API, qui affiche
   lis ce Service,                                     devant les pods ;                                      ses métriques sur
   port http, page                                     son port s'appelle http »                              /actuator/prometheus »
   /actuator/prometheus »
```

* Le **Service** existe déjà : le chart Helm l'a créé à l'étape 1. C'est l'**adresse stable** de l'API dans le cluster : les pods vont et viennent, le Service reste. Il retrouve les pods par leur étiquette `app: padel365-api`, et il donne un **nom** à son port : `http`.
* Le **ServiceMonitor**, c'est vous qui l'écrivez. Il ne contient aucune adresse : il dit seulement à Prometheus **quel Service lire** (celui qui porte l'étiquette `app: padel365-api`), **sur quel port** (celui qui s'appelle `http`), **quelle page** (`/actuator/prometheus`) et **à quel rythme**.
* Prometheus suit la chaîne : ServiceMonitor → Service → pods, puis il lit **chaque pod** de l'API. Avec 2 répliques, vous verriez 2 cibles.

D'où les deux informations à aller chercher dans le Service avant d'écrire le ServiceMonitor : son **étiquette** et le **nom de son port**. Voici le Service, tel que le chart le crée :

```yaml
apiVersion: v1
kind: Service
metadata:
  name: padel365-api
  labels:
    app: padel365-api           # <- le ServiceMonitor le choisit par cette étiquette
spec:
  selector: { app: padel365-api }   # le Service, lui, choisit les pods par la même étiquette
  ports:
    - { name: http, port: 80, targetPort: http }   # <- le ServiceMonitor désigne ce port par son NOM : http
```

</div>

**À faire :** écrivez `~/servicemonitor.yaml`, appliquez-le dans `padel365-dev`, puis vérifiez qu'il existe. Bloqué après les indices ? La solution commentée est en annexe, en fin d'atelier.

| Champ | Ce qu'il faut obtenir |
| :--- | :--- |
| Type | `ServiceMonitor`, API `monitoring.coreos.com/v1` |
| Nom | `padel365-api` |
| Étiquette | `release: kube-prometheus-stack` |
| Service visé | celui qui porte l'étiquette de l'API |
| Lecture | port nommé du Service, chemin des métriques, toutes les 15 s |

<details class="tip" markdown>
<summary><strong>Indice : l'étiquette et le port du Service</strong></summary>

`kubectl -n padel365-dev get svc padel365-api -o yaml` : regardez `labels` et `ports[].name`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : les champs</strong></summary>

`kubectl explain servicemonitor.spec` : `selector.matchLabels`, puis `endpoints` (une liste) avec `port`, `path`, `interval`.

</details>

<details class="tip" markdown>
<summary><strong>Indice : le squelette</strong></summary>

```yaml
apiVersion: ???
kind: ???
metadata:
  name: ???
  labels:
    ???: ???
spec:
  selector:
    matchLabels:
      ???: ???
  endpoints:
    - port: ???
      path: ???
      interval: ???
```

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Que se passerait-il sans l'étiquette `release` ? Verriez-vous une erreur ?
2. Pourquoi déclarer la collecte à côté de l'application, plutôt que dans la configuration de Prometheus ?

</div>

<details class="tip" markdown>
<summary><strong>Indice : la preuve, dans la configuration de Prometheus</strong></summary>

Prometheus lui-même est décrit par un objet Kubernetes, créé à l'étape 0.1. Demandez-lui quels `ServiceMonitor` il accepte de lire :

**Terminal `bootstrap`**

```bash
# Affiche la règle de choix des ServiceMonitor de Prometheus
kubectl -n monitoring get prometheus kube-prometheus-stack-prometheus -o jsonpath='{.spec.serviceMonitorSelector}'
```

Résultat attendu :

```text
{"matchLabels":{"release":"kube-prometheus-stack"}}
```

Autrement dit : « je ne lis que les `ServiceMonitor` qui portent l'étiquette `release: kube-prometheus-stack` ». Un `ServiceMonitor` sans cette étiquette est créé sans aucune erreur, mais Prometheus ne le regarde jamais.

</details>

### Étape 4 : Vérifier dans Prometheus que l'API est bien lue

**Ce qu'on vérifie.** Votre `ServiceMonitor` demande à Prometheus de venir lire l'API toutes les 15 secondes. Prometheus a une page qui liste **tout ce qu'il lit**, ses **cibles** (*targets*), avec leur état : `UP` (il arrive à lire) ou `DOWN` (il n'y arrive pas). Si l'API y apparaît en `UP`, la collecte fonctionne.

**À faire :** dans votre **navigateur**, ouvrez la page des cibles de Prometheus, avec l'adresse **publique** de `k8s-control` relevée à l'étape 2 et le port de Prometheus, `30090` :

```text
http://<IP publique de k8s-control>:30090/targets
```

Par exemple : `http://54.123.45.67:30090/targets`.

**À faire :** la page **Target health** liste beaucoup de cibles (Kubernetes, les nœuds, Prometheus lui-même…). Tapez `padel365` dans la zone de filtre en haut de la page : il ne reste que la vôtre.

Lisez la ligne obtenue :

| Ce que vous voyez | Ce que cela veut dire |
| :--- | :--- |
| `serviceMonitor/padel365-dev/padel365-api/0` | la cible créée par **votre** `ServiceMonitor` : namespace `padel365-dev`, nom `padel365-api` |
| `1 / 1 up` | 1 cible sur 1 est lisible : votre unique pod d'API |
| `UP` (en vert) | Prometheus lit bien `/actuator/prometheus` |
| `Last scrape` | il y a combien de secondes a eu lieu la dernière lecture (moins de 15 s) |

**En résumé :** une ligne `serviceMonitor/padel365-dev/padel365-api` en `UP`, `1 / 1` : Prometheus lit bien les métriques de votre API.

La cible apparaît dans la minute qui suit la création du `ServiceMonitor` : si elle n'est pas là, attendez un peu et rechargez la page.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Page Target health de Prometheus filtrée sur padel365 : la cible serviceMonitor/padel365-dev/padel365-api/0 est UP, 1 / 1 up](img/atelier08-prometheus-cible-up.png)

</details>

<details class="tip" markdown>
<summary><strong>Indice : la page ne s'ouvre pas, ou la cible n'apparaît pas</strong></summary>

* La page ne s'ouvre pas : le réseau de votre entreprise bloque peut-être les ports `30000-32767`. Suivez le secours par le port 80 de l'Atelier 00 (annexe « Ouvrir une application du cluster dans votre navigateur », encadré « Secours ») avec la fin de commande `-n monitoring svc/kube-prometheus-stack-prometheus 80:9090`.
* Pas de cible `padel365` : vérifiez que le `ServiceMonitor` existe (`kubectl -n padel365-dev get servicemonitor`) et que les pods de la pile sont prêts (`kubectl -n monitoring get pods`).
* Cible `DOWN` avec une erreur `404` : l'image ne contient pas la dépendance de l'exercice 1 ; vérifiez `api/pom.xml`, reconstruisez et republiez l'image avec un nouveau tag.

</details>

### Étape 5 : Générer du trafic et lire une métrique

**Le scénario.** On rejoue un **samedi soir** chez Padel365 : beaucoup de joueurs ouvrent l'application pour consulter le classement, et quelques-uns enregistrent le match qu'ils viennent de jouer. Pendant ce temps, Prometheus observe. À la fin, vous vérifiez qu'il a bien **compté** les matchs enregistrés.

Pourquoi ? Une API que personne n'utilise n'a rien à mesurer : ses compteurs restent à zéro et les graphiques vides. Il faut donc d'abord lui donner de l'activité.

| Rôle dans le scénario | Qui le joue | Ce qu'il fait | Où |
| :--- | :--- | :--- | :--- |
| la **foule** du samedi soir | **k6** | 20 joueurs simulés **consultent** le classement, les matchs, les joueurs ; ils ne créent rien | 2ᵉ terminal |
| les joueurs qui **enregistrent** leur match | **vous** | 3 matchs enregistrés, à la main | 1er terminal |
| l'**observateur** | **Prometheus** | relève les compteurs de l'API toutes les 15 secondes | il tourne seul dans le cluster |
| le **contrôle** | **vous** | lisez le compteur des matchs dans Prometheus | navigateur |

**En résumé :** k6 joue la foule, vous enregistrez les matchs, Prometheus compte, et vous vérifiez le compte.

Le déroulé, dans le temps :

```text
minute 0      lancez k6 (2e terminal)          ->  la foule arrive : 20 joueurs qui consultent
minute 1 à 2  enregistrez 3 matchs (1er terminal) ->  le compteur des matchs passe de 0 à 3
minute 2 à 3  ouvrez Prometheus (navigateur)   ->  vous lisez : padel365_matchs_enregistres_total = 3
minute 4:30   k6 s'arrête et affiche son résumé ->  la foule repart
```

Le trafic de k6 servira surtout à l'**exercice 3** : c'est lui qui dessinera les courbes du tableau de bord (requêtes par seconde, temps de réponse).

#### 5.1 Lancer la charge k6, dans un deuxième terminal

**La charge k6, c'est quoi ?** **k6** est un outil qui **simule des utilisateurs** : il envoie des requêtes à l'API, comme le feraient de vrais joueurs depuis leur téléphone. Le scénario `charge/samedi-soir.js` imite un samedi soir : il monte à **20 utilisateurs** en une minute, les garde 3 minutes, puis redescend. Chacun consulte en boucle le classement, les matchs et les joueurs : **il ne fait que lire**, il n'enregistre aucun match.

Pendant ces 4 min 30, k6 **occupe son terminal**. D'où un **deuxième** terminal : ouvrez un nouvel onglet CloudShell, puis `ssh bootstrap`.

**Terminal `bootstrap`** (deuxième terminal)

```bash
# Se place dans le dépôt
cd ~/padel365
# Nouveau terminal = variables perdues : redonnez l'adresse INTERNE de k8s-control (la même qu'à l'étape 2)
NOEUD=10.0.1.23
# Lance la charge sur le site Padel365 (port 30365 de k8s-control) ; laissez-la tourner
k6 run --quiet -e BASE_URL=http://$NOEUD:30365 charge/samedi-soir.js
```

Rien ne s'affiche pendant la charge (`--quiet`) : c'est normal. À la fin, k6 affiche un résumé ; la ligne `checks` doit indiquer `100.00%`.

#### 5.2 Enregistrer trois matchs, dans le premier terminal

Pendant que k6 tourne, revenez dans le **premier** terminal. Le compteur que vous allez observer, `padel365_matchs_enregistres_total`, compte les **matchs enregistrés** : il faut donc en enregistrer.

**À faire :** lancez cette commande **trois fois** : trois matchs.

**Terminal `bootstrap`** (premier terminal)

```bash
# Enregistre un match (commande fournie prête) : la réponse commence par son numéro, "id"
curl -X POST $NOEUD:30365/api/matchs -H 'Content-Type: application/json' -d '{"joueLe":"2026-12-01","lieu":"Atelier 08","joueurA1":1,"joueurA2":2,"joueurB1":3,"joueurB2":4,"score":"6-4 6-3"}'
```

| Morceau | Ce qu'il veut dire |
| :--- | :--- |
| `curl -X POST` | envoyer des données à l'API (`POST` = créer quelque chose), au lieu de seulement lire |
| `$NOEUD:30365/api/matchs` | l'adresse interne de `k8s-control`, port du site, page des matchs |
| `-H 'Content-Type: application/json'` | prévient l'API que les données sont au format JSON |
| `-d '{…}'` | le match lui-même : date, lieu, les quatre joueurs, le score |

**En résumé :** cette commande enregistre un match dans l'API, comme le ferait l'application d'un joueur.

Résultat attendu : trois réponses qui commencent par `{"id":`, avec un numéro différent à chaque fois.

#### 5.3 Lire le compteur dans Prometheus, dans le navigateur

**À faire :** dans votre **navigateur**, ouvrez la page des requêtes de Prometheus, avec l'adresse **publique** de `k8s-control` :

```text
http://<IP publique de k8s-control>:30090/query
```

Dans la grande zone de saisie, tapez le nom du compteur, puis cliquez sur **Execute** :

```text
padel365_matchs_enregistres_total
```

Résultat attendu : sous l'onglet **Table**, une ligne, avec la valeur **3** à droite : vos trois matchs (k6 n'en enregistre aucun). La ligne porte aussi des étiquettes, dont `application="padel365-api"` et `namespace="padel365-dev"` : ce sont celles vues à l'exercice 1. Prometheus a relevé cette valeur tout seul, toutes les 15 secondes, grâce à votre `ServiceMonitor`. L'onglet **Graph** montre la même valeur dans le temps : un escalier qui monte à chaque match.

Une valeur plus petite que 3 ? Attendez 15 secondes (la prochaine relève), puis cliquez de nouveau sur **Execute**.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Cette métrique est un **compteur** (suffixe `_total`). Que se passe-t-il pour sa valeur à chaque nouveau match ? Peut-elle baisser ?
2. Qui a créé cette métrique : Spring Boot, ou l'équipe Padel365 dans son code ?

</div>

---

## Exercice 3 : Construire le tableau de bord Grafana

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un tableau de bord est un **fichier JSON** : l'équipe le versionne dans Git (`monitoring/`) et l'importe, comme du code.
* Un panneau, c'est une **requête** sur les métriques, plus une **visualisation** (courbe, chiffre…).
* **RED** = **R**ate (combien de requêtes), **E**rrors (combien échouent), **D**uration (en combien de temps) : les trois chiffres qui disent si un service va bien.

</div>

### Étape 1 : Importer le tableau de bord RED (débit, erreurs, durée)

<div class="admonition info" markdown>
<p class="admonition-title"><strong>RED : trois questions pour savoir si un service va bien</strong></p>

**RED** est une méthode simple : pour juger la santé d'un service vu par ses utilisateurs, on regarde **trois** chiffres, et seulement trois. Chaque lettre est l'initiale d'un mot anglais :

| Lettre | Mot | La question | Dans Padel365 | Le panneau |
| :--- | :--- | :--- | :--- | :--- |
| **R** | *Rate* (débit) | Combien de **requêtes** l'API reçoit-elle par seconde ? | le samedi soir, le débit monte | « Rate : requêtes par seconde » |
| **E** | *Errors* (erreurs) | Quelle **part** de ces requêtes échoue ? | une erreur = un joueur qui voit une page d'erreur | « Errors : taux de réponses 5xx » |
| **D** | *Duration* (durée) | En combien de **temps** l'API répond-elle ? | au-delà de quelques secondes, le joueur abandonne | « Duration : latence p95 » |

**En résumé :** **R** = combien de requêtes, **E** = combien échouent, **D** = en combien de temps.

* **5xx** : les codes de réponse qui veulent dire « l'API a eu un problème » (500, 503…).
* **p95** : le temps dans lequel répondent **95 %** des requêtes. On ne prend pas la moyenne : elle cache les quelques joueurs qui attendent très longtemps.

Si les trois vont bien, les utilisateurs sont contents. Si l'un se dégrade, on sait **où** chercher : trop de monde (R), des pannes (E), ou de la lenteur (D). Le tableau contient aussi trois autres panneaux : les **matchs enregistrés** (la métrique métier de l'exercice 1), la **mémoire** et le **processeur** de l'API.

</div>

Le tableau de bord de l'équipe est dans `monitoring/grafana-padel365-red.json`.

Grafana surveille les ConfigMaps du namespace `monitoring` : celles qui portent l'étiquette `grafana_dashboard=1` sont chargées comme tableaux de bord.

**À faire :** placez le fichier JSON dans une ConfigMap, puis étiquetez-la pour que Grafana la charge.

**Terminal `bootstrap`**

```bash
# Crée une ConfigMap qui contient le fichier du tableau de bord
kubectl -n monitoring create configmap padel365-red --from-file=monitoring/grafana-padel365-red.json
# Ajoute l'étiquette que Grafana surveille
kubectl -n monitoring label configmap padel365-red grafana_dashboard=1
```

Résultat attendu : `configmap/padel365-red created`, puis `configmap/padel365-red labeled`. Grafana charge le tableau en moins d'une minute.

Ouvrez `http://<IP publique de k8s-control>:30300/d/padel365-red` dans votre navigateur, connectez-vous (`admin` / `padel365`), puis choisissez `padel365-dev` dans la liste **Namespace** en haut du tableau.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quels panneaux correspondent au **R**, au **E** et au **D** de la méthode RED ?
2. Le panneau « Matchs enregistrés » affiche-t-il les trois matchs de l'exercice 2 ? Combien la charge `k6` en a-t-elle ajouté ?

</div>

### Étape 2 : Ajouter votre propre panneau

Le service commercial veut suivre l'activité : le nombre de matchs enregistrés sur les 5 dernières minutes.

1. Sur le tableau **Padel365 · RED**, cliquez sur **Edit** (en haut à droite). Dans la barre d'icônes à droite du tableau, cliquez sur le **+** bleu (*Add new element*) : le volet **Add** s'ouvre. Cliquez sur la vignette sous **Panel** (« Drag or click to add a panel ») : un panneau vide apparaît en bas du tableau.

    ![Tableau Padel365 · RED en mode édition : le + bleu de la barre de droite ouvre le volet Add et sa vignette Panel](img/atelier08-grafana-volet-add.png)

2. Dans le volet de droite, cliquez sur **Edit visualization**.
3. Dans l'éditeur de requête (en bas), passez de **Builder** à **Code**, puis copiez cette requête dans la zone de saisie :

    ```text
    sum(increase(padel365_matchs_enregistres_total{namespace="$namespace"}[5m]))
    ```

    Elle se lit **de l'intérieur vers l'extérieur** :

    | Morceau | Ce qu'il veut dire |
    | :--- | :--- |
    | `padel365_matchs_enregistres_total` | le compteur des matchs, vu à l'exercice 1 : il ne fait que monter depuis le démarrage de l'API |
    | `{namespace="$namespace"}` | ne garder que le namespace choisi en haut du tableau (`$namespace` : la liste **Namespace**, réglée sur `padel365-dev`) |
    | `[5m]` | regarder les **5 dernières minutes** |
    | `increase(…)` | de combien le compteur a **augmenté** pendant ces 5 minutes : le nombre de matchs enregistrés récemment, et non le total depuis le démarrage |
    | `sum(…)` | **additionner** : si l'API tourne en plusieurs exemplaires (pods), on obtient un seul total |

    **En résumé :** « combien de matchs ont été enregistrés ces 5 dernières minutes, dans mon namespace ». Juste après vos 3 matchs, la courbe monte à environ 3, puis redescend à 0 cinq minutes plus tard.

4. Cliquez sur **Run queries** : la courbe s'affiche, et le volet de droite propose des **Suggestions** de visualisation (elles apparaissent après quelques secondes).

    ![Éditeur de panneau de Grafana : requête en mode Code, courbe affichée après Run queries, suggestions Time series à droite](img/atelier08-grafana-editeur-panneau.png)

5. Cliquez sur la première suggestion **Time series** : le volet de droite affiche alors **Panel options**. Dans le champ **Title**, saisissez `Matchs enregistrés (5 min) - <prenom>`.

    ![Volet Panel options : le champ Title contient le titre du panneau](img/atelier08-grafana-titre-panneau.png)

6. Enregistrez le tableau, en quatre clics :

    a. Cliquez sur **Save**, en haut à droite.

    ![Grafana, éditeur de panneau : le bouton Save de la barre du haut, encadré en rouge](img/atelier08-grafana-enregistrer-1-save.png)

    b. Le volet **Save dashboard** s'ouvre à droite. Le champ **Message** est facultatif (une note sur votre modification). Cliquez sur **Save**, en bas du volet.

    ![Volet Save dashboard : le champ Message facultatif et le bouton Save, encadré en rouge](img/atelier08-grafana-enregistrer-2-volet.png)

    c. Le tableau est enregistré, mais vous êtes encore dans l'éditeur du panneau. Cliquez sur **Back**, en haut à droite, pour revenir au tableau.

    ![Grafana, éditeur de panneau : le bouton Back, en haut à droite, encadré en rouge](img/atelier08-grafana-enregistrer-3-back.png)

    d. Le tableau est encore en mode édition. Cliquez sur **Exit edit**, en haut à droite, pour revenir à l'affichage normal.

    ![Grafana, tableau en mode édition : le bouton Exit edit, en haut à droite, encadré en rouge](img/atelier08-grafana-enregistrer-4-exit.png)

    **En résumé :** **Save**, **Save**, **Back**, **Exit edit**. Sans le deuxième **Save**, rien n'est enregistré ; sans **Exit edit**, vous restez en mode édition.

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

![Votre panneau Matchs enregistrés (5 min) - <prenom> en bas du tableau Padel365 · RED](img/atelier08-grafana-panneau-ajoute.png)

</details>

<details class="tip" markdown>
<summary><strong>Il vous reste du temps ? Ajoutez un deuxième panneau</strong></summary>

L'API expose bien d'autres mesures que les matchs. En voici deux, prêtes à l'emploi. Refaites les points 1 à 6 ci-dessus, avec l'une de ces requêtes et le titre proposé.

**Panneau « Connexions à la base - `<prenom>` »**

```text
sum(hikaricp_connections_active{namespace="$namespace"})
```

**Panneau « Fils d'exécution de l'API - `<prenom>` »**

```text
sum(jvm_threads_live_threads{namespace="$namespace"})
```

| Métrique | Ce qu'elle mesure | Ce qu'on y lit |
| :--- | :--- | :--- |
| `hikaricp_connections_active` | le nombre de **connexions à la base de données** en cours d'utilisation par l'API (HikariCP est la réserve de connexions de Spring Boot) | elle monte quand beaucoup de joueurs consultent en même temps : relancez la charge k6 pour la voir bouger |
| `jvm_threads_live_threads` | le nombre de **fils d'exécution** (*threads*) vivants dans l'API : chacun traite une tâche, par exemple une requête | il augmente un peu sous charge, puis se stabilise |
| `{namespace="$namespace"}` et `sum(…)` | comme pour le panneau des matchs : le namespace choisi en haut du tableau, et un total pour tous les pods | |

**En résumé :** ce sont des métriques **techniques**, fournies par Spring Boot sans rien écrire, à côté de la métrique **métier** des matchs ; elles montrent comment l'API tient la charge.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Quelle différence entre `increase(…[5m])` et la valeur brute du compteur ?
2. Le tableau modifié n'existe que dans Grafana. Que faudrait-il faire pour que l'équipe le retrouve après une réinstallation ?

</div>

### Étape 3 : Libérer le cluster

**À faire :** si la charge tourne encore dans le deuxième terminal, arrêtez-la (`Ctrl+C`). Puis, dans le premier, supprimez Padel365 et le tableau de bord du cluster.

**Terminal `bootstrap`**

```bash
# Supprime la ConfigMap du tableau de bord
kubectl -n monitoring delete configmap padel365-red
# Désinstalle Padel365
helm uninstall padel365 -n padel365-dev
# Supprime le namespace et tout ce qu'il contient
kubectl delete namespace padel365-dev
```

Gardez la pile de supervision si le formateur la réutilise en démonstration ; sinon, supprimez-la avec `helm uninstall kube-prometheus-stack -n monitoring`.

---

## À retenir

* L'application **expose** ses métriques (Micrometer, `/actuator/prometheus`), y compris des métriques **métier** déclarées dans le code ; Prometheus vient les **chercher** à intervalle régulier.
* Avec l'opérateur Prometheus, la collecte se **déclare** dans Kubernetes (`ServiceMonitor`), à côté de l'application.
* Un compteur ne fait que monter ; PromQL en tire des indicateurs, comme sa progression sur 5 minutes (`increase`).
* La méthode **RED** (*Rate*, *Errors*, *Duration*) suffit à juger la santé d'un service ; le tableau de bord est un fichier JSON versionné, importé comme du code.

L'usine logicielle est complète : le code est relu, construit, testé, sécurisé, déployé en GitOps, et désormais **observé**. Le chapitre 10 ouvre la suite : l'**AIOps**, qui exploite ces métriques pour détecter les anomalies et en trouver la cause, et les perspectives du DevOps (assistants de code IA, plateformes internes de développement).

---

## Critères de Validation (Checklist)

- [ ] Prometheus affiche la métrique `padel365_matchs_enregistres_total`.
- [ ] Dans `http://<IP publique de k8s-control>:30090/targets`, le groupe `padel365-dev/padel365-api` affiche `1 / 1 up`.
- [ ] La requête `padel365_matchs_enregistres_total` renvoie une valeur d'au moins 3.
- [ ] Le tableau **Padel365 · RED** affiche des courbes pour le namespace `padel365-dev`.
- [ ] Votre panneau `Matchs enregistrés (5 min) - <prenom>` est enregistré dans le tableau.

---

## Annexe : le fichier `servicemonitor.yaml`

À utiliser seulement si vous restez bloqué à l'exercice 2, étape 3, ou pour vérifier le vôtre. Il est identique pour tous les stagiaires : rien à remplacer.

```yaml
apiVersion: monitoring.coreos.com/v1   # l'API de l'opérateur Prometheus
kind: ServiceMonitor                   # « Prometheus, viens lire ce Service »
metadata:
  name: padel365-api
  labels:
    release: kube-prometheus-stack     # sans cette étiquette, Prometheus l'ignore
spec:
  selector:
    matchLabels:
      app: padel365-api                # le Service à lire : celui qui porte app=padel365-api
  endpoints:
    - port: http                       # le NOM du port du Service, pas son numéro
      path: /actuator/prometheus       # la page des métriques de l'API
      interval: 15s                    # lire toutes les 15 secondes
```

| Ligne | Ce qu'elle veut dire |
| :--- | :--- |
| `kind: ServiceMonitor` | un objet ajouté à Kubernetes par l'opérateur Prometheus (comme `Application` pour Argo CD) : il décrit **quoi collecter** |
| `release: kube-prometheus-stack` | Prometheus ne lit que les `ServiceMonitor` qui portent l'étiquette de **sa** release, celle de l'étape 0.1. Preuve : `kubectl -n monitoring get prometheus kube-prometheus-stack-prometheus -o jsonpath='{.spec.serviceMonitorSelector}'` affiche `{"matchLabels":{"release":"kube-prometheus-stack"}}` |
| `selector.matchLabels` | désigne le Service de l'API par son étiquette `app: padel365-api` |
| `port: http` | le **nom** du port dans le Service (`kubectl -n padel365-dev get svc padel365-api -o yaml`, rubrique `ports`) |
| `path` et `interval` | quelle page lire, et à quel rythme |

**En résumé :** le `ServiceMonitor` dit à Prometheus **quel Service** lire, sur **quel port**, **quelle page** et **à quel rythme** ; sans l'étiquette `release`, il est ignoré.

**Terminal `bootstrap`**

```bash
# Crée l'objet dans le namespace de l'application
kubectl apply -n padel365-dev -f ~/servicemonitor.yaml
# Vérifie qu'il existe
kubectl -n padel365-dev get servicemonitor
```

