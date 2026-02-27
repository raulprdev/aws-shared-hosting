# -----------------------------------------------------------------------------
# GitHub Actions IAM - For CI/CD deployments
# -----------------------------------------------------------------------------

resource "aws_iam_user" "github_actions" {
  name = "${local.project_name}-github-actions"
  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# Deploy Bucket - Permanent bucket for CI/CD artifacts
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "deploy" {
  bucket = "${local.project_name}-deploy"
  tags   = local.common_tags
}

resource "aws_s3_bucket_lifecycle_configuration" "deploy" {
  bucket = aws_s3_bucket.deploy.id

  rule {
    id     = "cleanup-old-artifacts"
    status = "Enabled"

    filter {}

    expiration {
      days = 1
    }
  }
}

resource "aws_s3_bucket_policy" "deploy" {
  bucket = aws_s3_bucket.deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "GitHubActionsUpload"
        Effect    = "Allow"
        Principal = { AWS = aws_iam_user.github_actions.arn }
        Action    = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject", "s3:ListBucket"]
        Resource  = [aws_s3_bucket.deploy.arn, "${aws_s3_bucket.deploy.arn}/*"]
      },
      {
        Sid       = "EC2Download"
        Effect    = "Allow"
        Principal = { AWS = module.ec2.instance_role_arn }
        Action    = ["s3:GetObject", "s3:ListBucket"]
        Resource  = [aws_s3_bucket.deploy.arn, "${aws_s3_bucket.deploy.arn}/*"]
      }
    ]
  })
}

resource "aws_iam_user_policy" "github_actions_deploy" {
  name = "${local.project_name}-deploy-policy"
  user = aws_iam_user.github_actions.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3DeployBucket"
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.deploy.arn,
          "${aws_s3_bucket.deploy.arn}/*"
        ]
      },
      {
        Sid    = "SSMSendCommand"
        Effect = "Allow"
        Action = ["ssm:SendCommand"]
        Resource = [
          "arn:aws:ec2:${var.aws_region}:${data.aws_caller_identity.current.account_id}:instance/${module.ec2.instance_id}",
          "arn:aws:ssm:${var.aws_region}::document/AWS-RunShellScript"
        ]
      },
      {
        Sid      = "SSMGetCommandInvocation"
        Effect   = "Allow"
        Action   = ["ssm:GetCommandInvocation"]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_access_key" "github_actions" {
  user = aws_iam_user.github_actions.name
}

# -----------------------------------------------------------------------------
# Outputs for GitHub Secrets
# -----------------------------------------------------------------------------

output "github_actions_access_key_id" {
  value       = aws_iam_access_key.github_actions.id
  description = "AWS Access Key ID for GitHub Actions"
}

output "github_actions_secret_access_key" {
  value       = aws_iam_access_key.github_actions.secret
  sensitive   = true
  description = "AWS Secret Access Key for GitHub Actions"
}