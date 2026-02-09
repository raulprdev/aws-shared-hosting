# =============================================================================
# Static Hosting - S3 + CloudFront Sites
# =============================================================================
#
# This project hosts static sites on S3 with CloudFront CDN.
# Sites are configured in terraform.tfvars
#
# Cost estimate: ~$1-2/month per site (mostly CloudFront data transfer)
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
    key            = "static-hosting/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
  }
}

# CloudFront requires certificates in us-east-1
provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "static-hosting"
      Environment = "production"
      ManagedBy   = "terraform"
    }
  }
}

# -----------------------------------------------------------------------------
# Static Sites
# -----------------------------------------------------------------------------

module "static_site" {
  source   = "../../modules/static-site"
  for_each = { for site in var.static_sites : site.name => site }

  site_name   = "${each.value.name}-com"
  domain_name = each.value.domain
  price_class = each.value.price_class

  tags = {
    Site = each.value.name
  }
}

# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "sites" {
  description = "Static site details"
  value = {
    for name, site in module.static_site : name => {
      bucket_name                = site.bucket_name
      cloudfront_domain          = site.cloudfront_domain_name
      cloudfront_distribution_id = site.cloudfront_distribution_id
      certificate_validation     = site.certificate_validation_records
    }
  }
}

output "dns_instructions" {
  description = "Instructions for DNS configuration"
  value = join("\n", [
    for name, site in module.static_site : <<-EOT

    === ${name} (${var.static_sites[index(var.static_sites.*.name, name)].domain}) ===

    1. Certificate Validation (add CNAME, proxy DISABLED):
       Check the 'sites' output above for the exact validation records.

    2. After certificate is validated, point domain to CloudFront:
       Type: CNAME
       Name: ${var.static_sites[index(var.static_sites.*.name, name)].domain} (or @)
       Value: ${site.cloudfront_domain_name}
       Proxy: Can be enabled (orange cloud)

    3. Upload files to S3:
       aws s3 sync ~/Sites/${name}/ s3://${site.bucket_name}/ --exclude ".*" --exclude "docker/*"

    4. Invalidate CloudFront cache (after uploads):
       aws cloudfront create-invalidation --distribution-id ${site.cloudfront_distribution_id} --paths "/*"
    EOT
  ])
}
