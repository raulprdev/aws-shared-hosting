#!/bin/bash
# =============================================================================
# EC2 User Data Script - Docker Host Setup
# =============================================================================

set -e
exec > >(tee /var/log/user-data.log) 2>&1

echo "========================================="
echo "Starting EC2 Docker Host Setup"
echo "Project: ${project_name}"
echo "========================================="

# -----------------------------------------------------------------------------
# System Updates
# -----------------------------------------------------------------------------

echo "[1/8] Updating system packages..."
dnf update -y

# -----------------------------------------------------------------------------
# Install Docker
# -----------------------------------------------------------------------------

echo "[2/8] Installing Docker..."
dnf install -y docker

# Start and enable Docker
systemctl start docker
systemctl enable docker

# Add ec2-user to docker group
usermod -aG docker ec2-user

# -----------------------------------------------------------------------------
# Install Docker Compose
# -----------------------------------------------------------------------------

echo "[3/8] Installing Docker Compose..."
DOCKER_COMPOSE_VERSION="v2.24.0"
curl -L "https://github.com/docker/compose/releases/download/$${DOCKER_COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" \
  -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose
ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose

# Verify installation
docker --version
docker-compose --version

# -----------------------------------------------------------------------------
# Install AWS CLI v2
# -----------------------------------------------------------------------------

echo "[4/8] Installing AWS CLI..."
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
cd /tmp && unzip -q awscliv2.zip
./aws/install
rm -rf /tmp/aws /tmp/awscliv2.zip

# -----------------------------------------------------------------------------
# Install Deployment Utilities
# -----------------------------------------------------------------------------

echo "[4b/8] Installing deployment utilities..."
dnf install -y rsync

# -----------------------------------------------------------------------------
# Mount EBS Data Volume (if configured)
# -----------------------------------------------------------------------------

%{ if enable_ebs_data_volume }
echo "[5b/8] Mounting EBS data volume..."

# Wait for device to be available (EBS attachment can take a moment)
COUNTER=0
while [ ! -e /dev/xvdf ] && [ $COUNTER -lt 60 ]; do
  echo "Waiting for /dev/xvdf to be available..."
  sleep 2
  COUNTER=$((COUNTER + 1))
done

if [ -e /dev/xvdf ]; then
  # Check if already formatted (only format if no filesystem)
  if ! blkid /dev/xvdf | grep -q "TYPE="; then
    echo "Formatting EBS volume with ext4..."
    mkfs.ext4 /dev/xvdf
  fi

  # Create mount point
  mkdir -p /mnt/ebs

  # Mount the volume
  mount /dev/xvdf /mnt/ebs

  # Add to fstab for persistent mount (use UUID for reliability)
  EBS_UUID=$(blkid -s UUID -o value /dev/xvdf)
  echo "UUID=$EBS_UUID /mnt/ebs ext4 defaults,nofail 0 2" >> /etc/fstab

  # Set permissions for Docker containers (www-data user = 33)
  chown -R 33:33 /mnt/ebs
  chmod 755 /mnt/ebs

  echo "EBS volume mounted at /mnt/ebs"
  df -h /mnt/ebs

  # Create site directories on EBS
%{ for site in jsondecode(sites_config) ~}
  mkdir -p /mnt/ebs/${site.name}
  chown -R 33:33 /mnt/ebs/${site.name}  # www-data user in container
%{ endfor ~}
else
  echo "ERROR: /dev/xvdf not found after 120 seconds"
fi
%{ else }
echo "[5b/8] Skipping EBS mount (not configured)"
%{ endif }

# -----------------------------------------------------------------------------
# Configure ECR Login (if configured)
# -----------------------------------------------------------------------------

%{ if ecr_registry != "" }
echo "[6/7] Configuring ECR access..."
aws ecr get-login-password --region ${aws_region} | \
  docker login --username AWS --password-stdin ${ecr_registry}

# Set up cron job to refresh ECR login every 6 hours
cat > /etc/cron.d/ecr-login << 'CRON'
0 */6 * * * root aws ecr get-login-password --region ${aws_region} | docker login --username AWS --password-stdin ${ecr_registry} > /dev/null 2>&1
CRON
%{ else }
echo "[6/7] Skipping ECR configuration (not configured)"
%{ endif }

