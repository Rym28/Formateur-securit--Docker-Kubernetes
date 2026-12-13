# Corrigé — Atelier 13bis : DevSecOps, chaîne de contrôle avec Bitbucket Pipelines (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (125 min, version mission : environ 5 minutes de plus que l'atelier 13)** : Matin (55 min) : Étape 0 : 5 · Ex. 1 dépôt, runner, droits : 15 (compte Bitbucket et clé SSH créés à l'atelier 09) · Ex. 2 secrets SonarQube et Cosign : 10 · Ex. 3 pipeline à compléter, #1 (rouge) : 25. Après-midi (65 min) : Ex. 4 corrections et pipeline #2 (vert) : 25 · Ex. 5 `main`, production signée, image pirate, pipeline empoisonné, livrable : 40.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 i) prédiction | droits du pipeline | modifier `campus-backend` : `yes` ; lire les Secrets : `no` |
| 3 b) prédiction | premier step rouge | 1 et 2 passent ou échouent selon le dépôt ; le premier rouge attendu est le **3** (configurations : conteneurs root) ou le **4** (image : bibliothèques Spring Boot 3.2.4) |
| 5 b) prédiction | message de Bitbucket | refus du push : la branche `main` n'accepte que les pull requests |
| 5 e) mission | `cosign ___ … ___` | `verify`, `cosign.pub` |
| 5 f) attaque | les trois commandes | `docker tag alpine:3.20 127.0.0.1:5000/campus/backend:pirate`, `docker push -q …:pirate`, `cosign verify --key ~/campus-portal/cosign.pub --insecure-ignore-tlog=true 127.0.0.1:5000/campus/backend:pirate` → `no signatures found`, code `10` |

> *À dire (5 f) :* « L'image pirate porte le bon nom, mais pas notre signature. Le nom se copie, la signature ne se copie pas. »

---

## Exercice 1 : Relier Bitbucket à `lab`

```bash
ssh -T git@ssh.bitbucket.org
ssh-keygen -t ed25519 -N "" -C "lab-formation" -f ~/.ssh/bitbucket
cat ~/atelier13/ssh-config-bitbucket >> ~/.ssh/config
chmod 600 ~/.ssh/config
cat ~/.ssh/bitbucket.pub
mkdir ~/campus-portal
cd ~/campus-portal
cp -r ~/formation/campus-app/backend .
cp -r ~/formation/campus-app/frontend .
cp -r ~/formation/campus-app/campus-chart .
cp ~/atelier13/gitignore .gitignore
git init -b main
git config user.name "<prenom>"
git config user.email "<prenom>@example.com"
git add .
git commit -m "Campus Summer Portal : version de départ"
git remote add origin git@ssh.bitbucket.org:<espace>/campus-portal.git
git push -u origin main
tmux new -s runner
sudo -iu bbrunner
sudo -iu bbrunner
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i patch deployment/campus-backend -n campus
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i get secrets -n campus
kubectl --kubeconfig ~/.kube/campus-deployer.yaml auth can-i list pods -n kube-system
exit
```

Résultat : `authenticated via ssh key.` et `You can use git to connect to Bitbucket.` ; dans **Bitbucket**, l'onglet **Source** montre `backend`, `frontend` et `campus-chart` ; dans **Bitbucket**, page **Runners**, le runner `lab` est **ONLINE**, avec les étiquettes `self.hosted` et `linux.shell`.

Réponses :
1. Le runner exécute la commande : le jeton du déployeur s'affiche dans le journal. Écriture réservée à l'équipe, runner de production séparé.
   > *À dire :* « Le runner exécute le code de quiconque peut pousser. Pouvoir écrire dans le dépôt, c'est pouvoir lire ses secrets. »
2. Modifier l'image de `campus-backend` (donc exécuter n'importe quel code dans le namespace), pendant 8 heures ; ni Secrets, ni `exec`, ni autre namespace.
   > *À dire :* « Un jeton limité et court : volé, il ne donne qu'une porte, et pour une journée. »

---

## Exercice 2 : Donner au pipeline ses deux secrets : SonarQube et Cosign

