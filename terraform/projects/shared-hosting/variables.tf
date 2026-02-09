# =============================================================================
# Shared Hosting - Variables
# =============================================================================
#
# NOTE: Sensitive values (passwords, API keys) are now in AWS Secrets Manager
# See: secrets.tf for how they're loaded
#

# -----------------------------------------------------------------------------
# General
# -----------------------------------------------------------------------------

variable "environment" {
  description = "Environment (production, staging)"
  type        = string
  default     = "production"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

# -----------------------------------------------------------------------------
# Network
# -----------------------------------------------------------------------------

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "ssh_allowed_cidrs" {
  description = "CIDR blocks allowed to SSH (leave empty to use SSM only)"
  type        = list(string)
  default     = []
}

# -----------------------------------------------------------------------------
# Database (shared across all sites)
# -----------------------------------------------------------------------------
# Credentials are in Secrets Manager: shared-hosting/database

variable "db_instance_class" {
  description = "RDS instance class (t3.micro for 1-2 sites, t3.small for 3+ sites)"
  type        = string
  default     = "db.t3.small"
}

variable "db_allocated_storage" {
  description = "Database storage in GB"
  type        = number
  default     = 20
}

variable "db_multi_az" {
  description = "Enable Multi-AZ for high availability (+$25/month)"
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------
# EC2 (Docker Host for all sites)
# -----------------------------------------------------------------------------

variable "ec2_instance_type" {
  description = "EC2 instance type (t3.small for 2-3 sites, t3.medium for 4+ sites)"
  type        = string
  default     = "t3.small"
}

variable "ec2_volume_size" {
  description = "Root volume size in GB"
  type        = number
  default     = 30
}

variable "ssh_public_key" {
  description = "SSH public key (leave empty to use SSM only)"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Load Balancer
# -----------------------------------------------------------------------------

variable "ssl_certificate_arn" {
  description = "ARN of ACM certificate (legacy, now created per-site)"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Monitoring
# -----------------------------------------------------------------------------

variable "alert_email" {
  description = "Email address for CloudWatch and scheduler alerts"
  type        = string
}

variable "health_check_domain" {
  description = "Primary domain to monitor with Route 53 health check"
  type        = string
}

variable "scheduler_monitoring_site" {
  description = "Site name to monitor scheduler for (e.g., 'mysite'). Leave empty to disable scheduler monitoring."
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Sites Configuration
# -----------------------------------------------------------------------------

variable "sites" {
  description = "List of sites to host on this infrastructure"
  type = list(object({
    name              = string
    type              = string  # wordpress, laravel, php
    port              = number
    domains           = list(string)
    priority          = number
    health_check_path = string
    db_name           = optional(string)
    builds = optional(list(object({
      name        = string
      working_dir = string
      commands    = list(string)
      image       = string
      run         = string
    })), [])
  }))
}