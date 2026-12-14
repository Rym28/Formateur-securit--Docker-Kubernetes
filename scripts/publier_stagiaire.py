#!/usr/bin/env python3
"""Recopie dans le dépôt stagiaire (public) les seuls ateliers publiés (jours 1 et 2).

Usage : python scripts/publier_stagiaire.py <chemin du clone stagiaire>

Publiés aujourd'hui : le jour 1, soit 00, 01, 02, 03, 04 et 05, puis le jour 2, soit 06, 07, 08,
09 et 10 (versions guidées, aucune version bis), plus ateliers/commun.
Le dossier corrections/ n'est jamais copié.

Le script remplace ateliers/ du dépôt stagiaire, vide les miroirs docs/ateliers/ (pages, images,
téléchargements), puis lance scripts/synchroniser_docs.py du dépôt stagiaire pour les régénérer.
Le menu (mkdocs.yml) et les pages d'accueil se modifient à la main.
"""
from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

SOURCE = Path(__file__).resolve().parent.parent / "ateliers"

# dossier source -> dossier publié
PUBLIES = {
    "00-Environnement-k3s": "00-Environnement-k3s",
    "01-Rappels-Docker": "01-Rappels-Docker",
    "02-Rappels-Kubernetes-k3s": "02-Rappels-Kubernetes-k3s",
    "03-Analyser-Risques-Architecture": "03-Analyser-Risques-Architecture",
    "04-Durcir-Image-Execution-Docker": "04-Durcir-Image-Execution-Docker",
    "05-Registre-Prive-Politique-Analyse": "05-Registre-Prive-Politique-Analyse",
    "06-Acces-Cluster-API-RBAC-Secrets": "06-Acces-Cluster-API-RBAC-Secrets",
    "07-Pod-Security-NetworkPolicies": "07-Pod-Security-NetworkPolicies",
    "08-Modele-RBAC-NetPol-Gatekeeper": "08-Modele-RBAC-NetPol-Gatekeeper",
    "09-Analyse-Statique-Manifests-Helm-Terraform": "09-Analyse-Statique-Manifests-Helm-Terraform",
    "10-Journaux-Audit-Loki": "10-Journaux-Audit-Loki",
    "commun": "commun",
}

def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    cible = Path(sys.argv[1]).resolve()
    assert (cible / "mkdocs.yml").is_file() and (cible / "scripts" / "synchroniser_docs.py").is_file(), "pas un clone stagiaire"
    assert not (cible / "corrections").exists(), "corrections/ ne doit jamais être dans le dépôt stagiaire"

    ateliers = cible / "ateliers"
    shutil.rmtree(ateliers, ignore_errors=True)
    for src, dst in PUBLIES.items():
        shutil.copytree(SOURCE / src, ateliers / dst)
    reste = [str(f) for f in ateliers.rglob("*") if f.is_file() and f.suffix in {".md", ".sh"} and "bis-" in f.read_text(encoding="utf-8")]
    assert not reste, f"renvoi vers une version bis dans : {reste}"

    docs = cible / "docs" / "ateliers"
    for page in docs.glob("*.md"):
        if page.name != "index.md":
            page.unlink()
    for d in ("images", "telechargements"):
        shutil.rmtree(docs / d, ignore_errors=True)
    subprocess.run([sys.executable, "scripts/synchroniser_docs.py"], cwd=cible, check=True)
    print("Publiés :", ", ".join(sorted(p.name for p in ateliers.iterdir())))
    return 0


if __name__ == "__main__":
    sys.exit(main())
