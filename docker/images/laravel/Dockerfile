# =============================================================================
# Laravel PHP-FPM Image
# =============================================================================
# Base image for all Laravel applications on AWS shared hosting.
# Includes all required PHP extensions for Laravel 10/11/12.
#
# Build:
#   docker build -t laravel-php:8.2-fpm .
#
# Push to ECR:
#   aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <ECR_URL>
#   docker tag laravel-php:8.2-fpm <ECR_URL>/shared-hosting-laravel-php:8.2-fpm
#   docker push <ECR_URL>/shared-hosting-laravel-php:8.2-fpm
# =============================================================================

FROM php:8.2-fpm

# Install system dependencies
RUN apt-get update && apt-get install -y \
    git \
    curl \
    libpng-dev \
    libonig-dev \
    libxml2-dev \
    libzip-dev \
    libicu-dev \
    zip \
    unzip \
    netcat-openbsd \
    default-mysql-client \
    vim \
    nano \
    htop \
    procps \
    && rm -rf /var/lib/apt/lists/*

# Install PHP extensions required by Laravel
RUN docker-php-ext-install \
    pdo_mysql \
    mbstring \
    exif \
    pcntl \
    bcmath \
    gd \
    zip \
    intl \
    opcache

# Install Redis extension via PECL
RUN pecl install redis && docker-php-ext-enable redis

# Install Composer (for running artisan commands, migrations, etc.)
COPY --from=composer:latest /usr/bin/composer /usr/bin/composer

# Configure OPcache for better performance
RUN { \
    echo 'opcache.memory_consumption=128'; \
    echo 'opcache.interned_strings_buffer=8'; \
    echo 'opcache.max_accelerated_files=10000'; \
    echo 'opcache.revalidate_freq=2'; \
    echo 'opcache.fast_shutdown=1'; \
    } > /usr/local/etc/php/conf.d/opcache-recommended.ini

# Configure PHP for Laravel
RUN { \
    echo 'upload_max_filesize=64M'; \
    echo 'post_max_size=64M'; \
    echo 'max_execution_time=300'; \
    echo 'memory_limit=256M'; \
    } > /usr/local/etc/php/conf.d/laravel-recommended.ini

# Set working directory
WORKDIR /var/www/html

# Set proper permissions for www-data user
RUN chown -R www-data:www-data /var/www/html

EXPOSE 9000

CMD ["php-fpm"]
