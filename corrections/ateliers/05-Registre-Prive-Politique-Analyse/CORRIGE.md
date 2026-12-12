# Corrigé — Atelier 05 : Dockerfile durci, registre privé, politique d'analyse

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (65 min)

Étape 0 : 3 · Ex. 1 : 20 (build 3 à 5 min, en parallèle dans le second terminal) · Ex. 2 : 20 · Ex. 3 : 10 · Ex. 4 politique : 12.

Scripts fournis dans `starter/` (copiés dans `~/atelier05`) : `compter-failles.sh` (Ex. 1), `lancer-registre.sh` et `declarer-registre-k3s.sh` (Ex. 2). Faites-les lire (`cat`) avant de les lancer.

## Trous à compléter

Fichiers complets dans `solutions/`. Ne donnez la solution qu'après avoir fait relire le cours (module 2 : moindre privilège, multi-étapes, barrière, registre privé).

| Exercice | Attendu |
| :--- | :--- |
| 1 | `Dockerfile.durci` : `COPY --from=build …`, `USER 10001:10001` |
| 2 | `docker login 127.0.0.1:5000 -u campus-ci --password-stdin < …` |
| 2 | `registries.yaml` : endpoint `"http://127.0.0.1:5000"`, `username: campus-ci` |
| 3 | `trivy image … --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 …` |
| 3 | `trivy image -q --format cyclonedx …` |

Erreurs fréquentes : endpoint sans `http://` (k3s tente HTTPS : `http: server gave HTTP response to HTTPS client` dans les événements du pod) ; `--severity HIGH, CRITICAL` avec une espace (seul HIGH est pris).

## Réponses

**Exercice 1**
1. Les bibliothèques viennent du `pom.xml` (Spring Boot 3.2.4) : seule une montée de version de l'application les corrige. C'est le travail des développeurs, organisé dans la chaîne de l'atelier 13.

**Exercice 2**
1. root sur `lab` (fichier en 600). Dans Bitbucket : variable *Secured* du dépôt ou de l'environnement.
2. Non : un compte en lecture seule (`pull`) pour les nœuds, un compte `push` pour la CI, des mots de passe différents.

**Exercice 3**
1. On cherche `postgresql` et sa version dans chaque SBOM conservé (`grep "postgresql@"` sur les inventaires, ou `trivy sbom` pour les réanalyser) : chaque fichier qui répond désigne une image touchée.

Le code retour s'affiche avec `echo $?` **juste après** la commande `trivy` : toute autre commande entre les deux le remplace.

**À dire :** la barrière reste **rouge**, c'est voulu ; ne pas laisser un stagiaire « réparer » en baissant le seuil.

## Politique attendue (points clés)

Images de base nommées et épinglées ; `hadolint` avant build ; `trivy --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed` avant push ; scan nocturne ; délais CRITICAL 7 j exposé / 30 j interne, HIGH 30 / 90 j ; exceptions datées par un responsable sécurité ; registre authentifié, comptes séparés ; SBOM CycloneDX conservé.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| port 5000 occupé | registre d'un autre atelier | `docker rm -f registre-ouvert registre campus-registry` |
| `ErrImagePull` … `401` dans k3s | mot de passe absent de `registries.yaml` | relancer `bash declarer-registre-k3s.sh` depuis `~/atelier05` |
| `lancer-registre.sh` : `Conflict… name "/registre"` | script déjà lancé | `docker rm -f registre`, puis relancer |
| `http: server gave HTTP response to HTTPS client` (Docker) | registre hors de 127.0.0.0/8 | garder `127.0.0.1:5000` |
