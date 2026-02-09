# =============================================================================
# Static Site Module - Variables
# =============================================================================

variable "site_name" {
  description = "Name of the static site (used for S3 bucket naming, must be globally unique)"
  type        = string
}

variable "domain_name" {
  description = "Primary domain name for the site (e.g., example.com)"
  type        = string
}

variable "alternative_domains" {
  description = "Additional domain names (e.g., www.example.com)"
  type        = list(string)
  default     = []
}

variable "default_root_object" {
  description = "Default file to serve (typically index.html)"
  type        = string
  default     = "index.html"
}

variable "price_class" {
  description = "CloudFront price class (PriceClass_100 = US/EU only, cheaper)"
  type        = string
  default     = "PriceClass_100"
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}