# Corrigé — Atelier 12 : chaîne de contrôle Bitbucket Pipelines (confidentiel)

Fil rouge du module 4 · 75 min · Livrables : `bitbucket-pipelines.yml`, `~/livrables/CHAINE-CONTROLE.md`

## 1. Avant la session (formatrice)

| À faire | Pourquoi |
| :--- | :--- |
| Demander aux stagiaires, la veille, un compte Bitbucket gratuit et un workspace | la validation par e-mail prend 5 min ; non comptée dans les 75 min |
| **Dérouler l'atelier une fois en entier la veille**, surtout le step 4 | la base de failles change chaque jour : une image verte le 11/12/2026 peut être rouge ensuite |
| Vérifier les libellés de l'interface Bitbucket (Runners, Branch restrictions, Deployments) | ils évoluent ; ils n'ont pas été vérifiés dans un compte réel |
| Vérifier la version de Java exigée par la fenêtre « Add runner » | la documentation d'Atlassian demande OpenJDK **25** pour les runners actuels (11 pour ceux d'avant la V6) ; le script installe 25, et 21 en repli |

### Ce qui a été testé, et ce qui ne l'a pas été (11/12/2026)

| Testé | Résultat |
| :--- | :--- |
| `trivy config` 0.58.1 sur le Campus de départ | code 1 : `AVD-DS-0002` ×2, `AVD-KSV-0014` ×3, `AVD-KSV-0118` ×6 |
| Même commande après correction, avec `.trivyignore` ; date dépassée | code 0 ; l'exception périmée bloque de nouveau (vérifié avec Trivy 0.76) |
| hadolint v2.12.0, avant et après | code 0 dans les deux cas (c'est la question 1) |
| Correctif `spring-boot-4.2.patch` | s'applique, compile, les 2 tests d'intégration passent, l'application démarre avec PostgreSQL 16 et répond sur `/api/dashboard` |
| `trivy image` 0.58.1 sur l'image corrigée | **0 HIGH, 0 CRITICAL** |
| Role du déployeur sur k3s v1.32.3 (conteneur jetable) | droits attendus ; `set image`, `rollout status` et `rollout undo` réussis ; image tirée **par digest** du registre HTTP `127.0.0.1:5000` |

**Non testé :** l'exécution réelle dans Bitbucket (dépôt, runner, artifacts, clic de déploiement, restrictions de branche), le script de préparation de bout en bout sur la VM (seulement `bash -n`), gitleaks (aucun secret attendu dans le Campus : le mot de passe de `values.yaml` a une entropie juste sous le seuil ; à confirmer), l'annexe GitHub Actions, et le minutage.

### Pourquoi Spring Boot 4.2.0, et pas une exception

Image de départ : une cinquantaine de failles HIGH/CRITICAL corrigeables. Options comparées :

| Option | Failles restantes | Décision |
| :--- | :--- | :--- |
| Monter seulement PostgreSQL (atelier 05) | presque toutes | insuffisant |
| Spring Boot 3.5.16 | 14 dans les bibliothèques Java ; Tomcat, Jackson et PostgreSQL se surchargent, mais pas 2 CRITICAL de `spring-webmvc`, corrigées seulement en 7.0.9 (génération 4.x) | exception sur deux CRITICAL : mauvais exemple |
| **Spring Boot 4.2.0** et `apt-get upgrade` | **0** | retenue ; le code est fourni en correctif, car migrer n'est pas l'objet de l'atelier |
| Même chose sur base Alpine et `apk upgrade` | 3 HIGH dans `sqlite-libs`, correctif pas encore dans le dépôt Alpine stable | écartée ce jour-là ; l'image Alpine reste préférable en taille |

## 2. Solutions

* `solution/bitbucket-pipelines.yml` : le pipeline complet.
* `solution/backend.Dockerfile`, `solution/frontend.Dockerfile` : à copier sous `backend/Dockerfile` et `frontend/Dockerfile`.
* `solution/trivyignore.txt` : à copier sous `.trivyignore`, **dates à actualiser**.

Trous du squelette : `depth: full` ; `self.hosted` et `linux.shell` ; `--exit-code 1` (gitleaks) ; `--severity HIGH,CRITICAL --exit-code 1` (configurations) ; la même chose avec `--ignore-unfixed` (image) ; `cyclonedx` ; `sbom-backend.cdx.json` ; `image-digest.txt` ; `production` ; `manual` ; `deployment/campus-backend backend="$REF"` ; `rollout status deployment/campus-backend --timeout=180s` ; bloc `main`.

Un pipeline correct mais différent est accepté si les 14 critères sont remplis.

## 3. Réponses attendues

**Exercice 1**

1. Le step s'exécute et **affiche le jeton** dans le journal. Toute personne qui peut écrire sur une branche peut exécuter du code sur le runner et lire le kubeconfig. Le droit d'écriture sur le dépôt vaut donc accès au déploiement : liste courte, double authentification, runner séparé pour `main`, jeton dans une variable d'environnement de déploiement. (En plan gratuit, cette dernière mesure ralentit l'attaquant sans l'arrêter : il peut écrire un step `deployment: production` sur sa branche.)
2. `docker run --rm -it -v /:/hote alpine:3.22 chroot /hote` : root sur `lab`, donc lecture de `/etc/rancher/k3s/k3s.yaml` et du compte `ubuntu`. La séparation protège des erreurs, pas d'un attaquant. D'où la VM dédiée.
3. Changer le modèle de pod de `campus-backend` (`patch`), pendant 8 h au plus. Ce n'est pas anodin : il peut y mettre **n'importe quelle image**, la rendre privilégiée, monter le Secret `campus-postgres-secret` du même namespace ou un `hostPath`. Le RBAC ne suffit donc pas : PSA (07) et Gatekeeper (08) ferment cette porte. *Faites dire cette nuance : `get secrets` est refusé, mais un pod peut monter le Secret.* Depuis l'extérieur, le jeton est inutilisable tant que l'API n'est pas exposée.

**Exercice 2**

1. Une image refusée ne doit jamais être disponible dans le registre : sinon quelqu'un la déploiera.
2. Le remplacement de l'image derrière un tag (tag mobile, registre compromis). L'empreinte est calculée sur le contenu.
3. Trivy afficherait les failles, renverrait 0, et l'image serait publiée : un contrôle décoratif.

**Exercice 3**

1. `trivy config` (`DS-0002`). hadolint ne signale que `USER root` écrit explicitement (DL3002), pas l'absence de `USER`. Deux outils aux règles différentes se complètent ; un step vert signifie « rien trouvé », pas « sûr ».
2. Toutes les erreurs sont connues en un passage : un seul commit de correction au lieu de plusieurs allers-retours.
3. Des bibliothèques Java (Tomcat, Spring, Jackson, PostgreSQL). Changer l'image de base n'aurait presque rien corrigé.

**Exercice 4**

1. Aucun : la chaîne ne voit que ce qui passe par elle. Gatekeeper (registre autorisé) ou la vérification de signature refuseraient ; l'audit log (11) garderait la trace.
2. Personne, sans scan planifié (*Schedules*) ou scan du registre et du cluster (atelier 13).

## 4. Éléments attendus du livrable

| Partie | Attendu |
| :--- | :--- |
| 1. Schéma | quatre contrôles → registre (digest) → approbation → production ; admission et runtime notés « **pas en place** dans cet atelier » |
| 2. Contrôles | outils et versions (gitleaks 8.30.1, hadolint 2.12.0, Trivy 0.58.1) ; seuils ; le SBOM n'est **pas** bloquant ; preuve : pipeline #1 |
| 3. Exceptions | les deux `AVD-KSV`, avec responsable et échéance |
| 4. Secrets | jeton : `/home/bbrunner/.kube`, 8 h ; OAuth du runner : ligne de commande et configuration du runner, à révoquer en supprimant le runner ; clé SSH : `~/.ssh/bitbucket` de `ubuntu` |
| 5. Runner | dans le lab : utilisateur dédié, runner de dépôt ; chez eux : VM dédiée, un runner par niveau de confiance, nettoyage |
| 6. Manques | signature et vérification ; PSA et NetworkPolicies ; Gatekeeper ; Falco et audit. À valoriser : registre du lab sans TLS ni mot de passe, frontend non construit par la chaîne, tests Maven non exécutés (`-DskipTests`), pas de scan planifié, *merge checks* non imposés en plan gratuit |

### Barème des 14 critères

| Score | Lecture |
| :---: | :--- |
| 12 à 14 | chaîne complète et prouvée |
| 9 à 11 | acquis ; reprendre les critères manquants dans le plan de l'atelier 14 |
| moins de 9 | revoir avec le stagiaire les critères 4, 5, 9, 10 et 12 (le cœur de l'atelier) |

Les critères 1 à 12 sont acquis si le pipeline #3 est vert et déployé ; 13 et 14 se jugent sur la qualité de la rédaction.

## 5. Animation et pièges

| Moment | Repère | Si vous êtes en retard |
| :--- | :---: | :--- |
| Étape 0 | 0:05 | lancez le script pendant la fin du déjeuner |
| Exercice 1 | 0:22 | faites l'étape 2 (runner) en démonstration commune |
| Exercice 2 | 0:37 | après 12 min, donnez la partie `main` |
| Exercice 3 | 0:57 | donnez les deux Dockerfiles |
| Exercice 4 | 1:09 | sautez l'étape 1 (restriction) plutôt que le déploiement |
| Exercice 5 | 1:15 | parties 5 à 7 à reprendre à l'atelier 14 |

* **Deux stagiaires, deux dépôts** : chacun son runner ; ne partagez pas un runner de workspace.
* **Pipeline en attente** : runner arrêté, étiquettes fausses, ou `bbrunner` sorti de tmux.
* **`permission denied … docker.sock`** : runner démarré avant l'ajout au groupe `docker`.
* **`no such image` au step 5** : l'image est construite au step 4 sur le même hôte. Avec plusieurs runners, il faudrait la transmettre (`docker save` en artifact).
* **Faille Ubuntu qui persiste** : la couche `apt-get upgrade` vient du cache. `docker build --no-cache backend/`, puis *Rerun*. Chez eux : construction planifiée sans cache chaque semaine.
* **`git push` direct accepté** : la règle vise une autre branche, ou l'utilisateur est dans *Write access*.
* **Pas de pipeline à la demande pour une PR** : c'est voulu, la branche `dev` est déjà contrôlée. N'ajoutez pas de section `pull-requests` sur un runner auto-hébergé sans avoir décidé qui peut en ouvrir.
* **Alerte (facultatif)** : exemple d'`after-script` à fournir si on vous le demande :

```yaml
        after-script:
          - >-
            if [ "$BITBUCKET_EXIT_CODE" != "0" ]; then
            curl -fsS -H 'Content-Type: application/json'
            -d "{\"content\":\"Pipeline $BITBUCKET_BUILD_NUMBER en echec sur $BITBUCKET_BRANCH\"}"
            "$WEBHOOK_URL"; fi
```
