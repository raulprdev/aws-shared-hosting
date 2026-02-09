# =============================================================================
# ECR Module - Outputs
# =============================================================================

output "repository_urls" {
  description = "Map of repository names to their URLs"
  value       = { for k, v in aws_ecr_repository.repos : k => v.repository_url }
}

output "registry_url" {
  description = "ECR registry URL (without repository name)"
  value       = length(aws_ecr_repository.repos) > 0 ? split("/", values(aws_ecr_repository.repos)[0].repository_url)[0] : ""
}

output "repository_arns" {
  description = "Map of repository names to their ARNs"
  value       = { for k, v in aws_ecr_repository.repos : k => v.arn }
}
