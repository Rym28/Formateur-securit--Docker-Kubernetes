# Corrigé — Atelier 11 : Superviser la sécurité : audit logs, événements, Loki, Falco et alertes

> **Confidentiel formateur.** Ne pas diffuser avant la fin de l'atelier, ne jamais y renvoyer depuis l'énoncé.

## Déroulé conseillé (80 min)

| Temps | Séquence | À surveiller |
| :---: | :--- | :--- |
| 0–6 | Étape 0 | Gatekeeper désinstallé ; au moins 2 Gi de mémoire disponible |
| 6–28 | Exercice 1 | redémarrage de k3s : avoir `journalctl -u k3s` sous la main |
| 28–34 | Exercice 2 | rapide, public déjà à l'aise |
| 34–62 | Exercice 3 | c'est ce que les stagiaires attendent le plus |
| 62–72 | Exercice 4 | la démonstration « effacer les traces » marque les esprits : la garder |
| 72–80 | Exercice 5 | Discord et Prometheus restent facultatifs |

**En retard ?** Dans l'ordre : exercice 2 en démonstration (−4 min), interface web montrée sur un seul poste (−4 min), exercice 5 en démonstration (−5 min).

## Exercice 1

**Niveaux attendus :** règle 1 `Metadata` ; règles 2 et 3 `RequestResponse` ; règle 4 (sondes) `None`.

**Étape 4**
1. Un pod du Campus (compte `campus:default`) tente de lister les Secrets : refusé (`403`). Un administrateur crée `porte-derobee`, qui donne `cluster-admin` à ce compte. Le même pod liste les Secrets : accepté (`200`). Le **403** d'un compte de service applicatif est le signal précoce : une application en bonne santé ne demande jamais les Secrets à l'API. La création d'un binding vers `cluster-admin` mérite aussi une alerte immédiate.
2. Rien sur la personne : seulement l'adresse source, et l'outil utilisé (`userAgent`). Il faut une identité par personne (certificat ou jeton nominatif, ou OIDC), une identité réservée à Bitbucket, et garder `system:admin` pour les urgences.
3. Chaque lecture recopierait les valeurs des Secrets (en base64) dans `audit.log`, puis dans Loki : le journal deviendrait le meilleur endroit où voler les mots de passe.

## Exercice 2

1. Dans Loki (exercice 4, requête 3), puisque Promtail a lu les logs avant la suppression. Sans centralisation : nulle part.
2. Non. Image supprimée ou remplacée dans le registre, accès révoqué, ou tentative de déployer une image qui n'est pas la vôtre. Vérifiez dans l'audit **qui** a créé ce pod.

## Exercice 3

**Règle de référence**

```yaml
- list: campus_outils_reseau
  items: [nc, ncat, netcat, nmap, socat]

- rule: Campus - Outil de reconnaissance reseau
  desc: Un outil de scan ou de connexion brute est lance dans un pod du Campus (scan interne, mouvement lateral)
  condition: >
    spawned_process
    and container
    and k8s.ns.name = "campus"
    and proc.name in (campus_outils_reseau)
  output: "Outil reseau lance dans le Campus | outil=%proc.name commande=%proc.cmdline pod=%k8s.pod.name image=%container.image.repository"
  priority: CRITICAL
  tags: [campus, network, mitre_discovery, T1046]
```

**Pourquoi rien pour `/etc` à l'étape 2 ?** Ni les règles stables ni les règles « incubating » ne surveillent l'écriture sous `/etc` en général. Les anciens tutoriels citent `Write below etc` et `Write below binary dir` : elles ne sont pas dans les deux jeux chargés ici.

**Pourquoi `rule_matching: all` ?** Par défaut (`first`), Falco s'arrête à la première règle qui correspond. `Launch Suspicious Network Tool in Container`, chargée avant, **masquait** la règle du stagiaire : constaté pendant la préparation. À retenir pour leur production.

**Étape 4**
1. En copiant le binaire sous un autre nom, en utilisant `/dev/tcp` de bash, `wget`, ou un script. Une règle par nom attrape les outils automatiques, pas un attaquant soigneux. Le vrai contrôle est la **NetworkPolicy** *default deny* (atelier 07) : le scan ne trouve rien. Le système de fichiers en lecture seule empêche aussi de déposer un outil.
2. Non, sauf avec `-t` : la règle exige un terminal, et `pg_dump` n'est pas un shell. Pour une règle bruyante : une **exception précise** (tel compte, tel namespace, telle commande), jamais la désactivation complète. Une alerte qui sonne pour rien finit ignorée, y compris le jour où elle est vraie.

## Exercice 4

1. Non : root sur le nœud peut aussi détruire le volume de Loki. En production, envoyer les traces sur **une autre machine**, avec un compte qui peut écrire mais pas effacer, une durée de conservation définie, et une alerte si un nœud **cesse** d'envoyer ses logs.

## Exercice 5

1. Réponses attendues (trois parmi celles-ci), avec un destinataire **nommé** et un premier geste :

| Alerte | Premier geste |
| :--- | :--- |
| Binding créé vers `cluster-admin` hors du pipeline | supprimer le binding, révoquer l'identité qui l'a créé |
| Outil réseau ou shell dans un pod de production | isoler le pod par une NetworkPolicy ; **ne pas le supprimer** (preuves) |
| Pod privilégié créé hors `kube-system` | identifier l'auteur dans l'audit, supprimer le pod, examiner le nœud |
| `403` répétés d'un compte de service | changer le jeton, chercher la faille de l'application |

## Pièges fréquents

* **k3s ne redémarre pas** : un `???` oublié ou un niveau mal orthographié. Retirer `20-audit.yaml`, redémarrer, corriger.
* **Aucune alerte juste après un redémarrage de Falco** : le nom des pods manque pendant quelques secondes. Relancer l'action.
* **`touch` sur un fichier existant** ne l'ouvre pas en écriture (BusyBox) : pas d'alerte. D'où le second nom de fichier.
* **`port-forward` coupé** après une mise à jour de Falco ou un redémarrage de k3s : relancer la commande. C'est le cas de l'interface si l'on fait l'étape 4 avant l'exercice 5.
* **Alertes sans pod** (`pip`, `apt`, `runc`…) : Falco surveille aussi le nœud et Docker. Normal.
* **`loki-stack` et Promtail sont en fin de vie** : choisis ici pour leur légèreté. En production : chart `loki` et **Grafana Alloy** pour la collecte.
* **Mémoire relevée** pendant la préparation : Falco 243 Mi, Loki et Promtail environ 115 Mi, Falcosidekick, interface et Redis environ 40 Mi. Le chart Falco **réserve** 512 Mi.
* Les watches sur les Secrets faits par le nœud (`system:node:lab`) sont normaux : kubelet les lit pour démarrer les pods.
