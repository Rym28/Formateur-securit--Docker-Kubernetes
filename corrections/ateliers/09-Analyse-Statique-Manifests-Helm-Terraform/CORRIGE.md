# Corrigé — Atelier 09 : Analyse statique : manifests, Helm, Terraform

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (80 min)

Étape 0 : 2 · Ex. 1 : 17 · Ex. 2 : 15 · Ex. 3 : 16 · Ex. 4 : 10 · Ex. 5 (premier pipeline Bitbucket) : 20.

## Trous à compléter

Pipeline complet dans `solutions/`.

| Exercice | Attendu |
| :--- | :--- |
| 1 | `trivy config -q --severity HIGH,CRITICAL --exit-code 1 campus-depart.yaml > /dev/null` |
| 2 | `helm template campus ./campus-chart -n campus > rendu.yaml` |
| 5 | `bitbucket-pipelines.yml` : `--exit-code 1` (deux fois), `--severity HIGH,CRITICAL`, dossier `terraform/` |

Vérifié sur la machine de lab (trivy 0.76.2, aussi dans l'image `aquasec/trivy:0.76.2`) : `manifests/` rend 0 ; `terraform/` d'origine rend 1 avec `Failures: 10 (HIGH: 9, CRITICAL: 1)` ; `terraform-corrige/` rend 0.

Erreurs fréquentes : `--exit-code 0` (pipeline vert dès le premier push : la barrière ne bloque rien) ; `terraform` oublié en dernier argument (Trivy scanne alors tout le dépôt).

## Exercice 5 : premier pipeline Bitbucket (20 min)

* Runner **cloud** de Bitbucket (aucune installation) : 50 minutes de build gratuites par mois et par workspace, largement assez.
* Pipeline #1 rouge sur `terraform/` (10 failures), pipeline #2 vert après `cp terraform-corrige/*.tf terraform/`.
* Réponses : 1. le **code de retour** (`--exit-code 1`), pas le rapport ; 2. corriger le chart (`securityContext`) ou exception datée dans `.trivyignore` : c'est le débat de l'atelier 13 ; 3. non : un `kubectl apply` manuel ne passe pas par Git. Gatekeeper (atelier 08) l'arrête à l'admission.

## Valeurs mesurées

* kubesec : backend de départ `0`, backend durci `14`.
* Checkov sur le départ : `Passed checks: 219, Failed checks: 57` ; `CKV_K8S_23` apparaît 3 fois (un par Deployment).
* Trivy : départ et rendu du chart `Failures: 9 (HIGH: 9, CRITICAL: 0)` ; Terraform d'origine `Failures: 10 (HIGH: 9, CRITICAL: 1)` (le CRITICAL est `AWS-0104`) ; Terraform corrigé : code retour `0`.
* Barrières : départ `1`, backend durci `0`, Terraform corrigé `0`.

## Réponses

**Exercice 1**
1. Pas grave en soi (tag versionné et registre maîtrisé) ; le digest rend le déploiement reproductible. Le pipeline (atelier 13) déploie par digest.
2. Trivy : seuils par gravité et `--exit-code` ; Checkov : règles choisies avec `--check` ; kubesec : note minimale.

**Exercice 2**
1. Changer le mot de passe (il est compromis), le retirer du chart, puis éventuellement nettoyer l'historique Git.
2. `--set database.credentials.password=$DB_PASSWORD` depuis une variable *Secured*, ou un Secret existant référencé par le chart.

**Exercice 3**
1. Dans le fichier d'origine : 22/6443/10250 ouverts depuis Internet, disque non chiffré, bucket des sauvegardes public. Sur leurs serveurs : vérifier les groupes de sécurité / pare-feu, le chiffrement des volumes, les droits sur les sauvegardes (et l'accès des pods à `169.254.169.254`).
2. Ils masquent tout le dépôt ou tous les contrôles, y compris les **prochains** problèmes, sans raison écrite à l'endroit concerné.

**Exercice 4**
1. Non. L'admission (Gatekeeper, PSA) arrête ce qui arrive par `kubectl`.

## Rattachement aux labs du module 4

Lab 01 (kubesec, Checkov, barrière CI) → exercices 1 et 4 ; Lab 02 (Terraform) → exercice 3 (tfsec remplacé par `trivy config`, qui en reprend les règles).

## Exercice 4 : SonarQube (usine partagée)

**À préparer (formatrice) :** usine-ci démarrée et session Learner Lab active toute la journée ; un compte SonarQube par stagiaire (identifiant = prénom en minuscules), mot de passe remis en message privé, comme dans la formation DevOps. Droit « Execute Analysis » et « Create Projects » pour le groupe des stagiaires.

1. Mesuré le 12/12/2026 (SonarQube 26.10, compte `testeur`) : 33 problèmes (Security 20, Maintainability 25, Reliability 13 ; 2 BLOCKER, 1 HIGH), 0 hotspot. **Communs** avec Trivy/Checkov : ressources (limites, réservations) absentes, jeton de compte de service monté (S6865), SSH ouvert à `0.0.0.0/0` (S6321), accès public au bucket. **SonarQube seul** : bucket sans HTTPS obligatoire (S6249), journalisation désactivée (S6258), et 3 problèmes restants sur `terraform-corrige/` que Trivy accepte. **Trivy/Checkov seuls** : conteneur en root, `allowPrivilegeEscalation`, capabilities. Conclusion : aucun outil n'est exhaustif, on en combine deux.
2. Historique et tendance (le « code nouveau »), tableau de bord pour l'équipe, *Quality Gate* qui bloque une fusion ou un pipeline, analyse du code applicatif en plus de l'IaC.

| Panne | Cause | Remède |
| :--- | :--- | :--- |
| `Not authorized` / 401 | jeton mal collé, ou expiré | refaire `read -rs SONAR_TOKEN` puis `export SONAR_TOKEN` |
| `502` ou délai dépassé | usine-ci arrêtée (session Learner Lab de la formatrice terminée) | relancer la session et l'usine (5 min) |
| projet créé mais 0 problème IaC | dossier lancé hors de `~/atelier09` | relancer depuis `~/atelier09` |
