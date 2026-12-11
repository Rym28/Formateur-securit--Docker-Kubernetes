# Corrigé, atelier 05 (fil rouge M2) : Registre privé, analyse d'images et politique d'analyse

> **Confidentiel formateur.** Durée : 90 min. Module 2, objectifs 2 et 3. Ne pas diffuser avant la fin de l'atelier.

## Timing et animation

| Séquence | Durée | À surveiller |
| :--- | :---: | :--- |
| Étape 0 | 5 min | `cat ~/atelier05/pull.log` si les images tardent |
| Exercice 1 | 25 min | premier build Maven : 3 à 5 min. Faire lancer un build dès que le squelette est rempli, même imparfait : il remplit le cache |
| Exercice 2 | 30 min | `registries.yaml` et redémarrage de k3s |
| Exercice 3 | 15 min | éviter la course au code retour 0 |
| Exercice 4 | 15 min | priorité aux sections 3 à 6, finir le reste à l'atelier 14 |

En retard ? Faire l'étape 1 de l'exercice 2 en démonstration et donner `registries.yaml`.

## Exercice 1 : Dockerfile de référence

```dockerfile
# syntax=docker/dockerfile:1
# --- Étape 1 : construction ---
FROM maven:3.9.11-eclipse-temurin-21 AS build
WORKDIR /workspace
COPY pom.xml .
RUN --mount=type=cache,target=/root/.m2 mvn -B -ntp dependency:go-offline
COPY src src
RUN --mount=type=cache,target=/root/.m2 mvn -B -ntp -DskipTests package

# --- Étape 2 : exécution ---
# Remplacer <empreinte> par la valeur relevée avec docker inspect le jour de la formation
FROM eclipse-temurin:21-jre-alpine@sha256:<empreinte>
RUN apk upgrade --no-cache \
 && addgroup -S -g 10001 campus && adduser -S -D -H -u 10001 -G campus campus
WORKDIR /app
COPY --from=build /workspace/target/campus-backend-0.0.1-SNAPSHOT.jar /app/app.jar
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=60s --retries=3 \
  CMD wget -q -O- http://127.0.0.1:8080/actuator/health/liveness || exit 1
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/app.jar"]
```

`.dockerignore` :

```text
target/
.git
.gitignore
.idea/
.vscode/
*.iml
.env*
*.pem
*.key
Dockerfile*
.dockerignore
```

### Grille : points de discussion

| N° | À vérifier ou à discuter |
| :---: | :--- |
| 2 | une image distroless Java 21 est acceptée, mais sans shell ni `wget` : `HEALTHCHECK`, `id` et `kubectl exec … wget` ne fonctionnent plus |
| 3 | `21-jre-alpine` sans empreinte : critère non atteint |
| 6-7 | UID supérieur à 10000 : évite de coïncider avec un utilisateur de l'hôte |
| 8 | `COPY --chown=10001` est une erreur fréquente : l'application pourrait remplacer son propre JAR |
| 11 | forme « shell » : PID 1 est `sh`, le signal d'arrêt n'atteint pas Java, l'arrêt propre (`shutdown: graceful`) ne fonctionne pas |
| 13 | sans `apk upgrade`, Trivy trouvait encore 12 failles HIGH système (image du 11/12/2026) ; avec, 0. Contrepartie à discuter : deux constructions à des dates différentes ne donnent plus exactement la même image, d'où l'intérêt de déployer l'**empreinte** de l'image produite |

**Questions**

1. Le Dockerfile n'agit que sur le système et l'environnement. Les bibliothèques viennent du `pom.xml` (Spring Boot 3.2.4, pilote PostgreSQL 42.6.0).
2. Un responsable nommé, aidé d'un outil (Renovate, Dependabot) ou d'un pipeline planifié qui propose la nouvelle empreinte. Sans cela, l'épinglage fige les failles.
3. Par la `readinessProbe` sur `/actuator/health/readiness`. Il n'y a ni `livenessProbe` ni `startupProbe` : à ajouter.

## Exercice 2 : solution de `registries.yaml`

```yaml
configs:
  "lab:5000":
    auth:
      username: campus-ci
      password: MOT_DE_PASSE
    tls:
      ca_file: /etc/rancher/k3s/registre-lab.crt
```

**Questions**

1. Oui : les identifiants sont ceux du nœud, et tout pod de tout namespace en profite. Acceptable pour une équipe unique. Sur un cluster partagé : `imagePullSecrets` par namespace, et le contrôleur d'admission `AlwaysPullImages`, sinon une image déjà présente sur le nœud reste utilisable sans identifiants.
2. Il peut **pousser** une image piégée, donc compromettre tous les déploiements suivants. Il faut un registre qui gère l'autorisation (Harbor, ECR, Docker Hub avec jetons à portée limitée) : compte en écriture pour le pipeline, en lecture seule pour les nœuds.

### Pièges

| Symptôme | Cause et remède |
| :--- | :--- |
| `x509: certificate signed by unknown authority` après le redémarrage | `ca_file` faux, ou k3s non redémarré |
| `x509: certificate is not valid for any names` | SAN oublié : régénérer, recopier à **trois** endroits (Ubuntu, Docker, k3s), redémarrer le registre et k3s |
| `401 Unauthorized` côté k3s | mot de passe non substitué (`sudo grep password /etc/rancher/k3s/registries.yaml`), ou clé de `configs` sans `:5000` |
| `http: server gave HTTP response to HTTPS client` | le registre ouvert tourne encore |
| registre qui redémarre en boucle | dossier `~/registre/data` créé par root : `sudo chown -R ubuntu: ~/registre` |
| k3s ne redémarre pas | YAML invalide : `sudo journalctl -u k3s -n 30` |
| `connection refused` sur `lab:5000` | `lab` ne désigne pas `127.0.1.1` : vérifier `/etc/hosts` |
| Trivy : `context deadline exceeded` | base Java en cours de téléchargement : attendre, ou ajouter `--timeout 15m` |
| `ImagePullBackOff` | attente croissante entre deux essais : `kubectl -n campus delete pod -l app.kubernetes.io/name=campus-backend` relance aussitôt |