```bash
sudo -iu bbrunner
install -d -m 700 ~/.cosign
cd ~/.cosign
(umask 077; openssl rand -base64 32 > mot-de-passe)
COSIGN_PASSWORD="$(cat mot-de-passe)" cosign generate-key-pair
ls -l ~/.cosign
exit
sudo cat /home/bbrunner/.cosign/cosign.pub > ~/campus-portal/cosign.pub
cat ~/campus-portal/cosign.pub
```

Résultat : un bloc `-----BEGIN PUBLIC KEY-----` … `-----END PUBLIC KEY-----`.

Réponses :
1. Il faut **les deux** pour signer : qui vole le runner a la clé chiffrée sans le mot de passe ; qui lit Bitbucket a le mot de passe sans la clé.
   > *À dire :* « Comme un coffre à deux clés gardées par deux personnes : une seule ne suffit pas. »
2. Non : une clé publique est faite pour être lue. Tous ceux qui vérifient (pipeline, contrôleur d'admission) en ont besoin.
   > *À dire :* « La clé publique, c'est le modèle de la signature : tout le monde peut comparer, personne ne peut imiter. »

---

## Exercice 3 : Lancer la chaîne : le pipeline rouge

Fichiers : `bitbucket-pipelines.yml` : step 3 `--exit-code 1` ; step 5 `-Dsonar.qualitygate.wait=true` ; step 6 `cosign sign` ; step 7 `cosign verify` et `trigger: manual`

```bash
cd ~/campus-portal
git switch -c dev
cp ~/atelier13/bitbucket-pipelines.yml .
git add bitbucket-pipelines.yml cosign.pub
git commit -m "ci: chaine de controle"
git push -u origin dev
mkdir -p ~/livrables
cp --update=none ~/atelier13/CHAINE-CONTROLE.md ~/livrables/
```

Réponses :
1. Le step 3, `trivy config` (règle `DS-0002`) : hadolint n'impose pas `USER`. Combiner des outils complémentaires.
   > *À dire :* « Un outil vert ne veut pas dire « tout va bien » : il veut dire « rien dans mon domaine ». »
2. Des bibliothèques Java de l'application.
   > *À dire :* « Le système est propre ; ce sont les dépendances qui vieillissent. »
3. SonarQube juge **notre code** ; Trivy juge **nos dépendances** et nos configurations. Les failles viennent ici des bibliothèques.
   > *À dire :* « SonarQube relit ce que l'équipe a écrit ; Trivy vérifie ce qu'elle a importé. Ce sont deux contrôles différents. »

---

## Exercice 4 : Corriger et revérifier : le pipeline vert

```bash
diff backend/Dockerfile ~/atelier13/correctifs/backend.Dockerfile
cp ~/atelier13/correctifs/backend.Dockerfile backend/Dockerfile
cp ~/atelier13/correctifs/frontend.Dockerfile frontend/Dockerfile
git apply ~/atelier13/spring-boot-4.2.patch
git diff --stat backend/
date -d "+30 days" +%F
cp ~/atelier13/correctifs/trivyignore .trivyignore
git add -A
git commit -m "fix: conteneurs non root, Spring Boot 4.2.0, exceptions datees du chart"
git push
```

Résultat : le `diff` montre l'ajout de `apt-get upgrade` et de `USER 10001:10001` ; deux lignes du type `KSV-0014 exp:2027-01-11`, chacune sous sa justification. À cette date, Trivy signalera de nouveau le problème : l'exception ne s'oublie pas.

---

## Exercice 5 : Protéger `main`, livrer une image signée, terminer le livrable

```bash
git switch main
git commit --allow-empty -m "push direct"
git push origin main
git reset --hard origin/main
git switch dev
kubectl -n campus get deployment campus-backend -o wide
docker images --digests 127.0.0.1:5000/campus/backend
kubectl -n campus exec deploy/campus-backend -- id -u
curl -s http://127.0.0.1:30080/api/dashboard
REF=$(kubectl -n campus get deployment campus-backend -o jsonpath='{.spec.template.spec.containers[0].image}')
cosign verify --key ~/campus-portal/cosign.pub --insecure-ignore-tlog=true "$REF" > /dev/null
docker pull -q alpine:3.20
docker tag alpine:3.20 127.0.0.1:5000/campus/backend:pirate
docker push -q 127.0.0.1:5000/campus/backend:pirate
cosign verify --key ~/campus-portal/cosign.pub --insecure-ignore-tlog=true 127.0.0.1:5000/campus/backend:pirate
cp ~/campus-portal/bitbucket-pipelines.yml ~/livrables/
cp ~/campus-portal/.trivyignore ~/livrables/trivyignore.txt
```

Réponses :
1. Aucun : la chaîne ne voit que ce qui passe par elle. Gatekeeper (registres autorisés, digest obligatoire) refuserait l'image.
   > *À dire :* « Le pipeline garde l'entrée principale ; kubectl est une porte de service. Il faut un garde aux deux. »
2. Personne : d'où le pipeline planifié (*Schedules*) et l'audit de l'atelier 14.
   > *À dire :* « Une image saine aujourd'hui peut être vulnérable demain sans qu'on touche une ligne : il faut rescanner régulièrement. »
3. Oui, `kubectl set image` passerait : la vérification est dans le pipeline. Il faut un contrôleur d'admission qui vérifie les signatures (policy-controller de Sigstore, Kyverno).
   > *À dire :* « Signer ne sert que si quelqu'un vérifie à l'entrée du cluster. Sinon, c'est un tampon que personne ne regarde. »

---

## Pour le formateur

### Vérifié sur la machine de lab (12/12/2026)

* `preparer-atelier.sh` : cosign v2.4.1 installé, somme SHA-256 contrôlée (`cosign-linux-amd64: OK`).
* `cosign generate-key-pair` (mot de passe par `COSIGN_PASSWORD`) : `cosign.key` en 600, `cosign.pub` en 644.
* Rejoué le 13/12/2026 avec le mot de passe tiré au hasard (`openssl rand -base64 32` dans `~/.cosign/mot-de-passe`, umask 077) : `cosign.key` 600, `cosign.pub` 644, `mot-de-passe` 600. Le pipeline le relit au step 6 (`export COSIGN_PASSWORD="$(cat …)"`) : le journal n'affiche que la commande, jamais la valeur. Plus aucune variable `COSIGN_PASSWORD` dans Bitbucket.
* `cosign sign --yes --tlog-upload=false --key …` sur `127.0.0.1:5000/campus/backend@sha256:…` : `Pushing signature to: 127.0.0.1:5000/campus/backend`.
* `cosign verify --key cosign.pub --insecure-ignore-tlog=true` : validé ; sur une image non signée (`:pirate`) : `Error: no signatures found`, code de retour 10.
* Step 5 : compilation Maven (19 fichiers) puis `sonar-maven-plugin:5.9.0.7382` ; sans jeton, `HTTP 401 Unauthorized` (comportement attendu). Le verdict de la Quality Gate avec un vrai jeton n'a pas été vu : à rejouer avant la session.
* Rejoué en stagiaire le 13/12/2026 (dépôt `campus-portal`, branche `dev`) : pipeline #1 rouge aux steps 3 et 4 comme prévu (captures 08 et 09 toujours exactes : 4 failles Ubuntu, 45 dans `app.jar`) ; exercice 4 joué tel quel (`diff`, `git apply`, `.trivyignore` daté) : pipeline #2, steps 1 à 4 **verts** (step 4 : 1 min 7 s), step 5 en échec `Failed to query server version` faute de `SONAR_TOKEN`. Prévoir le jeton avant l'exercice 3.
* Suite, même jour, avec `SONAR_TOKEN` : #3 (dev) vert, `QUALITY GATE STATUS: PASSED` (step 5 : 54 s) ; push direct sur `main` refusé (`pre-receive hook declined`) ; pull request #1 mergée → #4 (main) : 5 contrôles verts, step 6 signe avec le mot de passe lu dans `~/.cosign/mot-de-passe` (journal : la commande seule), clic **Deploy**, step 7 vert (`cosign verify` puis rollout, 32 s). Production : `@sha256:…` du commit, `id -u` = `10001` ; image `:pirate` : `no signatures found`, code 10.
* Rapports téléchargeables (`rapports/**`, onglet Artefacts) : vérifiés sur #5 (vert) et sur une branche de test au Dockerfile sans `USER` (#6, step 3 rouge, archive de 804 octets bien publiée). Branche de test supprimée.

### Avant la session

* Plan gratuit Bitbucket : 50 min de build Atlassian, mais les builds sur runner auto-hébergé ne sont pas décomptés. Les *merge checks* ne bloquent qu'en Premium.
* Tester la création de compte et d'un runner Linux Shell la veille (Java 25 ou 21 selon la version du runner).
* **Vérification en deux étapes obligatoire** sur chaque compte : sans elle, Bitbucket refuse d'activer Pipelines (`account-service.user.2fa-required`, constaté le 12/12/2026).
* **SSH :** l'hôte est `ssh.bitbucket.org` ; `bitbucket.org` refuse désormais les connexions SSH (message « We have moved our SSH host »).
* Rejouer les deux pipelines : une CVE publiée la veille peut rendre le #2 rouge.

### Exercice 5, étape 4 : le pipeline empoisonné (10 min)

Joué le 13/12/2026 (pipeline #7, branche `test-empoisonne`, vert en 3 s) : `bitbucket-deployer`, `Forbidden` sur les Secrets de `campus` et les pods de `kube-system`, `yes` sur `patch deployment/campus-backend`. Branche supprimée ensuite.

Réponses attendues :

1. Personne : tout compte qui peut écrire dans le dépôt peut exécuter du code sur le runner, donc avec la clé de production. Écrire dans le dépôt = accès au runner.
2. Le compte limité (Role sur un seul Deployment, pas de Secrets, jeton 8 h). Il n'empêche pas `set image` : c'est précisément son droit.
3. Un contrôleur d'admission qui vérifie les signatures Cosign (*policy-controller* de Sigstore, Kyverno) : il refuse l'image non signée quel que soit le chemin (pipeline, `kubectl` à la main).

> *À dire :* « Le pipeline a les clés de la production. Qui peut écrire le pipeline a donc les clés : on limite les auteurs, on limite la clé, et on fait vérifier la signature par le cluster lui-même. »

Sur Bitbucket gratuit, impossible de réserver la clé au seul step de `main` (restriction des déploiements par branche : Premium) : d'où l'importance des deux autres parades.

### Les secrets : à saisir par vous (démo) ou par chaque stagiaire

Deux gestes demandent de saisir un secret (le runner, le jeton SonarQube) : personne d'autre ne les fait à la place du titulaire du compte, et un secret ne se colle jamais dans un chat, un ticket ou un dépôt. La clé Cosign, elle, se crée sans rien taper. Comptez 5 minutes en tout.

**1. Démarrer le runner (exercice 1, h).**

1. Bitbucket, dépôt `campus-portal` : **Repository settings** → **Pipelines** → **Runners** → **Ajouter un runner** : **Linux Shell**, nom `lab` (étiquettes `self.hosted` et `linux.shell` remplies seules) → **Next**.
2. La page affiche quatre commandes : `curl …`, `mkdir … && tar …`, `cd …/bin`, puis `./start.sh --accountUuid … --OAuthClientSecret … --runtime linux-shell --workingDirectory ../temp`. Le secret n'est montré **qu'une fois**.
3. Terminal `lab` : `tmux new -s runner`, puis `sudo -iu bbrunner`, puis `whoami` (doit répondre `bbrunner`). Collez les commandes **une par une**, la dernière précédée d'une **espace** (hors de l'historique).
4. Attendez `ONLINE` dans le journal, puis `Ctrl+B`, `D`. Dans Bitbucket, le runner passe de **UNREGISTERED** à **ONLINE**, version `V8`.
5. Le secret a fuité (collé dans un chat, une capture, un ticket) : **supprimez** le runner (`…` → **Delete**) et recréez-le ; le téléchargement déjà fait sur `lab` reste valable, seule la ligne `./start.sh …` change.

**2. Le jeton SonarQube (exercice 2, a et b).**

1. SonarQube de la session (même adresse qu'à l'Atelier 09), connecté avec le compte du stagiaire : avatar → **My Account** → **Security** → **Generate Tokens** : nom `bitbucket-campus`, type **Global Analysis Token**, expiration **30 days** → **Generate**. Copiez le `sqa_…` : il ne sera plus affiché.
2. Bitbucket, **Repository settings** → **Pipelines** → **Repository variables** :
    * `SONAR_HOST_URL` = l'adresse de SonarQube. **Décochez Sécurisées** : Bitbucket la coche par défaut, et une adresse n'est pas un secret.
    * `SONAR_TOKEN` = le jeton, **Sécurisées cochée** → **Ajouter**. La valeur devient illisible, y compris pour vous.

**3. La clé Cosign (exercice 2, c et d) : aucun secret à taper.**

1. Terminal `lab`, en `ubuntu` (hors de la session tmux du runner) : `sudo -iu bbrunner`, puis `install -d -m 700 ~/.cosign && cd ~/.cosign`.
2. `(umask 077; openssl rand -base64 32 > mot-de-passe)` puis `COSIGN_PASSWORD="$(cat mot-de-passe)" cosign generate-key-pair`, `exit`. Le mot de passe est tiré au hasard : personne ne le voit ni ne le tape.
3. Rien à saisir dans Bitbucket : le runner tourne sur `lab` et lit le fichier au step 6. À dire : « le secret ne quitte jamais la machine qui s'en sert ; avec un runner hébergé chez Bitbucket, il faudrait une variable *Secured* ». C'est la même idée que le jeton SonarQube rangé une fois dans Jenkins à l'atelier 07 de la formation DevOps.
4. La clé publique, elle, se copie sans risque : `sudo cat /home/bbrunner/.cosign/cosign.pub > ~/campus-portal/cosign.pub`.

Contrôle final : la page **Repository variables** montre `SONAR_HOST_URL` en clair et `SONAR_TOKEN` masqué (cadenas fermé) ; `sudo ls -l /home/bbrunner/.cosign` montre `cosign.key` et `mot-de-passe` en `-rw-------`.

### Grille du livrable (16 critères)

14 ou plus avec preuves : acquis. 11 à 13 : en cours. Moins de 11 : à reprendre.

### Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| runner OFFLINE | Java absent ou trop ancien, fenêtre Bitbucket fermée | `java -version` ; recréer le runner |
| runner UNREGISTERED | `./start.sh …` jamais lancé sur `lab`, ou lancé hors de la session `bbrunner` (ex. dans PowerShell sur le PC) | `whoami` doit répondre `bbrunner` ; relancer la ligne `./start.sh …` |
| `permission denied` socket Docker | runner démarré avant l'ajout au groupe | redémarrer le runner dans une nouvelle session `bbrunner` |
| step 6 `Unauthorized` | jeton expiré (8 h) | relancer `preparer-atelier.sh` |
| step 5 `401 Unauthorized` | `SONAR_TOKEN` absente, mal copiée ou expirée | recréer le jeton et la variable |
| `SONAR_HOST_URL` masquée dans les journaux | variable laissée en *Sécurisées* (coché par défaut) | la supprimer et la recréer décochée |
| push sur `main` accepté | restriction de branche non enregistrée | refaire l'étape 1 de l'exercice 4 |
| `trivy config` ou step 3 rouge sur `KSV-0014`/`KSV-0118` après correction | `ECHEANCE` non remplacé, ou date mal écrite dans `.trivyignore` | format `exp:AAAA-MM-JJ`, date future (`date -d "+30 days" +%F`) |
| `userdel: user bbrunner is currently used by process` (nettoyage) | le runner n'est pas encore arrêté | relancer `sudo pkill -u bbrunner`, attendre 2 s, relancer `userdel` |
