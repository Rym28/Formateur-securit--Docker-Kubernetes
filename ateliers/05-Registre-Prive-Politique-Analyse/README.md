# Atelier 05 : Durcir le Dockerfile du backend et définir une politique d'analyse d'images

### Objectifs Pédagogiques :
* **Durcir** le Dockerfile du vrai backend du Campus et **mesurer** le gain.
* **Montrer** pourquoi un registre sans mot de passe est dangereux, puis **monter** un registre privé, déclaré à k3s.
* **Poser** une barrière d'analyse qui bloque une image vulnérable, et **produire** son inventaire (SBOM).
* **Rédiger** la politique d'analyse d'images de votre équipe.

> **Programme Dawan CYB102776-F, module 2** « Sécuriser les images, registres et exécutions Docker » · **atelier fil rouge du module** · Durée : 65 min
>
> Points traités : registre sécurisé (authentification, autorisation, scan de vulnérabilités) · scans d'images dans la chaîne CI/CD · politique d'analyse d'images.

<div class="admonition note" markdown>
<p class="admonition-title"><strong>Comment travailler</strong></p>

* Ouvrez **deux terminaux** sur votre machine : `ssh lab` (Atelier 00). La construction du backend dure quelques minutes.
* **Tout est donné**, sauf le livrable : `~/livrables/POLITIQUE-ANALYSE-IMAGES.md`. Copiez les commandes **une par une**, dans l'ordre. Chaque commande est précédée d'un commentaire `#` qui dit ce qu'elle fait.
* Chaque bloc commence par un **Résumé** : lisez-le avant de taper.
* Comparez avec le **Résultat attendu**, puis répondez aux questions.
* Le registre écoute sur `127.0.0.1` seulement, sans TLS : acceptable pour un lab. **En production, TLS est obligatoire.**

</div>

---

## Contexte Métier

Le backend Spring Boot du Campus est construit par un Dockerfile minimal : JRE complet, root, aucun contrôle. Un collègue propose « un petit registre interne, sans mot de passe, c'est plus simple ». La direction demande une règle écrite : **quelle image a le droit d'aller en production ?**

```text
 Dockerfile ──► hadolint ──► build ──► trivy (barrière) ──► registre privé ──► k3s
                                         │ refus si HIGH/CRITICAL            (mot de passe)
                                         └──► SBOM (inventaire)
```

---

## Étape 0 : Préparer le dossier (3 min)

**Résumé :** vous déployez le Campus de départ, puis vous créez vos dossiers de travail.

**Terminal `lab`**

```bash
# Déploie le Campus de départ
kubectl apply -f ~/formation/ateliers/commun/campus-depart.yaml

# Crée le dossier de l'atelier et le dossier des livrables
mkdir -p ~/atelier05 ~/livrables
```

**Résumé :** vous copiez le code du backend et les fichiers de l'atelier, puis le modèle du livrable (sans écraser une version déjà commencée).

**Terminal `lab`**

```bash
# Copie le code du backend
cp -r ~/formation/campus-app/backend ~/atelier05/

# Copie les fichiers de l'atelier (Dockerfile durci, scripts, modèles)
cp ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/starter/* ~/atelier05/

# Copie le modèle du livrable, sauf s'il existe déjà
cp --update=none ~/atelier05/POLITIQUE-ANALYSE-IMAGES.md ~/livrables/

# Se place dans le dossier de l'atelier
cd ~/atelier05

# Affiche le Dockerfile actuel du backend
cat backend/Dockerfile
```

Résultat attendu : un Dockerfile court. Repérez ce qui manque : `USER`, image d'exécution minimale.

---

## Exercice 1 : Durcir le Dockerfile du backend (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Le durcissement corrige les failles du **système** de l'image ; celles des **bibliothèques** demandent une mise à jour du code.

</div>

**Résumé :** vous gardez l'ancien Dockerfile, vous installez le Dockerfile durci, puis vous lancez la construction (3 à 5 minutes).

**Terminal `lab`**

```bash
# Renomme l'ancien Dockerfile, pour comparer
mv backend/Dockerfile backend/Dockerfile.avant

# Installe le Dockerfile durci
cp Dockerfile.durci backend/Dockerfile

# Installe le .dockerignore (ce qui n'entre pas dans l'image)
cp dockerignore.durci backend/.dockerignore

# Construit l'image durcie
docker build -t campus/backend:1.1.0 backend
```

