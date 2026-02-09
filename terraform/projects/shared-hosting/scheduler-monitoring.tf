# =============================================================================
# Scheduler Health Monitoring (Optional)
# =============================================================================
# Monitors a scheduler container and alerts at 23:00 UTC if it's down,
# giving time to fix before scheduled tasks run.
#
# Enable by setting: scheduler_monitoring_site = "your-site-name"
#
# Components:
# - Lambda function: Checks scheduler health via SSM
# - EventBridge rule: Triggers Lambda daily at 23:00 UTC
# - SNS topic: Sends email alerts when scheduler is down
# =============================================================================

locals {
  scheduler_enabled = var.scheduler_monitoring_site != ""
}

# -----------------------------------------------------------------------------
# SNS Topic for Alerts
# -----------------------------------------------------------------------------

resource "aws_sns_topic" "scheduler_alerts" {
  count = local.scheduler_enabled ? 1 : 0
  name  = "scheduler-alerts"

  tags = merge(local.common_tags, {
    Purpose = "scheduler-monitoring"
  })
}

resource "aws_sns_topic_subscription" "scheduler_alert_email" {
  count     = local.scheduler_enabled ? 1 : 0
  topic_arn = aws_sns_topic.scheduler_alerts[0].arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# -----------------------------------------------------------------------------
# IAM Role for Lambda
# -----------------------------------------------------------------------------

resource "aws_iam_role" "scheduler_health_check_lambda" {
  count = local.scheduler_enabled ? 1 : 0
  name  = "${var.scheduler_monitoring_site}-scheduler-health-check-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "scheduler_health_check_lambda" {
  count = local.scheduler_enabled ? 1 : 0
  name  = "scheduler-health-check-policy"
  role  = aws_iam_role.scheduler_health_check_lambda[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:SendCommand"
        ]
        Resource = [
          "arn:aws:ssm:${var.aws_region}::document/AWS-RunShellScript",
          "arn:aws:ec2:${var.aws_region}:*:instance/${module.ec2.instance_id}"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "ssm:GetCommandInvocation"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "sns:Publish"
        ]
        Resource = [
          aws_sns_topic.scheduler_alerts[0].arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:${var.aws_region}:*:*"
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# Lambda Function
# -----------------------------------------------------------------------------

data "archive_file" "scheduler_health_check" {
  count       = local.scheduler_enabled ? 1 : 0
  type        = "zip"
  source_dir  = "${path.module}/lambda/scheduler-health-check"
  output_path = "${path.module}/lambda/scheduler-health-check.zip"
}

resource "aws_lambda_function" "scheduler_health_check" {
  count            = local.scheduler_enabled ? 1 : 0
  filename         = data.archive_file.scheduler_health_check[0].output_path
  source_code_hash = data.archive_file.scheduler_health_check[0].output_base64sha256
  function_name    = "${var.scheduler_monitoring_site}-scheduler-health-check"
  role             = aws_iam_role.scheduler_health_check_lambda[0].arn
  handler          = "index.handler"
  runtime          = "nodejs20.x"
  timeout          = 60
  memory_size      = 128

  environment {
    variables = {
      INSTANCE_ID     = module.ec2.instance_id
      SNS_TOPIC_ARN   = aws_sns_topic.scheduler_alerts[0].arn
      MAX_AGE_SECONDS = "300"
      SITE_NAME       = var.scheduler_monitoring_site
    }
  }

  tags = merge(local.common_tags, {
    Purpose = "scheduler-monitoring"
  })
}

resource "aws_cloudwatch_log_group" "scheduler_health_check" {
  count             = local.scheduler_enabled ? 1 : 0
  name              = "/aws/lambda/${var.scheduler_monitoring_site}-scheduler-health-check"
  retention_in_days = 14

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# EventBridge Rule - Trigger at 23:00 UTC daily
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "scheduler_health_check" {
  count               = local.scheduler_enabled ? 1 : 0
  name                = "${var.scheduler_monitoring_site}-scheduler-health-check"
  description         = "Check ${var.scheduler_monitoring_site} scheduler health daily at 23:00 UTC"
  schedule_expression = "cron(0 23 * * ? *)"

  tags = local.common_tags
}

resource "aws_cloudwatch_event_target" "scheduler_health_check" {
  count     = local.scheduler_enabled ? 1 : 0
  rule      = aws_cloudwatch_event_rule.scheduler_health_check[0].name
  target_id = "scheduler-health-check-lambda"
  arn       = aws_lambda_function.scheduler_health_check[0].arn
}

resource "aws_lambda_permission" "scheduler_health_check_eventbridge" {
  count         = local.scheduler_enabled ? 1 : 0
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.scheduler_health_check[0].function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.scheduler_health_check[0].arn
}
