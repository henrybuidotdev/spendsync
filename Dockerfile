FROM serversideup/php:8.4-fpm-nginx AS base

USER root
RUN install-php-extensions intl
USER www-data

FROM base AS vendor

COPY --chown=www-data:www-data composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction

FROM node:24-alpine AS assets

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts
COPY . .
COPY --from=vendor /var/www/html/vendor ./vendor
RUN npm run build

FROM serversideup/php:8.4-cli AS dev

ARG USER_ID=1000
ARG GROUP_ID=1000

USER root
RUN install-php-extensions intl sockets \
    && docker-php-serversideup-set-id www-data $USER_ID:$GROUP_ID
COPY --from=node:24-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:24-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && install -d -o www-data -g www-data /var/www/html/node_modules
USER www-data

FROM base

COPY --chown=www-data:www-data --from=vendor /var/www/html/vendor ./vendor
COPY --chown=www-data:www-data . .
COPY --chown=www-data:www-data --from=assets /app/public/build ./public/build
COPY --chmod=755 docker/60-seed-categories.sh /etc/entrypoint.d/60-seed-categories.sh
COPY --chmod=755 docker/backup-sqlite.sh /usr/local/bin/backup-sqlite

RUN composer dump-autoload --optimize --no-dev \
    && mkdir -p data
