# =============================================================================
# ALB Module - Variables
# =============================================================================

variable "project_name" {
  description = "Name of the project (used for resource naming)"
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

variable "subnet_ids" {
  description = "List of subnet IDs for the ALB"
  type        = list(string)
}

variable "security_group_ids" {
  description = "List of security group IDs"
  type        = list(string)
}

variable "target_instance_id" {
  description = "EC2 instance ID to register with target group"
  type        = string
  default     = ""
}

variable "register_targets" {
  description = "Whether to register EC2 targets (set to true when EC2 is being created)"
  type        = bool
  default     = true
}

variable "ssl_certificate_arn" {
  description = "ARN of the SSL certificate (leave empty for HTTP only)"
  type        = string
  default     = ""
}

variable "additional_certificate_arns" {
  description = "Additional certificate ARNs for SNI support (multiple domains)"
  type        = list(string)
  default     = []
}

variable "enable_https" {
  description = "Whether to create HTTPS listener (set to true when ACM cert is being created)"
  type        = bool
  default     = true
}

variable "health_check_path" {
  description = "Path for health checks"
  type        = string
  default     = "/"
}

variable "enable_stickiness" {
  description = "Enable session stickiness"
  type        = bool
  default     = true
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on the ALB"
  type        = bool
  default     = false
}

variable "access_logs_bucket" {
  description = "S3 bucket for access logs (leave empty to disable)"
  type        = string
  default     = ""
}

# Multi-site configuration
variable "sites" {
  description = "Configuration for multiple sites behind the ALB"
  type = list(object({
    name              = string
    port              = number
    domains           = list(string)
    priority          = number
    health_check_path = string
  }))
  default = []
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}
