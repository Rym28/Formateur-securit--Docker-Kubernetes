# Corrigé — Atelier 13 : Chaîne de contrôle avec Bitbucket Pipelines

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (90 min, coupé par le déjeuner)

Étape 0 : 5 · Ex. 1 dépôt, runner, droits : 25 · Ex. 2 pipeline #1 (rouge) : 15 · Ex. 3 corrections et pipeline #2 (vert) : 20 · Ex. 4 `main`, production et livrable : 25 (après le déjeuner ; le runner continue de tourner dans tmux). Le livrable se remplit pendant les attentes de pipeline (ex. 2 et 3).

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
1. Le step 3, `trivy config` (règle `DS-0002`) : hadolint n'impose pas `USER`. Combiner des outils complémentaires.
2. Des bibliothèques Java de l'application.

**Exercice 4**
1. Aucun : la chaîne ne voit que ce qui passe par elle. Gatekeeper (registres autorisés, digest obligatoire) refuserait l'image.
2. Personne : d'où le pipeline planifié (*Schedules*) chaque nuit et l'audit de l'atelier 14.

## Grille du livrable (14 critères)

12 ou plus avec preuves : acquis. 9 à 11 : en cours. Moins de 9 : à reprendre.

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| runner OFFLINE | Java absent ou trop ancien, fenêtre Bitbucket fermée | `java -version` ; recréer le runner |
| `permission denied` socket Docker | runner démarré avant l'ajout au groupe | redémarrer le runner dans une nouvelle session `bbrunner` |
| step 6 `Unauthorized` | jeton expiré (8 h) | relancer `preparer-atelier.sh` |
| push sur `main` accepté | restriction de branche non enregistrée | refaire l'étape 1 de l'exercice 4 |
| `trivy config` ou step 3 rouge sur `KSV-0014`/`KSV-0118` après correction | `ECHEANCE` non remplacé, ou date mal écrite dans `.trivyignore` | format `exp:AAAA-MM-JJ`, date future (`date -d "+30 days" +%F`) |
| `userdel: user bbrunner is currently used by process` (nettoyage) | le runner n'est pas encore arrêté | relancer `sudo pkill -u bbrunner`, attendre 2 s, relancer `userdel` |
