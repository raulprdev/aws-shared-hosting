# =============================================================================
# EC2 Docker Module - Variables
# =============================================================================

variable "project_name" {
  description = "Name of the project (used for resource naming)"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "subnet_id" {
  description = "Subnet ID to launch the instance in"
  type        = string
}

variable "security_group_ids" {
  description = "List of security group IDs"
  type        = list(string)
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.small"  # 2 vCPU, 2GB RAM - good for multiple small sites
}

variable "ami_id" {
  description = "AMI ID (leave empty for latest Amazon Linux 2023)"
  type        = string
  default     = ""
}

variable "root_volume_size" {
  description = "Root volume size in GB"
  type        = number
  default     = 30
}

variable "ssh_public_key" {
  description = "SSH public key for EC2 access (leave empty to disable SSH)"
  type        = string
  default     = ""
}

variable "allocate_elastic_ip" {
  description = "Allocate an Elastic IP for the instance"
  type        = bool
  default     = true
}

variable "enable_detailed_monitoring" {
  description = "Enable detailed CloudWatch monitoring"
  type        = bool
  default     = false
}


# ECR Configuration
variable "ecr_registry" {
  description = "ECR registry URL"
  type        = string
  default     = ""
}

# RDS Configuration
variable "rds_endpoint" {
  description = "RDS database endpoint"
  type        = string
}

variable "rds_database" {
  description = "RDS database name"
  type        = string
}

variable "rds_username" {
  description = "RDS master username"
  type        = string
  sensitive   = true
}

variable "rds_password" {
  description = "RDS master password"
  type        = string
  sensitive   = true
}

# Docker Configuration
variable "docker_compose_content" {
  description = "Content of docker-compose.yml file"
  type        = string
  sensitive   = true
}

variable "sites_config" {
  description = "Configuration for sites to deploy"
  type = list(object({
    name              = string
    type              = string
    port              = number
    domains           = list(string)
    priority          = number
    health_check_path = string
    db_name           = string
  }))
  default = []
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# EBS Data Volume Configuration
variable "enable_ebs_data_volume" {
  description = "Whether to create EBS data volume for site storage"
  type        = bool
  default     = false
}

variable "ebs_data_size" {
  description = "Size of EBS data volume in GB"
  type        = number
  default     = 50
}
