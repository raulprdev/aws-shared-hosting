# =============================================================================
# Static Site Module - S3 + CloudFront
# =============================================================================
# Creates:
# - S3 bucket (private, for storing static files)
# - CloudFront distribution (CDN + HTTPS)
# - Origin Access Control (security: only CloudFront can read S3)
# - ACM certificate (free SSL)

terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_s3_bucket" "site" {
  bucket = var.site_name

  tags = merge(var.tags, {
    Name = var.site_name
  })
}

# Block ALL public access - CloudFront will access via OAC
resource "aws_s3_bucket_public_access_block" "site" {
  bucket = aws_s3_bucket.site.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------------
# Origin Access Control - Security link between CloudFront and S3
# -----------------------------------------------------------------------------
# This allows CloudFront to read from S3 without making the bucket public

resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "${var.site_name}-oac"
  description                       = "OAC for ${var.site_name}"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# S3 bucket policy - only allow CloudFront to read
resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudFrontServicePrincipal"
        Effect    = "Allow"
        Principal = {
          Service = "cloudfront.amazonaws.com"
        }
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.site.arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.site.arn
          }
        }
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# ACM Certificate - Free SSL for HTTPS
# -----------------------------------------------------------------------------
# Note: CloudFront requires certificates in us-east-1

resource "aws_acm_certificate" "site" {
  domain_name               = var.domain_name
  subject_alternative_names = var.alternative_domains
  validation_method         = "DNS"

  tags = merge(var.tags, {
    Name = "${var.site_name}-cert"
  })

  lifecycle {
    create_before_destroy = true
  }
}

# -----------------------------------------------------------------------------
# CloudFront Distribution - CDN + HTTPS termination
# -----------------------------------------------------------------------------

resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = var.default_root_object
  aliases             = concat([var.domain_name], var.alternative_domains)
  price_class         = var.price_class
  comment             = "CDN for ${var.domain_name}"

  # Origin: S3 bucket
  origin {
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_id                = "S3-${var.site_name}"
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  # Default behavior: serve static files
  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-${var.site_name}"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 3600      # 1 hour
    max_ttl                = 86400     # 24 hours
    compress               = true
  }

  # Custom error page: return index.html for 404 (useful for SPAs)
  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/${var.default_root_object}"
  }

  # No geo restrictions
  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # SSL certificate
  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate.site.arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  tags = merge(var.tags, {
    Name = "${var.site_name}-cdn"
  })

  # Wait for certificate to be validated before creating distribution
  depends_on = [aws_acm_certificate.site]
}
