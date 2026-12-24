# The web app: a static page served by NGINX as a non-root user.
# Built on plain Alpine so security fixes arrive with Alpine's own packages.
# redis-cli is included so the lab can prove which network paths are open.
FROM alpine:3.24
RUN apk upgrade --no-cache \
 && apk add --no-cache nginx redis \
 && mkdir -p /usr/share/nginx/html
COPY nginx.conf /etc/nginx/nginx.conf
COPY index.html /usr/share/nginx/html/index.html
USER 101
EXPOSE 8080
CMD ["nginx", "-e", "/dev/stderr", "-g", "daemon off;"]
