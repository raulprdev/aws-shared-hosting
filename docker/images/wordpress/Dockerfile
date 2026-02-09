# =============================================================================
# WordPress PHP-FPM Image
# =============================================================================
# Base image for all WordPress sites on AWS shared hosting.
# Includes WP-CLI, MySQL client, and debugging tools.
#
# Build:
#   docker build --platform linux/amd64 -t wordpress-custom:6.7-php8.2-fpm .
#
# Push to ECR:
#   aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <ECR_URL>
#   docker tag wordpress-custom:6.7-php8.2-fpm <ECR_URL>/shared-hosting-wordpress:6.7-php8.2-fpm
#   docker push <ECR_URL>/shared-hosting-wordpress:6.7-php8.2-fpm
# =============================================================================

FROM wordpress:6.7-php8.2-fpm

# Install system dependencies and tools
RUN apt-get update && apt-get install -y \
    libicu-dev \
    libzip-dev \
    unzip \
    default-mysql-client \
    vim \
    nano \
    htop \
    procps \
    && docker-php-ext-install \
    intl \
    zip \
    opcache \
    && rm -rf /var/lib/apt/lists/*

# Install WP-CLI
RUN curl -O https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
    && chmod +x wp-cli.phar \
    && mv wp-cli.phar /usr/local/bin/wp

# Configure OPcache for better performance
RUN { \
    echo 'opcache.memory_consumption=128'; \
    echo 'opcache.interned_strings_buffer=8'; \
    echo 'opcache.max_accelerated_files=4000'; \
    echo 'opcache.revalidate_freq=2'; \
    echo 'opcache.fast_shutdown=1'; \
    } > /usr/local/etc/php/conf.d/opcache-recommended.ini

# Configure PHP for WordPress
RUN { \
    echo 'upload_max_filesize=64M'; \
    echo 'post_max_size=64M'; \
    echo 'max_execution_time=300'; \
    echo 'memory_limit=256M'; \
    } > /usr/local/etc/php/conf.d/wordpress-recommended.ini

# Set proper permissions
RUN chown -R www-data:www-data /var/www/html

WORKDIR /var/www/html

EXPOSE 9000
