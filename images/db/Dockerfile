# The database: Redis, running as its own non-root user.
FROM redis:7-alpine
RUN apk upgrade --no-cache
USER redis
EXPOSE 6379
