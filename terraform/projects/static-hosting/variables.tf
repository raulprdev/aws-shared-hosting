# =============================================================================
# Static Hosting - Variables
# =============================================================================

variable "static_sites" {
  description = "List of static sites to host on S3 + CloudFront"
  type = list(object({
    name        = string  # Used for S3 bucket name (must be globally unique)
    domain      = string  # Primary domain
    price_class = optional(string, "PriceClass_100")  # CloudFront price class
  }))
}