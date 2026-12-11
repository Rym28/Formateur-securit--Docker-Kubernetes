# Analyse des risques : Campus Summer Portal (Université Horizon)

> Livrable de l'atelier 03 (fil rouge du Module 1). Il sera repris à l'atelier 14 pour construire le plan de durcissement : écrivez des preuves que vous pourrez **rejouer**.

| Champ | Valeur |
| :--- | :--- |
| Auditeur | `<prénom>` |
| Date | `<AAAA-MM-JJ>` |
| Périmètre | Machine `lab` (Ubuntu 24.04, Docker CE, k3s v1.32.3+k3s1 mono-nœud), namespace `campus` déployé depuis `ateliers/commun/campus-depart.yaml`, chart `campus-app/campus-chart` |
| Hors périmètre | Bitbucket Pipelines, compte AWS, postes des développeurs |

---

## 1. Architecture analysée

Complétez le schéma : flux, ports, et ce qui est joignable depuis l'extérieur de la machine.

```text
Internet / réseau du bureau
        │
        ▼
 [ machine lab ]  ports à l'écoute : ???
        │
        ├── k3s : API server ???, kubelet ???, Traefik ???
        │
        └── namespace campus :
              frontend (NodePort ???) ──► backend (???) ──► postgres (???)
```

---

## 2. Échelles utilisées

| Note | Probabilité (P) : l'attaque est… | Impact (I) : si elle réussit… |
| :---: | :--- | :--- |
| 1 | difficile : accès interne et compétence rare nécessaires | gêne limitée, sans fuite de données |
| 2 | possible : demande un premier accès précis (un compte, un composant, le réseau interne) | fuite ou indisponibilité d'un composant |
| 3 | facile : automatisable depuis Internet ou depuis n'importe quel pod | fuite des données ou prise de contrôle de la machine ou du cluster |

**Criticité = P × I.** Priorité **P1** (6 à 9) : à traiter cette semaine. **P2** (3 ou 4) : ce trimestre. **P3** (1 ou 2) : à surveiller.

Vecteurs (taxonomie du cours) : **V1** images malveillantes · **V2** permissions excessives · **V3** isolation limitée · **V4** RBAC laxiste · **V5** registres non sécurisés · **V6** supply chain compromise · **V7** fuites de secrets.

---

## 3. Registre des risques

Une ligne par risque. La preuve est **la commande exacte** et **l'extrait** de résultat qui démontre le risque (une ou deux lignes suffisent).

| N° | Risque (ce qui est mal configuré, et ce qu'un attaquant en fait) | Preuve : commande + extrait du résultat | Vecteur | Référence (CIS Docker, CIS Kubernetes, guide k3s) | P | I | P×I | Priorité |
| :---: | :--- | :--- | :---: | :--- | :---: | :---: | :---: | :---: |
| 0 (exemple, ne compte pas) | Le compte `ubuntu` utilise `sudo` sans mot de passe : une clé SSH volée donne root, donc le cluster | `sudo -n true && echo SANS-MOT-DE-PASSE` → `SANS-MOT-DE-PASSE` | V2 | CIS Ubuntu Linux « Ensure users must provide password for privilege escalation » (hors CIS Docker et Kubernetes) | 2 | 3 | 6 | P1 |
| 1 | | | | | | | | |
| 2 | | | | | | | | |
| 3 | | | | | | | | |
| 4 | | | | | | | | |
| 5 | | | | | | | | |
| 6 | | | | | | | | |
| 7 | | | | | | | | |
| 8 | | | | | | | | |
| 9 | | | | | | | | |
| 10 | | | | | | | | |
| 11 | | | | | | | | |
| 12 | | | | | | | | |

---

## 4. Matrice de criticité

Placez le **numéro** de chaque risque dans la case qui correspond à ses notes.

| Impact ↓ / Probabilité → | P = 1 (difficile) | P = 2 (possible) | P = 3 (facile) |
| :--- | :---: | :---: | :---: |
| **I = 3** (contrôle, fuite majeure) | | | |
| **I = 2** (fuite ou panne partielle) | | | |
| **I = 1** (gêne limitée) | | | |

---

## 5. Les trois risques à traiter en premier

| Rang | N° | Pourquoi celui-là d'abord | Première mesure envisagée (une phrase) |
| :---: | :---: | :--- | :--- |
| 1 | | | |
| 2 | | | |
| 3 | | | |

---

## 6. Le point de vue d'un robot d'attaque automatisé

1. Les trois traces que **votre** Campus montrerait en premier à un scanner automatisé, dans l'ordre où il les trouverait :
   - …
2. Délai entre la publication d'une CVE critique sur l'une de vos images et les premières tentatives d'exploitation : …
3. Ce que cela change à vos priorités ci-dessus : …

---

## 7. Couverture des vecteurs

| Vecteur | N° des risques |
| :--- | :--- |
| V1 images malveillantes | |
| V2 permissions excessives | |
| V3 isolation limitée | |
| V4 RBAC laxiste | |
| V5 registres non sécurisés | |
| V6 supply chain compromise | |
| V7 fuites de secrets | |
