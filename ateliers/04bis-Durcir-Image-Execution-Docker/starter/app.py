"""API de démonstration de l'atelier 04 : volontairement minuscule.

GET /        -> nom du service, UID du processus, clé d'API présente ou non
GET /health  -> {"statut": "ok"}
"""
import os

from flask import Flask, jsonify

app = Flask(__name__)


def cle_api():
    """Lit la clé d'API : fichier désigné par API_KEY_FILE s'il existe, sinon variable API_KEY."""
    chemin = os.environ.get("API_KEY_FILE")
    if chemin and os.path.exists(chemin):
        with open(chemin, encoding="utf-8") as fichier:
            return fichier.read().strip()
    return os.environ.get("API_KEY", "")


@app.get("/")
def accueil():
    # La clé n'est jamais renvoyée : seulement le fait qu'elle soit configurée
    return jsonify(service="atelier04-api", uid=os.getuid(), cle_api_configuree=bool(cle_api()))


@app.get("/health")
def health():
    return jsonify(statut="ok")


if __name__ == "__main__":
    # Serveur de développement Flask (utilisé par le Dockerfile non sécurisé)
    app.run(host="0.0.0.0", port=8000)
