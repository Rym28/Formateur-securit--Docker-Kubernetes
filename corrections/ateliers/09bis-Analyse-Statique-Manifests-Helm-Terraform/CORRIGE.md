# Corrigé — Atelier 09bis : Analyse statique : manifests, Helm, Terraform (version mission)

> Confidentiel formateur. Énoncé complet, trous remplis : `ENONCE-CORRIGE.md`. Fichiers complets : `solutions/`.

**Timing (70 min, version mission : environ 5 minutes de plus que l'atelier 09)** : Étape 0 : 2 · Ex. 1 : 14 · Ex. 2 : 12 · Ex. 3 : 14 · Ex. 4 : 10 · Ex. 5 (pipeline de l'infrastructure) : 13.


## Version mission : réponses attendues aux parties nouvelles

| Exercice | Ce que le stagiaire doit trouver | Réponse attendue |
| :--- | :--- | :--- |
| 1 a) prédiction | note kubesec du backend, règle Checkov | `0` ; les conteneurs root (`CKV_K8S_23`) |
| 1 b) mission | les deux commandes | `grep -B 4 -A 3 "allowPrivilegeEscalation" manifests/campus-backend-durci.yaml` ; `kubesec scan manifests/campus-backend-durci.yaml \| jq -c '.[] \| {object, score}' \| grep Deployment` → `"score":14` |
| 2 b) prédiction | Trivy trouve-t-il le mot de passe ? | **non** : il repère les clés au format connu (AWS, GitHub…), pas un mot de passe ordinaire |
| 2 b) enquête | la commande | `grep -n -i "password" ./campus-chart/values.yaml` → `password: campus_secure_password` |
| 3 b) prédiction | code de retour | `0` : la seule règle restante est couverte par une exception justifiée et datée |

> *À dire (enquête 2 b) :* « Le scanner n'a rien vu, et pourtant le mot de passe est là. Un outil ne remplace pas un regard humain. »

---

## Exercice 1 : Scanner les manifests

### Corrigé étape par étape

#### a) Comparer trois scanners sur le Campus de départ : une note, des règles, des gravités.

```bash
kubesec scan campus-depart.yaml | jq -c '.[] | {object, score}' | grep Deployment
checkov -f campus-depart.yaml --framework kubernetes --compact --quiet > checkov.txt
grep "Passed checks" checkov.txt
grep "CKV_K8S_23" checkov.txt
trivy config -q --severity HIGH,CRITICAL campus-depart.yaml | grep "^Failures"
```

#### b) Vérifier qu'un manifest durci obtient une meilleure note.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### c) Transformer un scan en barrière : seul son code de retour compte (`0` = le pipeline passe, autre chose = il s'arrête). Le rapport est jeté (`> /dev/null`).

```bash
trivy config -q --severity HIGH,CRITICAL --exit-code 1 campus-depart.yaml > /dev/null
echo $?
trivy config -q --severity HIGH,CRITICAL --exit-code 1 manifests/campus-backend-durci.yaml > /dev/null
echo $?
```

Trous complétés : `trivy config -q --severity HIGH,CRITICAL --exit-code 1 campus-depart.yaml > /dev/null`

