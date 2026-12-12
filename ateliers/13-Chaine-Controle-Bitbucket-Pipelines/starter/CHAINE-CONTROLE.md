# Chaîne de contrôle DevSecOps, de la build à la production

> Modèle à compléter : remplacez chaque `???`. Écrivez ce qui **est** en place et vérifié, pas ce que vous aimeriez avoir : la partie 6 est faite pour ce qui manque.

| | |
| :--- | :--- |
| **Application et dépôt** | Campus Summer Portal, dépôt `campus-portal` |
| **Auteur, date** | ??? |
| **Responsable de la chaîne** | ??? (une fonction) |

## 1. Schéma de la chaîne

Complétez chaque case : l'outil, et ce qui se passe en cas de refus.

```text
 COMMIT          CONTRÔLES (toutes branches)        PUBLICATION (main)     PRODUCTION
 dev ─► PR ─► main ─► secrets : ???                 registre : ???         signature vérifiée par : ???
                      Dockerfiles : ???        ──►  référence : ???   ──►  (qui approuve ? ???)
                      configurations : ???          signature : ???        admission : ???
                      image : ???                                          runtime : ???
                      code : ???
```

## 2. Les contrôles, étape par étape

| Étape | Outil et version | Ce qu'il empêche | Seuil | Bloquant ? |
| :--- | :--- | :--- | :--- | :---: |
| 1. Secrets | ??? | ??? | ??? | ??? |
| 2. Dockerfiles | ??? | ??? | ??? | ??? |
| 3. Configurations | ??? | ??? | ??? | ??? |
| 4. Image | ??? | ??? | ??? | ??? |
| SBOM | ??? | ??? | — | ??? |
| 5. Code | ??? | ??? | ??? | ??? |
| 6. Publication et signature | ??? | ??? | — | ??? |
| 7. Vérification de la signature et déploiement | ??? | ??? | ??? | ??? |

* Preuve qu'un contrôle bloque (numéro du pipeline rouge, message) : ???
* Comment je retrouve le commit d'une image qui tourne en production : ???

## 3. Exceptions acceptées

| Identifiant | Portée | Justification | Responsable | Échéance |
| :--- | :--- | :--- | :--- | :---: |
| ??? | ??? | ??? | ??? | ??? |

## 4. Où sont les secrets ?

| Secret | Où il est rangé | Qui (ou quoi) peut le lire | Durée de vie, rotation |
| :--- | :--- | :--- | :--- |
| Jeton Kubernetes du déployeur | ??? | ??? | ??? |
| Identifiants OAuth du runner | ??? | ??? | ??? |
| Clé SSH de `lab` vers Bitbucket | ??? | ??? | ??? |
| Jeton SonarQube (`SONAR_TOKEN`) | ??? | ??? | ??? |
| Clé privée Cosign et son mot de passe | ??? | ??? | ??? |

* Ce que peut faire dans le cluster quelqu'un qui vole le jeton du déployeur : ???

## 5. Le runner auto-hébergé

| Risque | Mesure en place dans le lab | Mesure à prendre chez nous |
| :--- | :--- | :--- |
| Il exécute le code de toute branche poussée | ??? | ??? |
| Son utilisateur est dans le groupe `docker` | ??? | ??? |
| Les fichiers laissés par un build servent au suivant | ??? | ??? |

## 6. Ce qui manque encore avant la production

| Manque | Risque qui reste | Réponse (atelier) | Priorité |
| :--- | :--- | :--- | :---: |
| ??? | ??? | Vérification des signatures à l'admission (policy-controller de Sigstore, Kyverno) | ??? |
| ??? | ??? | Pod Security Admission, NetworkPolicies (atelier 07) | ??? |
| ??? | ??? | Gatekeeper : registres autorisés, tag `latest` interdit (atelier 08) | ??? |
| ??? | ??? | Audit logs et Loki (atelier 10), Falco et alertes (atelier 12) | ??? |

* Notre **premier** chantier dans notre propre dépôt, et sa date : ???

## 7. Grille d'auto-évaluation

Un point par critère **que vous pouvez prouver** (journal, commande ou fichier).

- [ ] 1. La recherche de secrets porte sur **tout** l'historique du dépôt.
- [ ] 2. Les Dockerfiles sont analysés avant la construction.
- [ ] 3. Le chart Helm est analysé, avec un seuil écrit.
- [ ] 4. L'image est analysée **avant** d'être publiée.
- [ ] 5. Chaque contrôle renvoie un code d'erreur : un pipeline rouge l'a montré.
- [ ] 6. Chaque exception a une justification, un responsable et une date d'expiration.
- [ ] 7. Un SBOM est conservé pour l'image construite.
- [ ] 8. Seule `main` publie et déploie.
- [ ] 9. Le déploiement désigne l'image par son **digest**.
- [ ] 10. Une personne approuve chaque mise en production.
- [ ] 11. Le déploiement est vérifié, avec retour arrière en cas d'échec.
- [ ] 12. Le compte du pipeline est limité : il ne lit pas les Secrets (`kubectl auth can-i`).
- [ ] 13. Aucun secret n'est dans le dépôt, et chacun a une durée de vie ou une rotation prévue.
- [ ] 14. Les risques du runner et les contrôles manquants (admission, runtime) sont écrits, avec une priorité.
- [ ] 15. Le code est jugé par une Quality Gate SonarQube **bloquante**.
- [ ] 16. L'image publiée est signée, et le déploiement refuse une image non signée (`cosign verify`, image `pirate`).

**Score : ??? / 16** — critère que je n'ai pas, et pourquoi : ???
