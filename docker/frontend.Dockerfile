FROM node:24.24.0-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY public ./public
COPY src ./src
RUN npm run build

FROM ghcr.io/nginx/nginx-unprivileged:1.30.9-alpine
ENV NGINX_ENTRYPOINT_LOCAL_RESOLVERS=1 NGINX_ENVSUBST_FILTER="^(FINANCE_BACKEND_HOST|NGINX_LOCAL_RESOLVERS)$" FINANCE_BACKEND_HOST=backend
COPY docker/nginx.conf /etc/nginx/templates/default.conf.template
COPY --from=build /app/build /usr/share/nginx/html
USER 101:101
EXPOSE 8080