# -----------------------------------------------------------------------------
# Create Nginx Configurations for Each Site
# -----------------------------------------------------------------------------

echo "[7/7] Setting up Docker applications..."

# Create nginx config directory
mkdir -p /opt/nginx

# Generate nginx config for each site
%{ for site in jsondecode(sites_config) ~}
cat > /opt/nginx/${site.name}.conf << 'NGINXCONF'
server {
    listen 80;
    server_name ${join(" ", site.domains)};
%{ if site.type == "laravel" ~}
    root /var/www/html/public;
%{ else ~}
    root /var/www/html;
%{ endif ~}
    index index.php;

    client_max_body_size 64M;

    # Docker DNS resolver - resolves service names at request time
    resolver 127.0.0.11 valid=10s ipv6=off;

    # Health check endpoint
    location /health {
        return 200 'healthy';
        add_header Content-Type text/plain;
    }

    # WordPress/Laravel routing
    location / {
        try_files $uri $uri/ /index.php?$args;
    }

    # PHP-FPM handling
    location ~ \.php$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)$;
        set $upstream ${site.name}:9000;
        fastcgi_pass $upstream;
        fastcgi_index index.php;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        include fastcgi_params;
        fastcgi_param PATH_INFO $fastcgi_path_info;
        fastcgi_read_timeout 300;
    }

    # Static file caching
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2|ttf|eot)$ {
        expires 1y;
        add_header Cache-Control "public, immutable";
    }

    # Deny access to sensitive files
    location ~ /\. {
        deny all;
    }
}
NGINXCONF
%{ endfor ~}

# -----------------------------------------------------------------------------
# Create Docker Compose Configuration
# -----------------------------------------------------------------------------

# Create application directory
mkdir -p /opt/apps/${project_name}
cd /opt/apps/${project_name}

# Create environment file
cat > .env << 'ENVFILE'
# Database Configuration
DB_HOST=${rds_endpoint}
DB_NAME=${rds_database}
DB_USER=${rds_username}
DB_PASSWORD=${rds_password}

# Project Configuration
PROJECT_NAME=${project_name}
AWS_REGION=${aws_region}
ENVFILE

# Create docker-compose.yml
cat > docker-compose.yml << 'COMPOSEFILE'
${docker_compose}
COMPOSEFILE

# Create sites configuration
cat > sites.json << 'SITESFILE'
${sites_config}
SITESFILE

# -----------------------------------------------------------------------------
# Deploy Docker Compose Services
# -----------------------------------------------------------------------------

echo "Deploying Docker Compose services..."
/usr/local/bin/docker-compose up -d

# Wait for services to start
echo "Waiting for services to initialize..."
sleep 30

# Show container status
echo "Container status:"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# -----------------------------------------------------------------------------
# Install Monitoring Agent (CloudWatch)
# -----------------------------------------------------------------------------

echo "Installing CloudWatch agent..."
dnf install -y amazon-cloudwatch-agent

# Configure CloudWatch agent
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << 'CWCONFIG'
{
  "agent": {
    "metrics_collection_interval": 60,
    "run_as_user": "root"
  },
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/user-data.log",
            "log_group_name": "/aws/ec2/${project_name}",
            "log_stream_name": "{instance_id}/user-data"
          },
          {
            "file_path": "/opt/apps/${project_name}/logs/*.log",
            "log_group_name": "/aws/ec2/${project_name}",
            "log_stream_name": "{instance_id}/app"
          }
        ]
      }
    }
  },
  "metrics": {
    "metrics_collected": {
      "disk": {
        "measurement": ["used_percent"],
        "resources": ["/", "/mnt/ebs"]
      },
      "mem": {
        "measurement": ["mem_used_percent"]
      }
    }
  }
}
CWCONFIG

# Start CloudWatch agent
systemctl enable amazon-cloudwatch-agent
systemctl start amazon-cloudwatch-agent

# -----------------------------------------------------------------------------
# Final Setup
# -----------------------------------------------------------------------------

echo "========================================="
echo "EC2 Docker Host Setup Complete!"
echo "========================================="
echo "Docker version: $(docker --version)"
echo "Docker Compose version: $(docker-compose --version)"
echo ""
echo "Running containers:"
docker ps --format "table {{.Names}}\t{{.Status}}"
echo "========================================="
