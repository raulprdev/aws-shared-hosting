# =============================================================================
# Shared Hosting Infrastructure - Multiple Sites on One Infrastructure
# =============================================================================
#
# This configuration hosts ALL your sites on shared infrastructure:
# - ONE VPC
# - ONE ALB (with host-based routing)
# - ONE EC2 instance (running multiple Docker containers)
# - ONE RDS instance (with multiple databases)
# - ONE EBS volume (with separate directories per site)
#
# Estimated cost: ~$70-90/month for ALL sites combined
#

terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # IMPORTANT: Change this bucket name to your own S3 bucket for state storage.
  # Create the bucket first using terraform/projects/terraform-backend/
  backend "s3" {
    bucket         = "your-terraform-state-bucket"  # <-- Replace with your bucket name
    key            = "shared-hosting/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
  }
}

# -----------------------------------------------------------------------------
# Provider Configuration
# -----------------------------------------------------------------------------

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "shared-hosting"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

# -----------------------------------------------------------------------------
# Local Variables - DEFINE YOUR SITES HERE
# -----------------------------------------------------------------------------

locals {
  project_name = "shared-hosting"

  common_tags = {
    Project     = local.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
  }

  # ==========================================================================
  # SITE CONFIGURATION
  # Sites are defined in terraform.tfvars
  # Secrets are auto-loaded from AWS Secrets Manager using {site_name}_{key} convention
  # ==========================================================================
  sites = [
    for site in var.sites : merge(site, {
      # Ensure builds is always a list
      builds = coalesce(site.builds, [])

      # Laravel APP_KEY from secrets (e.g., mysite_laravel_app_key)
      app_key = lookup(local.secrets, "${site.name}_laravel_app_key", "")

      # Auto-collect all env vars for this site from secrets
      # Filters keys starting with {site_name}_, strips prefix, converts to uppercase
      # Example: mysite_youtube_api_key -> YOUTUBE_API_KEY
      env_vars = {
        for key, value in local.secrets :
        upper(trimprefix(key, "${site.name}_")) => value
        if startswith(key, "${site.name}_") && key != "${site.name}_laravel_app_key"
      }
    })
  ]
}

# -----------------------------------------------------------------------------
# ACM Certificates - One per site (SNI)
# -----------------------------------------------------------------------------

resource "aws_acm_certificate" "sites" {
  for_each = { for site in local.sites : site.name => site }

  domain_name               = each.value.domains[0]
  subject_alternative_names = length(each.value.domains) > 1 ? slice(each.value.domains, 1, length(each.value.domains)) : []
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(local.common_tags, {
    Site = each.key
  })
}

# -----------------------------------------------------------------------------
# VPC Module
# -----------------------------------------------------------------------------

module "vpc" {
  source = "../../modules/vpc"

  project_name       = "shared-hosting"
  vpc_cidr           = var.vpc_cidr
  az_count           = 2
  enable_nat_gateway = false  # Save $32/month - not needed for this setup

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# Security Groups Module
# -----------------------------------------------------------------------------

module "security" {
  source = "../../modules/security"

  project_name      = "shared-hosting"
  vpc_id            = module.vpc.vpc_id
  ssh_allowed_cidrs = var.ssh_allowed_cidrs
  db_allowed_cidrs  = []

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# RDS Module - ONE database instance for ALL sites
# -----------------------------------------------------------------------------

module "rds" {
  source = "../../modules/rds"

  project_name       = "shared-hosting"
  subnet_ids         = module.vpc.private_subnet_ids
  security_group_ids = [module.security.rds_security_group_id]

  # Database configuration
  database_name   = "wordpress"  # Default DB, we'll create others via SQL
  master_username = local.db_credentials.username
  master_password = local.db_credentials.password

  # Instance sizing for multiple sites
  instance_class        = var.db_instance_class
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = 100

  # High availability (optional)
  multi_az              = var.db_multi_az
  backup_retention_days = 7

  tags = local.common_tags
}


# -----------------------------------------------------------------------------
# ECR Module - Container Registry for Custom Docker Images
# -----------------------------------------------------------------------------

module "ecr" {
  source = "../../modules/ecr"

  project_name = "shared-hosting"
  repositories = ["laravel-php", "wordpress", "nodejs"]

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# EC2 Module - ONE instance running ALL containers
# -----------------------------------------------------------------------------

module "ec2" {
  source = "../../modules/ec2-docker"

  project_name       = "shared-hosting"
  aws_region         = var.aws_region
  subnet_id          = module.vpc.public_subnet_ids[0]
  security_group_ids = [module.security.ec2_security_group_id]

  # Instance sizing for multiple sites
  instance_type       = var.ec2_instance_type
  root_volume_size    = var.ec2_volume_size
  ssh_public_key      = var.ssh_public_key
  allocate_elastic_ip = true

  # EBS data volume for site storage
  enable_ebs_data_volume = true
  ebs_data_size          = 50  # GB - sufficient for all sites with room to grow

  # RDS configuration (shared across all sites)
  rds_endpoint = module.rds.db_address
  rds_database = "wordpress"
  rds_username = local.db_credentials.username
  rds_password = local.db_credentials.password

  # Docker configuration - generated from template
  docker_compose_content = templatefile("${path.module}/docker-compose.yml.tpl", {
    sites        = local.sites
    db_host      = module.rds.db_address
    db_user      = local.db_credentials.username
    db_password  = local.db_credentials.password
    ecr_registry = module.ecr.registry_url
  })

  sites_config = local.sites

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# ALB Module - ONE load balancer for ALL sites
# -----------------------------------------------------------------------------

module "alb" {
  source = "../../modules/alb"

  project_name       = "shared-hosting"
  vpc_id             = module.vpc.vpc_id
  subnet_ids         = module.vpc.public_subnet_ids
  security_group_ids = [module.security.alb_security_group_id]

  target_instance_id  = module.ec2.instance_id
  register_targets    = true

  # Per-site certificates with SNI
  ssl_certificate_arn = aws_acm_certificate.sites[local.sites[0].name].arn
  additional_certificate_arns = [
    for site in slice(local.sites, 1, length(local.sites)) :
    aws_acm_certificate.sites[site.name].arn
  ]

  enable_https        = true
  enable_stickiness   = true

  # Multi-site routing - routes each domain to correct port
  sites = [for site in local.sites : {
    name              = site.name
    port              = site.port
    domains           = site.domains
    priority          = site.priority
    health_check_path = site.health_check_path
  }]

  tags = local.common_tags
}
