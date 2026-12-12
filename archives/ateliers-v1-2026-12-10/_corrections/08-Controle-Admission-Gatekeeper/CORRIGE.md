# Corrigé — Atelier 08 : Contrôleurs d'admission avec Gatekeeper

> **CONFIDENTIEL FORMATEUR.** Ne jamais y renvoyer depuis un énoncé. Durée : 45 min.

## Déroulé conseillé

| Temps | Séquence | Ce qui peut casser |
| :---: | :--- | :--- |
| 0-3 | Étape 0 | Backend lent à démarrer : continuer sans attendre |
| 3-13 | Ex. 1 : chaîne d'admission, installation, exemptions | Téléchargement des images : commenter le schéma pendant ce temps |
| 13-20 | Ex. 2 : tag `latest` | Constraint appliquée avant la création du type : `no matches for kind`, relancer |
| 20-31 | Ex. 3 : `dryrun` → `warn` → `deny` | Oublier de revenir en `warn` : l'ex. 4 et le Campus en souffrent |
| 31-41 | Ex. 4 : Constraint des registres | Motifs sans `^` |
| 41-45 | Ex. 5 : tableau, nettoyage | **Vérifier que le nettoyage est fait** : l'atelier 09 en dépend |

Si le temps manque (`DEROULE.md`) : étape 0, ex. 1, ex. 2, puis nettoyage ; montrer la panne de l'ex. 3 en démonstration.

## Exercice 1

1. `Ignore` = **fail-open** : sans réponse en 3 s, la requête passe **sans contrôle** et sans message. Un attaquant qui fait tomber le webhook désactive la politique.
2. Avec `Fail` et un seul nœud, au redémarrage de k3s le webhook n'est pas encore prêt et les créations contrôlées sont refusées tant qu'il ne l'est pas ; l'exemption de `gatekeeper-system` et de `kube-system` évite le blocage complet. `Fail` se discute avec plusieurs répliques sur plusieurs nœuds. Sur un nœud unique : `Ignore` et une alerte.
3. Toute identité `cluster-admin`, donc quiconque a `k3s.yaml`. Gatekeeper ne protège pas d'un administrateur : réduire d'abord le nombre d'administrateurs (atelier 06), surveiller les modifications des webhooks dans l'audit log (atelier 11).

## Exercice 2

1. Non et non. Refus à l'étape ⑤ (validation), avant l'écriture ⑥ : ni planification, ni téléchargement.
2. Non : un tag peut être repoussé sur une autre image. Seul le **digest** (`image@sha256:…`) est immuable. Deux Constraints ou un second template pourraient l'exiger en production.
3. `lab:5000/campus/backend`, le registre privé de l'atelier 05 : son port contient un `:`, la règle naïve croit voir un tag. D'où le test du dernier segment.

## Exercice 3

1. Non : `rollout restart` modifie une annotation du **Deployment**, objet contrôlé et non conforme. La requête elle-même est refusée.
2. Audit à zéro violation, manifests corrigés et déployés (requests/limits mesurées, pas inventées), période de `warn` annoncée, équipes et astreinte prévenues, retour arrière prêt (`kubectl patch … warn`).
3. Oui : `LimitRange` **complète** les valeurs absentes des Pods avant la validation (la règle sur les Deployments resterait violée, car `LimitRange` ne touche que les Pods). Il corrige en silence ; Gatekeeper refuse et oblige à décider. Les deux se combinent.

Le décompte : 3 Deployments + 3 Pods, 4 valeurs chacun = 24, dont 20 détaillées. Un pod en cours de remplacement peut donner 28.

## Exercice 4 : solution

```yaml
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: CampusRegistresAutorises
metadata:
  name: registres-autorises
spec:
  enforcementAction: deny
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Pod"]
      - apiGroups: ["apps"]
        kinds: ["Deployment", "StatefulSet", "DaemonSet"]
    namespaces: ["campus"]
  parameters:
    motifs:
      - '^(docker\.io/)?regaieg/'
      - '^(docker\.io/)?(library/)?postgres:'
      - '^lab:5000/campus/'
```

| Erreur | Symptôme sur le jeu d'essai |
| :--- | :--- |
| `regaieg` sans `/` final | `ko-2-faux-prefixe` accepté |
| `postgres:` sans `^` | `ko-3-faux-postgres` accepté |
| `^regaieg/` seul | `ok-2-backend-nom-complet` refusé |
| Guillemets doubles et `\.` | erreur YAML (séquence d'échappement inconnue) : apostrophes |

1. Non : la liste vérifie la **provenance déclarée**, pas le contenu. Compte compromis = image piégée acceptée. Compléments : digest, registre privé alimenté par le pipeline, signature (Cosign, bonus).
2. Dans `kube-system`, exempté ; par un pod statique ou `/var/lib/rancher/k3s/server/manifests` sur le nœud ; directement avec `k3s ctr` ; pendant une panne de Gatekeeper (`Ignore`) ; dans tout autre namespace, car la Constraint ne vise que `campus`.

## Exercice 5 : tableau complété

| Problème | Scan CI | PSA | Gatekeeper |
| :--- | :--- | :--- | :--- |
| Contournable par `kubectl apply` direct ? | **oui** | non | non (sauf exemption ou panne) |
| `privileged`, `hostPath`, root | oui | **oui** : `baseline` refuse `privileged` et `hostPath`, `restricted` refuse aussi root | oui, si la règle est écrite |
| Tag `latest` | **oui** (Checkov, kubesec partiel) | non | oui |
| Registre non autorisé | partiellement | **non** | **oui** |
| CVE critique | **oui** (Trivy) | non | non |
| Requests/limits absentes | oui | **non** | oui |
| Objets déjà présents | non | partiellement | **oui** (audit) |
| Coût de maintenance | faible | très faible | **moyen à élevé** : Rego, mises à jour, supervision du webhook |

1. Le CI prévient **tôt**, au développeur, et voit les CVE ; l'admission est **incontournable**. L'un sans l'autre : soit des refus tardifs, soit une porte latérale.
2. Réponse libre. Attendu : registres autorisés et tag explicite, d'abord en `dryrun`, jamais directement en `deny`.

**Kyverno :** `*:*` accepte `lab:5000/campus/backend` sans tag, le même piège que la règle naïve.

## Points non testés

L'atelier n'a pas été joué sur un cluster : les YAML ont été analysés, les sorties affichées sont celles **attendues**. Avant la session, vérifier l'installation du chart 3.20.1 sur k3s v1.32.3, le Rego et la durée du nettoyage des CRD. Le chart Kyverno 3.4.4 (bonus) est à confirmer.
