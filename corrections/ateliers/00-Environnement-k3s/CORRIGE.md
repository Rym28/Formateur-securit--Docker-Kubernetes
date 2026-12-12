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
| Exercice 1 (CloudShell, adresse du PC, lancement) | 5 min |
| Installation automatique | ~3 min (mesuré) |
| Exercice 2 (vérification, connexion depuis le PC) | 7 min |
| Exercice 3 (Campus, tunnel, suppression) | 5 min |

En cas de retard, faites l'exercice 3 en démonstration : l'Atelier 02 redéploie le Campus. La vérification (`verifier-lab.sh`), elle, ne se saute pas.

## Réponses

1. **Services joignables si les NodePorts étaient ouverts** : le frontend (30080) et **PostgreSQL (30432)**, avec un mot de passe faible. Le backend est en ClusterIP, mais reste joignable indirectement : le Nginx du frontend relaie `/api/` et `/actuator/`.
2. **Accès aux interfaces d'administration** (dans l'entreprise) : question ouverte. Bonnes réponses : VPN, bastion ou tunnel SSH, proxy avec authentification forte. À relever : tout port d'administration ouvert « temporairement ». Réutilisable à l'Atelier 14.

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
| `Connection timed out` depuis le PC ou CloudShell | l'adresse IP a changé | relancer `lancer-lab.sh` (`--ip-pc <adresse>`) ; en secours, `--ssh-ouvert` |
| k3s lent ou instable | mémoire juste (`t3.large`), ou crédits CPU épuisés | désinstaller Loki, Falco ou Gatekeeper restés en place ; hors Learner Lab, `--type t3.xlarge` |

## À dire

- Le groupe `docker` et le kubeconfig administrateur sont des facilités de lab : demandez aux stagiaires de les noter, ils les retrouveront dans leur analyse de risques.
- `curl … | sh` (installation de k3s) est pratique mais exécute en root un script distant. En production : télécharger, relire, vérifier la somme de contrôle du binaire.
