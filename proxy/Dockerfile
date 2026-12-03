FROM nginx:1.27-alpine-slim

# hadolint ignore=DL3018
RUN apk add --no-cache libcap gettext-envsubst \
    && setcap 'cap_net_bind_service=+ep' /usr/sbin/nginx \
    && sed -i 's/^user  nginx;/# user nginx;/' /etc/nginx/nginx.conf \
    && sed -E -i 's|^pid\s+.*|pid /tmp/nginx.pid;|' /etc/nginx/nginx.conf \
    && mkdir -p /etc/nginx/templates \
    && chown -R nginx:nginx /var/cache/nginx /var/log/nginx /etc/nginx/conf.d /etc/nginx/templates

COPY templates/default.conf.template /etc/nginx/templates/default.conf.template

USER 101:101

EXPOSE 80

HEALTHCHECK --interval=10s --timeout=4s --start-period=5s --retries=5 \
  CMD ["sh", "-c", "wget -q -O /dev/null --header=\"Host: ${SERVER_NAME:-shoplite.test}\" http://127.0.0.1/health"]

CMD ["nginx", "-g", "daemon off;"]
