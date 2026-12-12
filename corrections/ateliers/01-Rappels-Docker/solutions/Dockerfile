# Atelier 01 : image « annonces » du Campus (page statique servie par Nginx)

# Image de base : Nginx 1.27 sur Alpine Linux (tag précis, jamais latest)
FROM nginx:1.27-alpine

# Outil de diagnostic ajouté par l'équipe (change rarement : placé avant le contenu)
RUN apk add --no-cache curl

# Page d'accueil : copiée là où Nginx sert ses pages
COPY index.html /usr/share/nginx/html/index.html

# Port d'écoute de Nginx dans le conteneur (documentation)
EXPOSE 80