Résultat : `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `drop: ["ALL"]`…, puis `"score":14` (le départ avait `0`) ; `1` pour le départ (refusé), puis `0` pour le backend durci (accepté).

Réponses :
1. Pas grave en soi (tag versionné, registre maîtrisé) ; le digest rend le déploiement reproductible. Le pipeline de l'atelier 13 déploie par digest.
   > *À dire :* « Un tag est une étiquette qu'on peut recoller ailleurs ; le digest est l'empreinte digitale de l'image. En production, on veut l'empreinte. »
2. Trivy : seuils par gravité et `--exit-code` ; Checkov : règles choisies avec `--check` ; kubesec : note minimale.
   > *À dire :* « Le bon outil de barrière, c'est celui dont on règle le seuil et qui rend un code d'erreur clair. »

---

## Exercice 2 : Analyser le chart Helm

### Corrigé étape par étape

#### a) Scanner le rendu du chart, c'est-à-dire ce qui sera vraiment déployé.

```bash
helm template campus ./campus-chart -n campus > rendu.yaml
grep -c "^kind:" rendu.yaml
trivy config -q --severity HIGH,CRITICAL rendu.yaml | grep "^Failures"
```

Trous complétés : `helm template campus ./campus-chart -n campus > rendu.yaml`

#### b) Prouver que « aucune alerte » ne veut pas dire « aucun problème » : chercher un secret dans le chart.

```bash
trivy fs -q --scanners secret ./campus-chart
```

Résultat : `9` objets, puis `Failures: 9 (HIGH: 9, CRITICAL: 0)` ; Trivy n'affiche **rien**, mais `grep` trouve `password: campus_secure_password`. Les scanners repèrent les clés au format connu (AWS, GitHub…), pas un mot de passe ordinaire.

Réponses :
1. Changer le mot de passe (il est compromis), le retirer du chart, puis éventuellement nettoyer l'historique Git.
   > *À dire :* « D'abord changer la serrure, ensuite effacer la copie de la clé. Dans cet ordre. »
2. `--set database.credentials.password=$DB_PASSWORD` depuis une variable *Secured*, ou un Secret existant référencé par le chart.
   > *À dire :* « Le mot de passe arrive au dernier moment, depuis un coffre, et n'est jamais écrit dans Git. »

---

## Exercice 3 : Lire et corriger le Terraform de l'hébergement

### Corrigé étape par étape

#### a) Repérer à la lecture, avant tout scan, ce qui choque dans le Terraform : ports ouverts, disques non chiffrés, accès publics. Quatre blocs : le pare-feu, le rôle IAM, la machine, le bucket des sauvegardes.

```bash
less -N terraform/main.tf
trivy config -q --severity HIGH,CRITICAL terraform/ | grep "^Failures"
trivy config -q --severity HIGH,CRITICAL terraform/ | grep "^AWS"
```

#### b) Comparer le Terraform corrigé avec l'original, puis le faire passer par la barrière.

```bash
diff terraform/main.tf terraform-corrige/main.tf
cat terraform-corrige/complements.tf
trivy config -q --severity HIGH,CRITICAL --exit-code 1 terraform-corrige/ > /dev/null
echo $?
```

Résultat : `Failures: 10 (HIGH: 9, CRITICAL: 1)`, puis la liste des règles, dont `AWS-0104` (sortie vers Internet) ; `0` : la version corrigée passe la barrière.

Réponses :
1. Fichier d'origine : 22/6443/10250 ouverts à Internet, disque non chiffré, sauvegardes publiques. Chez eux : vérifier pare-feu, chiffrement des volumes, droits sur les sauvegardes.
   > *À dire :* « Ce Terraform reproduit trois erreurs classiques. La vraie question : sont-elles chez vous, même sans Terraform ? »
2. Ils masquent tout le dépôt ou tous les contrôles, y compris les **prochains** problèmes, sans raison écrite à l'endroit concerné.
   > *À dire :* « Une exception doit viser une règle, à un endroit, avec une raison et une date. Sinon, c'est éteindre l'alarme de toute la maison. »

---

## Exercice 4 : Comparer avec SonarQube

### Corrigé étape par étape

#### a) Obtenir votre jeton SonarQube personnel, dans le navigateur de votre PC.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### b) Envoyer le dossier (manifests, chart, Terraform) à SonarQube, sans jamais afficher le jeton.

```bash
read -rs SONAR_TOKEN
export SONAR_TOKEN
cat analyse-sonar.sh
bash analyse-sonar.sh <prenom>
```

#### c) Comparer, dans le navigateur, ce que SonarQube a trouvé avec Checkov et Trivy.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

Résultat : `ANALYSIS SUCCESSFUL`, puis `EXECUTION SUCCESS` et l'adresse de votre tableau de bord.

Réponses :
1. Ouverte : chaque outil voit des choses que l'autre ne voit pas (ex. root non vu par SonarQube). Conclusion : combiner les outils.
   > *À dire :* « Aucun scanner ne voit tout : on en combine deux ou trois, chacun sur son terrain. »
2. L'historique, le suivi des problèmes dans le temps et une **Quality Gate** partagée par toute l'équipe.
   > *À dire :* « Un scan à la main, c'est une photo ; un serveur partagé, c'est un film : on voit si ça s'améliore ou si ça dérive. »

---

## Exercice 5 : Un pipeline pour l'infrastructure : les scans deviennent une barrière

### Corrigé étape par étape

#### a) Préparer un dépôt Bitbucket avec Pipelines activé.

Rien à compléter : l'étape se fait dans le navigateur ou se lit dans l'énoncé.

#### b) Vérifier que la clé SSH de l'Atelier 05 ouvre bien Bitbucket.

```bash
ssh -T git@ssh.bitbucket.org
```

#### c) Préparer le dépôt : le manifest durci, le Terraform d'origine, et le pipeline à compléter. Remplacez `<prenom>`.

Fichier complet (`solutions/bitbucket-pipelines.yml`) :

```yaml
# Atelier 09 : votre premier pipeline.
# Il tourne sur les machines de Bitbucket (runner « cloud »), dans un conteneur Trivy :
# rien à installer, et aucun accès à votre cluster.
image: aquasec/trivy:0.76.2      # la même version que sur lab : mêmes règles, mêmes résultats

