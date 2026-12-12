# VOLONTAIREMENT NON SÉCURISÉ — démonstration
# Dockerfile « tel qu'écrit par l'équipe » : il fonctionne, mais il cumule les erreurs.
FROM python:3

WORKDIR /app

# Clé d'API « pour que ça marche partout » (valeur factice)
ENV API_KEY=FAUX-cle-api-demo-0000

# Outils de compilation et de diagnostic, « au cas où »
RUN apt-get update && apt-get install -y gcc curl

# Tout le dossier part dans l'image (.env et jeton compris)
COPY . .

# Le jeton du dépôt de paquets privé sert pendant l'installation (simulation)…
RUN echo "Jeton lu : $(wc -c < /app/jeton-prive.txt) octets" && pip install -r requirements.txt
# … puis on le supprime « pour faire propre »
RUN rm /app/jeton-prive.txt

EXPOSE 8000
CMD python app.py