Docker tolère les registres en `127.0.0.0/8` sans vérifier le certificat. Ne pas présenter la réussite du `push` comme la preuve que `certs.d` fonctionne : la preuve vient de `curl`, de Trivy et de k3s.

## Exercice 3

* **Étape 1 :** code retour `1` attendu sur `1.1.0`, avec au moins `CVE-2024-1597` et des failles de Tomcat embarqué et de Spring. Le 11/12/2026, `1.1.1` gardait 43 failles de bibliothèques (34 HIGH, 9 CRITICAL). Le détail varie avec la base de Trivy.
* **Version du pilote :** `42.7.12` n'avait aucune faille connue le 11/12/2026, contrairement à `42.7.7` (deux HIGH). À revérifier avant chaque session.
* **`1.1.1` n'est pas redéployée** : c'est voulu, elle ne passe pas encore la barrière. Le Campus de lab garde `1.1.0` pour la suite.

**Exemple d'exception acceptable** (la CVE choisie varie ; vérifier que la justification correspond à sa fiche) :

```text
# Bibliothèque : <groupe:nom version>
# Justification : la fonction vulnérable (<laquelle>) n'est pas activée dans le Campus ; vérifié dans application.yaml
# Responsable : responsable développement. Correction : montée de Spring Boot, prochain sprint
CVE-AAAA-NNNNN exp:AAAA-MM-JJ
```

Refuser : « bloque le pipeline », « faux positif » sans preuve, une date au-delà de 30 jours, toutes les CVE listées d'un coup.

**Questions**

1. Bloquer sur une faille sans correctif arrête l'équipe sans qu'elle puisse agir : raisonnable pour la barrière. Comme seul contrôle, il cache un risque réel : il faut un rapport périodique **sans** l'option, pour décider d'une mesure d'attente ou d'un changement de composant.
2. D'abord `jq` sur les SBOM archivés de toutes les images en production (présence et version), puis `trivy image --image-src remote` ou `trivy sbom`. Le SBOM répond même si la base de Trivy ne connaît pas encore la CVE.

## Exercice 4 : politique d'exemple

Une politique correcte est courte, vérifiable et tenable. Exemple de valeurs :

| Section | Exemple de réponse |
| :--- | :--- |
| 1. Bases | `maven:3.9.x-eclipse-temurin-21` (construction) ; `eclipse-temurin:21-jre-alpine@sha256:…` ; `nginxinc/nginx-unprivileged:<tag>@sha256:…` ; `postgres:16-alpine@sha256:…`. Révision mensuelle, et sous 48 h si CRITICAL. Interdits : `latest`, images personnelles de Docker Hub |
| 2. Dockerfile | multi-stage, `USER` numérique, aucun secret, `hadolint` bloquant |
| 3. Quand | `hadolint` avant le build (bloquant) ; `trivy image --exit-code 1` avant le push (bloquant) ; registre chaque semaine ; production chaque jour (alerte, non bloquant) |
| 4. Seuils | refus si HIGH ou CRITICAL corrigeable, hors exception valide ; tout secret trouvé : refus et révocation ; sans correctif : accepté avec suivi |
| 6. Exceptions | responsable technique, 30 jours au plus, `.trivyignore` versionné et relu en *pull request* |
| 7. Registre | TLS, compte d'écriture réservé au pipeline, compte de lecture pour les nœuds, rotation tous les 90 jours, 10 derniers tags conservés |
| 8. Traçabilité | SBOM CycloneDX par version, conservé tant que l'image est en production et 1 an après |

| Sévérité | Exposé à Internet | Interne | Délai dépassé |
| :--- | :---: | :---: | :--- |
| CRITICAL | 48 h | 7 jours | mesure d'attente, ou retrait du service |
| HIGH | 7 jours | 30 jours | décision écrite du responsable |
| MEDIUM | 30 jours | 90 jours | revue mensuelle |
| LOW | prochaine mise à jour | prochaine mise à jour | sans objet |
| Déjà exploitée (KEV) | 24 h | 48 h | coupure de l'exposition |

Ces délais sont des exemples : avec deux personnes, accepter des délais plus longs s'ils sont assumés et assortis d'une mesure d'attente.

### Grille du livrable

| Critère | Points |
| :--- | :---: |
| Moments d'analyse définis, dont un **avant** le push et un **en production** | 2 |
| Seuil de refus exprimé par une commande ou une règle non ambiguë | 2 |
| Délais par sévérité, avec une action si le délai est dépassé | 2 |
| Exceptions : justification, responsable, expiration | 2 |
| Responsables nommés par fonction, avec remplaçant | 1 |
| Registre : droits de pousser et de tirer distincts | 1 |
| Permet de trancher le cas de l'image `1.1.1` | 2 |

**Acquis : 9 sur 12 ou plus.** Verdict attendu pour `1.1.1` : refusée tant que des failles HIGH ou CRITICAL corrigeables restent sans exception valide. Décision du responsable technique : monter Spring Boot dans le délai prévu.