**Résumé :** pendant la construction, dans le **second** terminal, vous comparez les deux Dockerfiles et vous les faites relire par `hadolint`.

**Terminal `lab`** (second terminal)

```bash
# Se place dans le dossier de l'atelier
cd ~/atelier05

# Affiche les différences entre l'ancien et le nouveau Dockerfile
diff backend/Dockerfile.avant backend/Dockerfile

# Relit l'ancien Dockerfile : des remarques
hadolint backend/Dockerfile.avant

# Relit le nouveau : aucune sortie = aucune remarque
hadolint backend/Dockerfile
```

**Résumé :** toujours dans le second terminal, vous regardez l'image publiée aujourd'hui : son utilisateur et sa taille.

**Terminal `lab`** (second terminal)

```bash
# Affiche l'utilisateur de l'image actuelle
docker run --rm --entrypoint id regaieg/campus:backend-1.0.0

# Affiche sa taille
docker images regaieg/campus:backend-1.0.0
```

Notez l'utilisateur et la taille : vous les comparerez à la nouvelle image.

**Résumé :** une fois la construction finie, vous vérifiez la nouvelle image : utilisateur, et JAR non modifiable.

**Terminal `lab`**

```bash
# Affiche l'utilisateur de la nouvelle image
docker run --rm --entrypoint id campus/backend:1.1.0

# Essaie de modifier le JAR de l'application
docker run --rm --entrypoint touch campus/backend:1.1.0 /app/app.jar
```

Résultat attendu : `uid=10001(campus) gid=10001(campus) groups=10001(campus)`, puis `touch: /app/app.jar: Permission denied`.

**Résumé :** un petit script compte les failles graves qui ont un correctif, dans le **système** (`os`) puis dans les **bibliothèques** (`library`), avant puis après.

**Terminal `lab`**

```bash
# Affiche le script (il est commenté)
cat compter-failles.sh

# Compte les failles de l'image actuelle
bash compter-failles.sh regaieg/campus:backend-1.0.0

# Compte les failles de la nouvelle image
bash compter-failles.sh campus/backend:1.1.0
```

<details class="example" markdown>
<summary><strong>Résultat attendu</strong></summary>

```text
regaieg/campus:backend-1.0.0 os : 9
regaieg/campus:backend-1.0.0 library : 49
campus/backend:1.1.0 os : 0
campus/backend:1.1.0 library : 45
```

Les nombres changent avec la base de Trivy. Le système est propre ; les bibliothèques ne bougent presque pas.

</details>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Pourquoi le durcissement du Dockerfile ne change-t-il presque rien aux failles des bibliothèques ? Qui doit les corriger ?

</div>

---

## Exercice 2 : Un registre privé, avec mot de passe (20 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Un registre sans mot de passe laisse **n'importe qui remplacer** vos images.
* k3s connaît le registre et son mot de passe par le fichier `registries.yaml`.

</div>

**Résumé :** vous lancez le registre « tout simple » du collègue, **sans mot de passe**, et l'équipe y pousse son backend.

**Terminal `lab`**

```bash
# VOLONTAIREMENT NON SÉCURISÉ — démonstration : un registre sans mot de passe
docker run -d --name registre-ouvert -p 127.0.0.1:5000:5000 registry:2.8.3

# Donne au backend son nom dans ce registre
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0

# Pousse le backend dans le registre
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

**Résumé :** un « attaquant » pousse **son** image (Alpine) sous le même nom et le même tag. Personne ne lui demande qui il est.

**Terminal `lab`**

```bash
# L'attaquant donne à Alpine le nom du backend
docker tag alpine:3.20 127.0.0.1:5000/campus/backend:1.1.0

# Il la pousse : elle remplace le backend
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

**Résumé :** l'équipe retélécharge « son » backend, et regarde ce qu'elle a obtenu. Puis vous arrêtez la démonstration.

**Terminal `lab`**

```bash
# Supprime la copie locale du backend
docker rmi 127.0.0.1:5000/campus/backend:1.1.0

# Retélécharge le backend depuis le registre
docker pull -q 127.0.0.1:5000/campus/backend:1.1.0

# Affiche le système de l'image obtenue
docker run --rm 127.0.0.1:5000/campus/backend:1.1.0 head -1 /etc/os-release

# Fin de la démonstration : supprime le registre ouvert
docker rm -f -v registre-ouvert

# Supprime l'image piégée
docker rmi 127.0.0.1:5000/campus/backend:1.1.0
```

