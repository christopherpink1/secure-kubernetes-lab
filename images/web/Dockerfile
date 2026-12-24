# The web app: a static page served by NGINX as a non-root user.
# redis-cli is included so the lab can prove which network paths are open.
FROM nginxinc/nginx-unprivileged:stable-alpine
USER root
RUN apk upgrade --no-cache && apk add --no-cache redis
COPY index.html /usr/share/nginx/html/index.html
USER 101
EXPOSE 8080
