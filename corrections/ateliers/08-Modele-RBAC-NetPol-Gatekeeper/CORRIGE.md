# Corrigé — Atelier 08 : Modèle RBAC et NetworkPolicies, Gatekeeper

> Confidentiel formateur. Ne pas diffuser avant la fin de l'atelier.

## Timing (70 min)

Étape 0 : 5 · Ex. 1 conception : 15 · Ex. 2 application et preuve : 15 · Ex. 3 Gatekeeper, règle `latest` : 15 · Ex. 4 règle 2 `dryrun` → `warn` et désinstallation : 15 · livrable : 5.

## Trous à compléter

Fichiers complets dans `solutions/`. Le stagiaire travaille dans `~/atelier08` (copie du dossier de l'atelier).

| Exercice | Attendu |
| :--- | :--- |
| 1 | `rbac.yaml` : RoleBinding `lecture` → `name: view` ; Role `redemarrage` → `verbs: ["patch"]` |
| 1 | `namespaces.yaml` : `campus-prod` → `enforce: baseline` ; `monitoring` → `enforce: restricted` |
| 3 | `contrainte-tag-obligatoire.yaml` : `enforcementAction: deny` |
| 4 | `contrainte-ressources-obligatoires.yaml` : `enforcementAction: dryrun` |

Erreurs fréquentes : `enforce: restricted` sur `campus-prod` (les pods du backend, en root, ne redémarrent plus : le script de vérification le signale) ; `name: edit` pour la lecture (le développeur lit alors les Secrets de production : contrôle en échec).

## Matrice RBAC attendue

| Persona | recette | production | monitoring | cluster | Secrets | exec |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| Développeur | edit (T) | view (L) | — | — | recette seulement | recette seulement |
| Astreinte | — | view + `redemarrage` (patch deployments) | — | — | non | non |
| Runner recette / prod | `deploiement` dans son namespace | idem | — | — | non | non |
| Auditeur | view | view | view | `audit-cluster` (nœuds, RBAC, namespaces) | non | non |
| Prometheus | découverte (pods, services, endpoints) | idem | — | — | non | non |

## Matrice des flux attendue

DNS pour tous ; Traefik → frontend 8080 ; frontend → backend 8080 ; backend → postgres 5432 ; prometheus → backend 8080 ; frontend → postgres **refusé** ; recette ↔ production **refusé**.

## Réponses

**Exercice 1**
1. Le développeur, en **recette** : acceptable car données de test ; à refuser en production.
2. `edit` donnerait aussi Secrets, `exec` et suppression : le besoin est seulement « redémarrer », d'où un rôle limité à `patch deployments`.

**Exercice 2**
1. Exemple : « le runner de recette ne peut pas patcher la production » couvre la compromission d'un pipeline de branche (V4).
2. Ouverte. Choix discutable typique : `edit` en recette ; risque restant : labels usurpables (compensé par RBAC et l'admission).

**Exercice 3**
1. Ouverte : registres autorisés est souvent le meilleur premier choix.

**Exercice 4**
1. Les pods recréés sans `resources` auraient été refusés : le service tombe au premier redémarrage. D'où `dryrun`, puis `warn`.
2. Règle 1 (`latest`) : déjà en `deny`, sans risque (le Campus utilise des tags explicites). Règle 2 : en `deny` seulement quand l'audit affiche 0 violation, après correction des manifests (ajout de `requests`/`limits`).

## Ce qui peut casser

| Symptôme | Cause | Action |
| :--- | :--- | :--- |
| verifier < 14/14 | fichiers appliqués partiellement | réappliquer les 4 fichiers |
| `no matches for kind CampusTagObligatoire` | CRD créée mais pas encore prête | attendre 5 s et relancer le `kubectl apply` de la contrainte |
| `kubectl wait --for=create` : `timed out` | Gatekeeper pas prêt ou template en erreur | `kubectl get constrainttemplate -o yaml \| grep -A3 status` |
| ateliers suivants refusés | Gatekeeper encore installé | désinstallation de fin d'exercice 4 |
