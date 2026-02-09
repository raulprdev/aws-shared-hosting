# =============================================================================
# ALB Module - Outputs
# =============================================================================

output "alb_id" {
  description = "ID of the ALB"
  value       = aws_lb.main.id
}

output "alb_arn" {
  description = "ARN of the ALB"
  value       = aws_lb.main.arn
}

output "alb_dns_name" {
  description = "DNS name of the ALB"
  value       = aws_lb.main.dns_name
}

output "alb_zone_id" {
  description = "Zone ID of the ALB (for Route53 alias records)"
  value       = aws_lb.main.zone_id
}

output "http_listener_arn" {
  description = "ARN of the HTTP listener"
  value       = aws_lb_listener.http.arn
}

output "https_listener_arn" {
  description = "ARN of the HTTPS listener (if created)"
  value       = var.enable_https ? aws_lb_listener.https[0].arn : null
}

output "target_group_arn" {
  description = "ARN of the default target group"
  value       = aws_lb_target_group.main.arn
}

output "site_target_group_arns" {
  description = "ARNs of site-specific target groups"
  value       = { for k, v in aws_lb_target_group.sites : k => v.arn }
}

# -----------------------------------------------------------------------------
# ARN Suffixes for CloudWatch Metrics
# -----------------------------------------------------------------------------

output "alb_arn_suffix" {
  description = "ARN suffix of the ALB (for CloudWatch metrics)"
  value       = aws_lb.main.arn_suffix
}

output "target_group_arn_suffix" {
  description = "ARN suffix of the default target group (for CloudWatch metrics)"
  value       = aws_lb_target_group.main.arn_suffix
}

output "site_target_group_arn_suffixes" {
  description = "ARN suffixes of site-specific target groups (for CloudWatch metrics)"
  value       = { for k, v in aws_lb_target_group.sites : k => v.arn_suffix }
}