pipelines:
  default:                       # à chaque push, sur toutes les branches
    - step:
        name: "Analyse statique (trivy config)"
        script:
          # Manifests Kubernetes : un problème HIGH ou CRITICAL = code de retour 1 = step rouge
          - trivy config --severity HIGH,CRITICAL --exit-code 1 manifests/
          # Terraform de l'hébergement : même seuil
          - trivy config --severity HIGH,CRITICAL --exit-code 1 terraform/
```

Trous complétés : `- trivy config --severity HIGH,CRITICAL --exit-code 1 manifests/` ; `- trivy config --severity HIGH,CRITICAL --exit-code 1 terraform/`

```bash
mkdir ~/campus-iac
cd ~/campus-iac
cp -r ~/atelier09/manifests ~/atelier09/terraform .
cp ~/atelier09/bitbucket-pipelines.yml .
```

```bash
grep -n "trivy config --" bitbucket-pipelines.yml
grep -c '???' bitbucket-pipelines.yml
git init -b main
git config user.name "<prenom>"
git config user.email "<prenom>@example.com"
git add .
git commit -m "Analyse statique : manifests et Terraform"
```

#### d) Pousser le dépôt : le pipeline démarre seul. Remplacez `<espace>` par le nom de votre workspace.

```bash
git remote add origin git@ssh.bitbucket.org:<espace>/campus-iac.git
git push -u origin main
```

#### e) Corriger le Terraform (version de l'exercice 3), pousser, et voir le pipeline passer au vert.

```bash
cp ~/atelier09/terraform-corrige/*.tf terraform/
git status --short
git add terraform/
git commit -m "fix: Terraform corrige, une exception justifiee et datee"
git push
```

Résultat : dans **Pipelines**, le **#2** est **vert**. Son journal montre les deux commandes terminées sans échec.

Réponses :
1. Le **code de retour** (`--exit-code 1`), pas le rapport.
   > *À dire :* « Le pipeline ne lit pas les rapports, il lit un seul chiffre : 0 ou pas 0. C'est ce chiffre qui fait la barrière. »
2. Corriger le chart (`securityContext`) ou écrire une exception datée dans `.trivyignore` : débat repris à l'atelier 13.
   > *À dire :* « Corriger quand on peut, accepter par écrit et pour une durée limitée quand on ne peut pas, jamais désactiver. »
3. Non : un `kubectl apply` manuel ne passe pas par Git. L'admission (Gatekeeper, PSA, atelier 08) l'arrête.
   > *À dire :* « Le pipeline garde une porte ; kubectl en est une autre. Il faut un garde aux deux. »

---

## Pièges fréquents

* `--exit-code 0` (pipeline vert dès le premier push : la barrière ne bloque rien) ; `terraform` oublié en dernier argument (Trivy scanne alors tout le dépôt).

---

## Pour le formateur

### Exercice 5 : pipeline de l'infrastructure (10 min)

* Compte et clé SSH créés à l'atelier 05 (exercice 3) : ici, seulement un nouveau dépôt `campus-iac`. Runner **cloud** : 2 pipelines d'environ 1 minute.
* Pipeline #1 rouge sur `terraform/` (10 failures), pipeline #2 vert après `cp terraform-corrige/*.tf terraform/`.
* Réponses : 1. le **code de retour** (`--exit-code 1`), pas le rapport ; 2. corriger le chart (`securityContext`) ou exception datée dans `.trivyignore` : c'est le débat de l'atelier 13 ; 3. non : un `kubectl apply` manuel ne passe pas par Git. Gatekeeper (atelier 08) l'arrête à l'admission.

### Valeurs mesurées

* kubesec : backend de départ `0`, backend durci `14`.
* Checkov sur le départ : `Passed checks: 219, Failed checks: 57` ; `CKV_K8S_23` apparaît 3 fois (un par Deployment).
* Trivy : départ et rendu du chart `Failures: 9 (HIGH: 9, CRITICAL: 0)` ; Terraform d'origine `Failures: 10 (HIGH: 9, CRITICAL: 1)` (le CRITICAL est `AWS-0104`) ; Terraform corrigé : code retour `0`.
* Barrières : départ `1`, backend durci `0`, Terraform corrigé `0`.

### Rattachement aux labs du module 4

Lab 01 (kubesec, Checkov, barrière CI) → exercices 1 et 4 ; Lab 02 (Terraform) → exercice 3 (tfsec remplacé par `trivy config`, qui en reprend les règles).

### Exercice 4 : SonarQube (usine partagée)

**À préparer (formatrice) :** usine-ci démarrée et session Learner Lab active toute la journée ; un compte SonarQube par stagiaire (identifiant = prénom en minuscules), mot de passe remis en message privé, comme dans la formation DevOps. Droit « Execute Analysis » et « Create Projects » pour le groupe des stagiaires.

1. Mesuré le 12/12/2026 (SonarQube 26.10, compte `testeur`) : 33 problèmes (Security 20, Maintainability 25, Reliability 13 ; 2 BLOCKER, 1 HIGH), 0 hotspot. **Communs** avec Trivy/Checkov : ressources (limites, réservations) absentes, jeton de compte de service monté (S6865), SSH ouvert à `0.0.0.0/0` (S6321), accès public au bucket. **SonarQube seul** : bucket sans HTTPS obligatoire (S6249), journalisation désactivée (S6258), et 3 problèmes restants sur `terraform-corrige/` que Trivy accepte. **Trivy/Checkov seuls** : conteneur en root, `allowPrivilegeEscalation`, capabilities. Conclusion : aucun outil n'est exhaustif, on en combine deux.
2. Historique et tendance (le « code nouveau »), tableau de bord pour l'équipe, *Quality Gate* qui bloque une fusion ou un pipeline, analyse du code applicatif en plus de l'IaC.

| Panne | Cause | Remède |
| :--- | :--- | :--- |
| `Not authorized` / 401 | jeton mal collé, ou expiré | refaire `read -rs SONAR_TOKEN` puis `export SONAR_TOKEN` |
| `502` ou délai dépassé | usine-ci arrêtée (session Learner Lab de la formatrice terminée) | relancer la session et l'usine (5 min) |
| projet créé mais 0 problème IaC | dossier lancé hors de `~/atelier09` | relancer depuis `~/atelier09` |
