FROM php:8.2-apache

ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}
ENV LOG_PATH=/var/log/horse-racing/app.log
ENV METRICS_PATH=/tmp/horse-racing-metrics.json

RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && docker-php-ext-install pdo pdo_mysql \
    && a2enmod rewrite headers \
    && sed -i 's/AllowOverride None/AllowOverride All/g' /etc/apache2/apache2.conf \
    && mkdir -p /var/log/horse-racing \
    && chown www-data:www-data /var/log/horse-racing \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /var/www/html

COPY --chown=www-data:www-data index.php /var/www/html/
COPY --chown=www-data:www-data api /var/www/html/api
COPY --chown=www-data:www-data config /var/www/html/config
COPY --chown=www-data:www-data lib /var/www/html/lib
COPY --chown=www-data:www-data public /var/www/html/public
COPY --chown=www-data:www-data database /var/www/html/database
COPY docker/entrypoint.sh /usr/local/bin/horse-entrypoint
RUN chmod 755 /usr/local/bin/horse-entrypoint

EXPOSE 80

HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=3 \
  CMD curl -fsS http://127.0.0.1/api/health.php || exit 1

ENTRYPOINT ["horse-entrypoint"]
CMD ["apache2-foreground"]