Résultat attendu : `NAME="Alpine Linux"`. Le registre n'a demandé l'identité de personne.

**Résumé :** un script lance le registre privé : il crée le compte `campus-ci` avec un mot de passe aléatoire, puis lance le registre durci (comme à l'Atelier 04).

**Terminal `lab`**

```bash
# Affiche le script (chaque option est expliquée)
cat lancer-registre.sh

# Lance le registre privé
bash lancer-registre.sh

# Interroge le registre SANS mot de passe
curl -s -i http://127.0.0.1:5000/v2/_catalog | head -1
```

Résultat attendu : `HTTP/1.1 401 Unauthorized` : le registre refuse.

**Résumé :** vous vous connectez au registre avec le compte `campus-ci`, puis vous y poussez le backend.

**Terminal `lab`**

```bash
# Se connecte (le mot de passe est lu dans le fichier, il n'apparaît pas à l'écran)
docker login 127.0.0.1:5000 -u campus-ci --password-stdin < ~/registre/mdp-campus-ci.txt

# Donne au backend son nom dans le registre privé
docker tag campus/backend:1.1.0 127.0.0.1:5000/campus/backend:1.1.0

# Pousse le backend
docker push -q 127.0.0.1:5000/campus/backend:1.1.0
```

Résultat attendu : `Login Succeeded`, puis le nom de l'image poussée.

**Résumé :** un script déclare le registre à k3s (fichier `registries.yaml`, avec le mot de passe), puis redémarre k3s. Les pods continuent de tourner.

**Terminal `lab`**

```bash
# Affiche le modèle de déclaration (MOT_DE_PASSE sera remplacé)
cat registries.yaml

# Affiche le script
cat declarer-registre-k3s.sh

# Installe la déclaration et redémarre k3s
bash declarer-registre-k3s.sh
```

Résultat attendu : `node/lab condition met`.

**Résumé :** le backend du Campus est maintenant tiré depuis le registre privé.

**Terminal `lab`**

```bash
# Change l'image du backend
kubectl -n campus set image deployment/campus-backend backend=127.0.0.1:5000/campus/backend:1.1.0

# Attend la fin de la mise à jour
kubectl -n campus rollout status deployment/campus-backend --timeout=240s

# Affiche l'utilisateur dans le pod
kubectl -n campus exec deploy/campus-backend -- id
```

Résultat attendu : `successfully rolled out`, puis `uid=10001(campus)`.

<div class="admonition info" markdown>
<p class="admonition-title"><strong>Authentification n'est pas autorisation</strong></p>

Votre registre **authentifie** (il demande qui vous êtes), mais n'**autorise** rien de plus fin : tout compte connu peut pousser et tirer **toutes** les images. Un registre d'entreprise (Harbor, GitLab Container Registry, Amazon ECR, Azure Container Registry) donne des **rôles par projet** :

| Compte | Droit utile | Droit à refuser |
| :--- | :--- | :--- |
| la CI (`campus-ci`) | **pousser** dans `campus/*` | pousser ailleurs, supprimer |
| les nœuds k3s | **tirer** `campus/*` | pousser |
| un développeur | tirer | pousser en production |

</div>

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Le mot de passe de `campus-ci` est écrit dans `/etc/rancher/k3s/registries.yaml`. Qui peut le lire ? Dans un pipeline Bitbucket, où le rangeriez-vous ?
2. Faut-il le même compte pour les nœuds (qui tirent) et pour la CI (qui pousse) ?

</div>

---

## Exercice 3 : Une barrière d'analyse et un inventaire (10 min)

<div class="admonition abstract" markdown>
<p class="admonition-title"><strong>Ce que vous allez comprendre</strong></p>

* Une barrière n'arrête rien si elle ne renvoie pas un **code d'erreur** (`--exit-code 1`).
* Une exception est **écrite, justifiée et datée** ; on ne baisse jamais le seuil.

</div>

**Résumé :** vous passez l'image à la barrière : toute faille HIGH ou CRITICAL corrigeable = refus. Vous lisez ensuite son code retour.

**Terminal `lab`**

```bash
# La barrière : analyse l'image, rapport écrit dans rapport-trivy.txt
trivy image -q --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 campus/backend:1.1.0 > rapport-trivy.txt

# Affiche le code retour de la commande précédente (0 = accepté, 1 = refusé)
echo $?

# Affiche les totaux du rapport
grep "^Total" rapport-trivy.txt
```

Résultat attendu : `1`, puis des totaux non nuls. **L'image est refusée, et c'est voulu** : ses bibliothèques datent de Spring Boot 3.2.4. La correction (montée de version) se fait à l'Atelier 13.

**Résumé :** vous lisez le modèle d'exception, puis vous produisez l'inventaire de l'image (SBOM) et y cherchez le pilote PostgreSQL.

**Terminal `lab`**

```bash
# Affiche le modèle d'exception (justifiée et datée)
cat trivyignore.exemple

# Produit l'inventaire de l'image, au format CycloneDX
trivy image -q --format cyclonedx --output ~/livrables/sbom-backend-1.1.0.cdx.json campus/backend:1.1.0

# « Utilisons-nous le pilote PostgreSQL, en quelle version ? »
grep "postgresql@" ~/livrables/sbom-backend-1.1.0.cdx.json
```

Résultat attendu : des lignes `pkg:maven/org.postgresql/postgresql@…` : la version du pilote est après le `@`.

<div class="admonition question" markdown>
<p class="admonition-title"><strong>À vous de répondre</strong></p>

1. Une CVE critique est publiée demain sur `postgresql`. Comment l'inventaire vous dit-il quelles images sont touchées ?

</div>

---

## Exercice 4 : Rédiger la politique d'analyse d'images (12 min)

**À faire :** complétez le livrable pour **votre** équipe. Ouvrez-le avec la commande ci-dessous. Appuyez-vous sur ce que vous venez de faire.

**Terminal `lab`**

```bash
# Ouvre le livrable dans l'éditeur micro (Ctrl+S enregistre, Ctrl+Q quitte)
micro ~/livrables/POLITIQUE-ANALYSE-IMAGES.md
```

| Partie | Ce que vous avez sous les yeux |
| :--- | :--- |
| 1. Images de base | `eclipse-temurin:21-jre-alpine`, `nginx-unprivileged`, `postgres:16-alpine` |
| 2. Dockerfile | les règles de l'Atelier 04, `hadolint` |
| 3. Quand analyser | `hadolint` avant, `trivy image --exit-code 1` avant le push, un scan chaque nuit |
| 4. Seuils | `--severity HIGH,CRITICAL --ignore-unfixed` |
| 5. Exceptions | le modèle `trivyignore.exemple` |
| 6. Registre | compte `campus-ci`, port sur la boucle locale |
| 7. Traçabilité | le SBOM CycloneDX |

---

## À retenir

* Un Dockerfile durci règle les failles du **système** ; les **bibliothèques** se corrigent en montant les versions de l'application.
* Un registre doit **demander un mot de passe** à qui pousse et à qui tire ; k3s le connaît par `registries.yaml`.
* Une barrière renvoie un **code d'erreur** ; une exception a une **date de fin** ; un SBOM répond à « sommes-nous touchés ? ».

---

## Critères de Validation (Checklist)

- [ ] `campus/backend:1.1.0` tourne en `uid=10001`, avec 0 faille système grave corrigeable.
- [ ] Le registre répond `401` sans mot de passe, et le backend du Campus vient de `127.0.0.1:5000`.
- [ ] La barrière Trivy renvoie `1` sur l'image, et vous savez expliquer pourquoi.
- [ ] `~/livrables/sbom-backend-1.1.0.cdx.json` existe.
- [ ] **Livrable :** `~/livrables/POLITIQUE-ANALYSE-IMAGES.md` n'a plus de `???`.

---

## Nettoyage

**Résumé :** un script supprime le registre, sa déclaration à k3s, les images, le Campus et les dossiers de travail. Il garde `~/livrables`.

**Terminal `lab`**

```bash
# Remet la machine dans l'état d'avant l'atelier
bash ~/formation/ateliers/05-Registre-Prive-Politique-Analyse/scripts/nettoyer-atelier05.sh

# Supprime le volume du registre
docker volume rm registre-data
```
