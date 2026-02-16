# =============================================================================
# EC2 Monitoring - CloudWatch Alarms
# =============================================================================

# SNS Topic for EC2 alerts
resource "aws_sns_topic" "ec2_alerts" {
  name = "shared-hosting-ec2-alerts"
}

# Email subscription for alerts
resource "aws_sns_topic_subscription" "ec2_alerts_email" {
  topic_arn = aws_sns_topic.ec2_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# -----------------------------------------------------------------------------
# CPU Utilization Alarm
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "shared-hosting-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300  # 5 minutes
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "EC2 CPU utilization is above 80% for 15 minutes"

  dimensions = {
    InstanceId = module.ec2.instance_id
  }

  alarm_actions = [aws_sns_topic.ec2_alerts.arn]
  ok_actions    = [aws_sns_topic.ec2_alerts.arn]

  tags = {
    Name        = "shared-hosting-cpu-high"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# -----------------------------------------------------------------------------
# Status Check Alarm (instance health)
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "status_check" {
  alarm_name          = "shared-hosting-status-check"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "StatusCheckFailed"
  namespace           = "AWS/EC2"
  period              = 300  # 5 minutes
  statistic           = "Maximum"
  threshold           = 0
  alarm_description   = "EC2 instance status check failed"

  dimensions = {
    InstanceId = module.ec2.instance_id
  }

  alarm_actions = [aws_sns_topic.ec2_alerts.arn]
  ok_actions    = [aws_sns_topic.ec2_alerts.arn]

  tags = {
    Name        = "shared-hosting-status-check"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# -----------------------------------------------------------------------------
# ALB Monitoring
# -----------------------------------------------------------------------------

# Note: HealthyHostCount alarm removed - it monitored the default target group
# which doesn't receive traffic (sites use port-specific target groups).
# Route 53 health check provides better external monitoring.

# Alert on high 5xx error rate from applications (aggregate)
resource "aws_cloudwatch_metric_alarm" "alb_5xx_errors" {
  alarm_name          = "${local.project_name}-alb-5xx-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 300
  statistic           = "Sum"
  threshold           = 10
  alarm_description   = "High number of 5xx errors from applications"

  dimensions = {
    LoadBalancer = module.alb.alb_arn_suffix
  }

  alarm_actions = [aws_sns_topic.ec2_alerts.arn]
  ok_actions    = [aws_sns_topic.ec2_alerts.arn]

  # No data = no errors = good
  treat_missing_data = "notBreaching"

  tags = {
    Name        = "${local.project_name}-alb-5xx-errors"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# -----------------------------------------------------------------------------
# Per-Site 5xx Error Alarms
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "site_5xx_errors" {
  for_each = module.alb.site_target_group_arn_suffixes

  alarm_name          = "${local.project_name}-${each.key}-5xx-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 300
  statistic           = "Sum"
  threshold           = 10
  alarm_description   = "High number of 5xx errors from ${each.key}"

  dimensions = {
    LoadBalancer = module.alb.alb_arn_suffix
    TargetGroup  = each.value
  }

  alarm_actions = [aws_sns_topic.ec2_alerts.arn]
  ok_actions    = [aws_sns_topic.ec2_alerts.arn]

  treat_missing_data = "notBreaching"

  tags = {
    Name        = "${local.project_name}-${each.key}-5xx-errors"
    Site        = each.key
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# -----------------------------------------------------------------------------
# RDS Monitoring
# -----------------------------------------------------------------------------

# Alert when database connections are high (possible leak)
resource "aws_cloudwatch_metric_alarm" "rds_connections_high" {
  alarm_name          = "${local.project_name}-rds-connections-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 100
  alarm_description   = "RDS connections above 100 - possible connection leak"

  dimensions = {
    DBInstanceIdentifier = module.rds.db_instance_id
  }

  alarm_actions      = [aws_sns_topic.ec2_alerts.arn]
  ok_actions         = [aws_sns_topic.ec2_alerts.arn]
  treat_missing_data = "notBreaching"

  tags = {
    Name        = "${local.project_name}-rds-connections-high"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# Alert when database storage is running low
resource "aws_cloudwatch_metric_alarm" "rds_storage_low" {
  alarm_name          = "${local.project_name}-rds-storage-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 5368709120  # 5 GB in bytes
  alarm_description   = "RDS free storage below 5 GB"

  dimensions = {
    DBInstanceIdentifier = module.rds.db_instance_id
  }

  alarm_actions      = [aws_sns_topic.ec2_alerts.arn]
  ok_actions         = [aws_sns_topic.ec2_alerts.arn]
  treat_missing_data = "notBreaching"

  tags = {
    Name        = "${local.project_name}-rds-storage-low"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# Alert when database CPU is consistently high
resource "aws_cloudwatch_metric_alarm" "rds_cpu_high" {
  alarm_name          = "${local.project_name}-rds-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "RDS CPU above 80% for 15 minutes"

  dimensions = {
    DBInstanceIdentifier = module.rds.db_instance_id
  }

  alarm_actions      = [aws_sns_topic.ec2_alerts.arn]
  ok_actions         = [aws_sns_topic.ec2_alerts.arn]
  treat_missing_data = "notBreaching"

  tags = {
    Name        = "${local.project_name}-rds-cpu-high"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# -----------------------------------------------------------------------------
# CloudWatch Dashboard
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.project_name}-overview"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "EC2 CPU Utilization"
          region = var.aws_region
          metrics = [
            ["AWS/EC2", "CPUUtilization", "InstanceId", module.ec2.instance_id]
          ]
          period = 300
          stat   = "Average"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "ALB Request Count"
          region = var.aws_region
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", module.alb.alb_arn_suffix]
          ]
          period = 300
          stat   = "Sum"
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "ALB Response Time (p95)"
          region = var.aws_region
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", module.alb.alb_arn_suffix]
          ]
          period = 300
          stat   = "p95"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "RDS Connections"
          region = var.aws_region
          metrics = [
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", module.rds.db_instance_id]
          ]
          period = 300
          stat   = "Average"
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 12
        height = 6
        properties = {
          title  = "RDS CPU Utilization"
          region = var.aws_region
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", module.rds.db_instance_id]
          ]
          period = 300
          stat   = "Average"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 12
        width  = 12
        height = 6
        properties = {
          title  = "ALB HTTP 5xx Errors"
          region = var.aws_region
          metrics = [
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", module.alb.alb_arn_suffix]
          ]
          period = 300
          stat   = "Sum"
        }
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# Route 53 Health Check (External Monitoring)
# -----------------------------------------------------------------------------

resource "aws_route53_health_check" "main_site" {
  fqdn              = var.health_check_domain
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"  # Use lightweight endpoint, NOT homepage!
  failure_threshold = 3
  request_interval  = 30

  tags = {
    Name        = "${local.project_name}-main-site-health"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

resource "aws_cloudwatch_metric_alarm" "main_site_health" {
  alarm_name          = "${local.project_name}-main-site-down"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "HealthCheckStatus"
  namespace           = "AWS/Route53"
  period              = 60
  statistic           = "Minimum"
  threshold           = 1
  alarm_description   = "Main site (${var.health_check_domain}) is not responding"

  dimensions = {
    HealthCheckId = aws_route53_health_check.main_site.id
  }

  alarm_actions = [aws_sns_topic.ec2_alerts.arn]
  ok_actions    = [aws_sns_topic.ec2_alerts.arn]

  tags = {
    Name        = "${local.project_name}-main-site-down"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}