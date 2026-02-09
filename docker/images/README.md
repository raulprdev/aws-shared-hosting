# Docker Images for AWS ECR

Custom Docker images with pre-installed tools for production use.

## Images

| Image | Base | Tools Included |
|-------|------|----------------|
| `wordpress` | wordpress:6.7-php8.2-fpm | WP-CLI, mysql client, vim, nano, htop |
| `laravel` | php:8.2-fpm | Composer, mysql client, vim, nano, htop, git |
| `nodejs` | node:20-alpine | Node.js runtime |

## Build & Push

```bash
# Get ECR registry URL
ECR_URL=$(aws ecr describe-repositories \
  --repository-names shared-hosting-wordpress \
  --query 'repositories[0].repositoryUri' \
  --output text --region us-east-1 | cut -d'/' -f1)

# Authenticate with ECR
aws ecr get-login-password --region us-east-1 | \
  docker login --username AWS --password-stdin $ECR_URL
```

### WordPress

```bash
cd docker/images/wordpress
docker build --platform linux/amd64 -t wordpress-custom:6.7-php8.2-fpm .
docker tag wordpress-custom:6.7-php8.2-fpm $ECR_URL/shared-hosting-wordpress:6.7-php8.2-fpm
docker push $ECR_URL/shared-hosting-wordpress:6.7-php8.2-fpm
```

### Laravel

```bash
cd docker/images/laravel
docker build --platform linux/amd64 -t laravel-php:8.2-fpm .
docker tag laravel-php:8.2-fpm $ECR_URL/shared-hosting-laravel-php:8.2-fpm
docker push $ECR_URL/shared-hosting-laravel-php:8.2-fpm
```

## After Pushing

Restart containers on EC2 to pull new images:

```bash
aws ssm send-command \
  --instance-ids i-0123456789abcdef0 \
  --document-name "AWS-RunShellScript" \
  --parameters 'commands=["cd /opt/apps/shared-hosting && docker-compose pull && docker-compose up -d"]' \
  --region us-east-1
```

## Why Custom Images?

The official images lack debugging tools. These images add:
- **WP-CLI**: WordPress management from command line
- **mysql client**: Database queries and exports
- **vim/nano**: Edit files inside containers
- **htop**: Monitor processes