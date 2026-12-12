# Corrigé — Atelier 13 : DevSecOps, chaîne de contrôle avec Bitbucket Pipelines

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (110 min, coupé par le déjeuner)

Matin (55 min) : Étape 0 : 5 · Ex. 1 dépôt, runner, droits : 15 (compte Bitbucket et clé SSH créés à l'atelier 09) · Ex. 2 secrets SonarQube et Cosign : 10 · Ex. 3 pipeline à compléter, #1 (rouge) : 25.
Après-midi (55 min) : Ex. 4 corrections et pipeline #2 (vert) : 25 · Ex. 5 `main`, production signée, image pirate, livrable : 30. Le livrable se remplit pendant les attentes de pipeline.

## Trous à compléter

Pipeline complet dans `solutions/`.

| Exercice | Attendu |
| :--- | :--- |
| 3 | `bitbucket-pipelines.yml` : step 3 `--exit-code 1` ; step 5 `-Dsonar.qualitygate.wait=true` ; step 6 `cosign sign` ; step 7 `cosign verify` et `trigger: manual` |
| 5 | `docker images --digests 127.0.0.1:5000/campus/backend` |

## Vérifié sur la machine de lab (12/12/2026)

* `preparer-atelier.sh` : cosign v2.4.1 installé, somme SHA-256 contrôlée (`cosign-linux-amd64: OK`).
* `cosign generate-key-pair` (mot de passe par `COSIGN_PASSWORD`) : `cosign.key` en 600, `cosign.pub` en 644.
* `cosign sign --yes --tlog-upload=false --key …` sur `127.0.0.1:5000/campus/backend@sha256:…` : `Pushing signature to: 127.0.0.1:5000/campus/backend`.
* `cosign verify --key cosign.pub --insecure-ignore-tlog=true` : validé ; sur une image non signée (`:pirate`) : `Error: no signatures found`, code de retour 10.
* Step 5 : compilation Maven (19 fichiers) puis `sonar-maven-plugin:5.9.0.7382` ; sans jeton, `HTTP 401 Unauthorized` (comportement attendu). Le verdict de la Quality Gate avec un vrai jeton n'a pas été vu : à rejouer avant la session.

## Avant la session

* Plan gratuit Bitbucket : 50 min de build Atlassian, mais les builds sur runner auto-hébergé ne sont pas décomptés. Les *merge checks* ne bloquent qu'en Premium.
* Tester la création de compte et d'un runner Linux Shell la veille (Java 25 ou 21 selon la version du runner).
* **Vérification en deux étapes obligatoire** sur chaque compte : sans elle, Bitbucket refuse d'activer Pipelines (`account-service.user.2fa-required`, constaté le 12/12/2026).
* **SSH :** l'hôte est `ssh.bitbucket.org` ; `bitbucket.org` refuse désormais les connexions SSH (message « We have moved our SSH host »).
* Rejouer les deux pipelines : une CVE publiée la veille peut rendre le #2 rouge.

## Réponses

**Exercice 1**
1. Le runner exécute la commande : le jeton du déployeur s'affiche dans le journal. Écriture réservée à l'équipe, runner de production séparé, variables d'environnement de déploiement plutôt qu'un fichier sur le runner.
2. Modifier l'image de `campus-backend` (donc exécuter n'importe quel code dans le namespace), pendant 8 heures ; ni Secrets, ni `exec`, ni autre namespace.

**Exercice 2**
1. Il faut **les deux** pour signer : qui vole le runner a la clé chiffrée sans le mot de passe ; qui lit les variables Bitbucket a le mot de passe sans la clé. Rotation indépendante.
2. Non : une clé publique est faite pour être lue. Tous ceux qui vérifient (pipeline, contrôleur d'admission, auditeur) en ont besoin.

**Exercice 3**
1. Le step 3, `trivy config` (règle `DS-0002`) : hadolint n'impose pas `USER`. Combiner des outils complémentaires.
2. Des bibliothèques Java de l'application.
3. SonarQube juge **notre code** (qualité, failles du code source) ; Trivy juge **nos dépendances** et nos configurations. Les failles viennent ici des bibliothèques, pas du code écrit par l'équipe.

**Exercice 5**
1. Aucun : la chaîne ne voit que ce qui passe par elle. Gatekeeper (registres autorisés, digest obligatoire) refuserait l'image.
2. Personne : d'où le pipeline planifié (*Schedules*) chaque nuit et l'audit de l'atelier 14.
3. Oui, `kubectl set image` passerait : la vérification est dans le pipeline, pas dans le cluster. Il faut un contrôleur d'admission qui vérifie les signatures (*policy-controller* de Sigstore, Kyverno `verifyImages`) : hors programme, à citer dans la partie 6 du livrable.

## Grille du livrable (16 critères)

14 ou plus avec preuves : acquis. 11 à 13 : en cours. Moins de 11 : à reprendre.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| runner OFFLINE | Java absent ou trop ancien, fenêtre Bitbucket fermée | `java -version` ; recréer le runner |
| `permission denied` socket Docker | runner démarré avant l'ajout au groupe | redémarrer le runner dans une nouvelle session `bbrunner` |
| step 6 `Unauthorized` | jeton expiré (8 h) | relancer `preparer-atelier.sh` |
| push sur `main` accepté | restriction de branche non enregistrée | refaire l'étape 1 de l'exercice 4 |
| `trivy config` ou step 3 rouge sur `KSV-0014`/`KSV-0118` après correction | `ECHEANCE` non remplacé, ou date mal écrite dans `.trivyignore` | format `exp:AAAA-MM-JJ`, date future (`date -d "+30 days" +%F`) |
| `userdel: user bbrunner is currently used by process` (nettoyage) | le runner n'est pas encore arrêté | relancer `sudo pkill -u bbrunner`, attendre 2 s, relancer `userdel` |
