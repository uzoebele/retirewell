# syntax=docker/dockerfile:1
# nginx-unprivileged runs as a non-root user (uid 101) and listens on 8080.
FROM nginxinc/nginx-unprivileged:1.27-alpine

ENV ACCOUNTS_URL=http://accounts:8000 \
    CONTRIBUTIONS_URL=http://contributions:8000 \
    PORTFOLIO_URL=http://portfolio:8000 \
    PROJECTIONS_URL=http://projections:8000

COPY default.conf.template /etc/nginx/templates/default.conf.template
COPY index.html /usr/share/nginx/html/index.html

# The base image already runs as nginx (uid 101). Saying it explicitly makes it
# visible to readers and to the Trivy scan in CI.
USER 101

EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
