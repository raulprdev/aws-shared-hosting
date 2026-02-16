# =============================================================================
# Grafana Cloud IAM User - Read-only access to CloudWatch
# =============================================================================
# This IAM user allows Grafana Cloud to read CloudWatch metrics.
# The access key is used in Grafana's CloudWatch data source configuration.
#
# Usage:
#   1. terraform apply
#   2. terraform output grafana_access_key_id
#   3. terraform output grafana_secret_access_key
#   4. Add credentials to Grafana Cloud: Connections > Data sources > CloudWatch
# =============================================================================

resource "aws_iam_user" "grafana_cloudwatch" {
  name = "grafana-cloudwatch-reader"
  path = "/service-accounts/"

  tags = merge(local.common_tags, {
    Purpose = "Grafana Cloud CloudWatch integration"
  })
}

resource "aws_iam_user_policy_attachment" "grafana_cloudwatch_readonly" {
  user       = aws_iam_user.grafana_cloudwatch.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
}

resource "aws_iam_access_key" "grafana_cloudwatch" {
  user = aws_iam_user.grafana_cloudwatch.name
}