# =============================================================================
# Shared Hosting - Outputs
# =============================================================================

# -----------------------------------------------------------------------------
# Network
# -----------------------------------------------------------------------------

output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

# -----------------------------------------------------------------------------
# Database
# -----------------------------------------------------------------------------

output "rds_endpoint" {
  description = "RDS database endpoint (use this in wp-config.php)"
  value       = module.rds.db_endpoint
}

output "rds_address" {
  description = "RDS database hostname"
  value       = module.rds.db_address
}

# -----------------------------------------------------------------------------
# EC2
# -----------------------------------------------------------------------------

output "ec2_instance_id" {
  description = "ID of the EC2 instance"
  value       = module.ec2.instance_id
}

output "ec2_public_ip" {
  description = "Elastic IP of the EC2 instance"
  value       = module.ec2.public_ip
}

# -----------------------------------------------------------------------------
# Load Balancer
# -----------------------------------------------------------------------------

output "alb_dns_name" {
  description = "DNS name of the ALB (point your domains here)"
  value       = module.alb.alb_dns_name
}

output "alb_zone_id" {
  description = "Zone ID of the ALB (for Route53 alias records)"
  value       = module.alb.alb_zone_id
}

# -----------------------------------------------------------------------------
# Connection Commands
# -----------------------------------------------------------------------------

output "ssm_connect_command" {
  description = "Command to connect via SSM Session Manager"
  value       = "aws ssm start-session --target ${module.ec2.instance_id} --region ${var.aws_region}"
}

output "db_tunnel_command" {
  description = "Command to create database tunnel via SSM"
  value       = <<-EOT
    aws ssm start-session \
      --target ${module.ec2.instance_id} \
      --document-name AWS-StartPortForwardingSessionToRemoteHost \
      --parameters '{"host":["${module.rds.db_address}"],"portNumber":["3306"],"localPortNumber":["3306"]}'
  EOT
}

# -----------------------------------------------------------------------------
# ACM Certificate Validation (Per-Site)
# -----------------------------------------------------------------------------

output "site_certificate_validation_records" {
  description = "DNS CNAME records to add in Cloudflare for each site's certificate"
  value = {
    for site_name, cert in aws_acm_certificate.sites : site_name => {
      for dvo in cert.domain_validation_options : dvo.domain_name => {
        name   = dvo.resource_record_name
        type   = dvo.resource_record_type
        value  = dvo.resource_record_value
        note   = "Add this CNAME in Cloudflare with proxy DISABLED (gray cloud)"
      }
    }
  }
}

output "site_certificate_statuses" {
  description = "Status of each site's certificate (should be ISSUED after DNS validation)"
  value = {
    for site_name, cert in aws_acm_certificate.sites : site_name => cert.status
  }
}

# -----------------------------------------------------------------------------
# DNS Configuration
# -----------------------------------------------------------------------------

output "dns_configuration" {
  description = "DNS records to create for each site"
  value       = <<-EOT

    Configure DNS for each site (in GoDaddy or Route53):

    Option A - CNAME (for www subdomain):
      www.yourdomain.com  CNAME  ${module.alb.alb_dns_name}

    Option B - Route53 Alias (for apex domain):
      yourdomain.com  A  Alias to ${module.alb.alb_dns_name}

    ALB DNS: ${module.alb.alb_dns_name}

  EOT
}

# -----------------------------------------------------------------------------
# Sites Summary
# -----------------------------------------------------------------------------

output "sites_summary" {
  description = "Summary of configured sites"
  value = {
    for site in local.sites : site.name => {
      domains = site.domains
      port    = site.port
      db_name = site.db_name
    }
  }
}

# -----------------------------------------------------------------------------
# Deployment Outputs (for deploy.sh and Ansible)
# -----------------------------------------------------------------------------

# Legacy output for deploy.sh (will be removed after Ansible migration)
output "docker_compose_content" {
  description = "Rendered docker-compose.yml content for Docker Compose deployment"
  value = templatefile("${path.module}/docker-compose.yml.tpl", {
    sites        = local.sites
    db_host      = module.rds.db_address
    db_user      = local.db_credentials.username
    db_password  = local.db_credentials.password
    ecr_registry = module.ecr.registry_url
  })
  sensitive = true
}

# Full sites configuration for Ansible
output "sites_config" {
  description = "Complete sites configuration for Ansible deployment"
  value = [
    for site in local.sites : {
      name     = site.name
      type     = site.type
      port     = site.port
      domains  = site.domains
      db_name  = site.db_name
      app_key  = site.app_key
      env_vars = site.env_vars
      builds   = site.builds
    }
  ]
  sensitive = true  # Contains app_key and env_vars with secrets
}

# ECR registry URL for Ansible
output "ecr_registry" {
  description = "ECR registry URL for Docker images"
  value       = module.ecr.registry_url
}

# Database credentials for Ansible (structured)
output "db_credentials" {
  description = "Database credentials for Ansible deployment"
  value = {
    host     = module.rds.db_address
    username = local.db_credentials.username
    password = local.db_credentials.password
  }
  sensitive = true
}

# -----------------------------------------------------------------------------
# Grafana Cloud Integration
# -----------------------------------------------------------------------------

output "grafana_access_key_id" {
  description = "IAM access key ID for Grafana CloudWatch integration"
  value       = aws_iam_access_key.grafana_cloudwatch.id
}

output "grafana_secret_access_key" {
  description = "IAM secret access key for Grafana CloudWatch integration"
  value       = aws_iam_access_key.grafana_cloudwatch.secret
  sensitive   = true
}
