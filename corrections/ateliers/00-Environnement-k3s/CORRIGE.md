# Corrigé — Atelier 00 : Préparer l'environnement

> Confidentiel formateur.

## Avant la session

- Chaque stagiaire crée **sa** machine dans **son** Learner Lab avec `scripts/lancer-lab.sh` (EC2 Ubuntu 24.04, `t3.large`, 50 Go, port 22 seul, adresse fixe). Si plusieurs partagent un même compte AWS : `--nom <prenom>` crée des machines séparées.
- Publiez les ateliers dans un dépôt Git **public**, puis renseignez `REPO_URL` dans `lancer-lab.sh` et remplacez `<COMPTE>/<DEPOT>` dans l'énoncé (4 commandes). Vérifiez l'adresse brute dans un navigateur. **Ce dépôt stagiaire ne doit contenir ni `corrections/`, ni `Audit/`, ni `archives/`.**
- `t3.large` (8 Go) est la limite habituelle du Learner Lab : surveillez la mémoire à l'atelier 12 (Loki et Falco).
- **Répétez l'installation complète sur une VM neuve**, puis relancez le script une seconde fois : il doit sauter les étapes déjà faites. Contrôlez les versions en tête du script.

## Timing (20 min)

| Moment | Durée |
| :--- | :---: |
| Exercice 1 (CloudShell, lancement) | 5 min |
| Installation automatique | ~3 min (mesuré) |
| Exercice 2 (vérification, connexion depuis le PC) | 7 min |
| Marge (connexions PC difficiles) | 5 min |

Depuis le 12/12/2026, l'atelier 00 ne déploie plus le Campus : `kubectl` n'est vu qu'aux rappels Kubernetes. Le Campus dans le navigateur par tunnel SSH est à la fin de l'atelier 02 (exercice 4 c). La vérification (`verifier-lab.sh`) ne se saute pas.

## Réponses

Pas de question dans cet atelier : la question sur l'accès aux interfaces d'administration est passée à l'atelier 02 (exercice 4, question 3).

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| `Permission denied` sur `docker.sock` | session ouverte avant l'ajout au groupe | `exit`, puis `ssh lab` |
| SSH refuse la clé | droits du `.pem` trop larges sous Windows | commande `icacls` de l'énoncé |
| `Bad configuration option` au début du fichier `config` | fichier enregistré en UTF-8 avec BOM (éditeur) | le réécrire en ASCII ; la commande `Add-Content -Encoding ascii` de l'énoncé n'en ajoute pas |
| `Host lab` collé à la ligne précédente du `config` | fichier existant sans retour à la ligne final | la commande `Add-Content` commence par une ligne vide ; sinon corriger à la main |
| Verrou `dpkg` | mises à jour automatiques au premier démarrage | attendre, relancer |
| `kubectl` sans cluster ou kubeconfig absent | script interrompu avant l'étape 5 | relancer la commande de création (ou `sudo bash ~/formation/ateliers/00-Environnement-k3s/scripts/installer-lab.sh` sur `lab`) |
| `toomanyrequests` | quota Docker Hub, partagé par adresse IP | attendre, ou `docker login` avec un compte personnel |
| Nœud `ip-172-…` en plus de `lab` | nom d'hôte modifié après l'installation de k3s | `kubectl delete node <ancien>` ; le script fixe le nom avant k3s et bloque cloud-init |
| `ssh lab` : `Connection timed out` | `lab` arrêtée (le soir, session du Learner Lab expirée) | `bash ~/lancer-lab.sh` dans CloudShell. Depuis le 12/12/2026, SSH est ouvert à toute adresse avec clé obligatoire (mot de passe et root refusés) : plus d'adresse de PC à déclarer ; `--ssh-restreint` le limite à CloudShell |
| k3s lent ou instable | mémoire juste (`t3.large`), ou crédits CPU épuisés | désinstaller Loki, Falco ou Gatekeeper restés en place ; hors Learner Lab, `--type t3.xlarge` |

## À dire

- Le groupe `docker` et le kubeconfig administrateur sont des facilités de lab : demandez aux stagiaires de les noter, ils les retrouveront dans leur analyse de risques.
- `curl … | sh` (installation de k3s) est pratique mais exécute en root un script distant. En production : télécharger, relire, vérifier la somme de contrôle du binaire.
