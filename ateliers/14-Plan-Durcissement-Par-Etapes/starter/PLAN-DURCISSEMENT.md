# Plan de durcissement : `<nom de votre environnement>`

> Livrable de l'atelier 14 (fil rouge final du Module 5). Remplacez chaque `???`. Une action sans responsable, sans échéance ou sans critère de vérification n'est pas une action : c'est un souhait.

| Champ | Valeur |
| :--- | :--- |
| Auteurs | ??? |
| Date de départ (J) | `<AAAA-MM-JJ>` |
| Cluster k3s | version ???, nombre de serveurs ???, nombre d'agents ???, datastore ??? (SQLite ou etcd) |
| Livraison | Bitbucket Pipelines : runners ??? (Atlassian ou auto-hébergés), accès au cluster par ??? |
| Serveurs Docker hors cluster | ??? |
| Données les plus sensibles | ??? |
| Qui valide ce plan ? | ??? |

> **Confidentiel :** ce document décrit vos faiblesses. Ne le rangez pas dans un dépôt public, et n'y écrivez aucun secret (mot de passe, jeton, clé).

---

## 1. État des lieux mesuré

Une mesure = une commande que vous pourrez relancer à l'identique. Écrivez « à mesurer » plutôt qu'une supposition.

| Mesure | Commande | Lab, départ | Lab, arrivée | Votre production |
| :--- | :--- | :---: | :---: | :---: |
| Score d'état de sécurité | `bash etat-securite.sh` | ??? | ??? | ??? |
| CIS Kubernetes, nombre de `FAIL` | `kube-bench` (atelier 13) | ??? | | ??? |
| CIS Docker, score | `docker-bench-security` (atelier 13) | ??? | | ??? |
| CVE critiques sur les images déployées | `trivy k8s` (atelier 13) | ??? | | ??? |

**Déjà en place chez vous** (à ne pas casser) : ???

---

## 2. Risques prioritaires

Reprenez les numéros de votre `RISQUES.md` (atelier 03) : cinq à huit risques, les plus critiques **pour votre production**, pas seulement pour le Campus.

| N° | Risque | Concerne (k3s, Bitbucket, serveurs Docker) | Criticité (P × I) | Traité par l'action |
| :---: | :--- | :--- | :---: | :---: |
| ??? | ??? | ??? | ??? | ??? |
| ??? | ??? | ??? | ??? | ??? |
| ??? | ??? | ??? | ??? | ??? |
| ??? | ??? | ??? | ??? | ??? |
| ??? | ??? | ??? | ??? | ??? |

---

## 3. Actions par vague

* **Effort** : `S` = moins d'une demi-journée, `M` = un à trois jours, `L` = plus.
* **Impact** : `1` limité, `2` fort, `3` supprime ou divise un risque P1.
* **Critère de vérification** : une commande et le résultat attendu.
* La ligne 0 est un exemple de forme : elle ne compte pas.

### Vague 1 : quick wins (J+7)

Effort `S`, impact `2` ou `3`, retour arrière simple. Trois à cinq actions, pas davantage.

| N° | Action | Risque | Module | Effort | Impact | Responsable | Critère de vérification |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| 0 (exemple) | Réserver le port SSH à l'adresse du bureau | accès par force brute | 1 | S | 2 | prénom | depuis un partage de connexion mobile, `nc -zv -w 3 <serveur> 22` échoue |
| 1.1 | ??? | ??? | ??? | ??? | ??? | ??? | ??? |
| 1.2 | ??? | ??? | ??? | ??? | ??? | ??? | ??? |
| 1.3 | ??? | ??? | ??? | ??? | ??? | ??? | ??? |

### Vague 2 : socle (J+30)

| N° | Action | Risque | Module | Effort | Impact | Responsable | Critère de vérification | Dépend de |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- | :--- |
| 2.1 | ??? | ??? | ??? | ??? | ??? | ??? | ??? | ??? |
| 2.2 | ??? | ??? | ??? | ??? | ??? | ??? | ??? | ??? |
| 2.3 | ??? | ??? | ??? | ??? | ??? | ??? | ??? | ??? |

### Vague 3 : généralisation et automatisation (J+90)

| N° | Action | Risque | Module | Effort | Impact | Responsable | Critère de vérification | Dépend de |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- | :--- | :--- |
| 3.1 | ??? | ??? | ??? | ??? | ??? | ??? | ??? | ??? |
| 3.2 | ??? | ??? | ??? | ??? | ??? | ??? | ??? | ??? |

### Retour arrière

| Action la plus risquée du plan | Ce qui peut casser | Comment je le verrais | Comment je reviens en arrière |
| :--- | :--- | :--- | :--- |
| ??? | ??? | ??? | ??? |

### Risques acceptés (pour l'instant)

| Risque | Pourquoi on l'accepte | Qui l'accepte | Date de réexamen |
| :--- | :--- | :--- | :--- |
| ??? | ??? | ??? | ??? |

---

## 4. Indicateurs de suivi

| Indicateur | Source | Aujourd'hui | Cible J+30 | Cible J+90 |
| :--- | :--- | :---: | :---: | :---: |
| Pods garantis non root (%) | `etat-securite.sh` | ??? | ??? | ??? |
| Namespaces couverts par une NetworkPolicy default-deny | `etat-securite.sh` | ??? | ??? | ??? |
| Liaisons `cluster-admin` hors système | `etat-securite.sh` | ??? | ??? | ??? |
| CVE critiques ouvertes sur les images déployées | `trivy k8s` | ??? | ??? | ??? |
| Délai moyen entre la publication d'un correctif critique et sa mise en production (jours) | historique Bitbucket | ??? | ??? | ??? |

---

## 5. Rituels

| Rituel | Fréquence | Durée | Qui | Ce qu'on y fait | Trace écrite |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Veille CVE (k3s, Traefik, images de base) | ??? | ??? | ??? | ??? | ??? |
| Audit mensuel | chaque mois | ??? | ??? | ??? | ??? |
| Revue trimestrielle | chaque trimestre | ??? | ??? | ??? | ??? |
| Test de restauration d'une sauvegarde | ??? | ??? | ??? | ??? | ??? |

**Date du premier audit mensuel :** ??? (posez-la dans votre agenda avant de quitter la salle)

---

## 6. Ma vague 1 en cinq lignes (restitution)

1. Mon risque n° 1 : ???
2. La première action, et qui la fait : ???
3. La commande qui prouvera qu'elle est faite : ???
4. Ce dont j'ai besoin (temps, décision, accès) : ???
5. Ce que je ferai dès lundi matin : ???
