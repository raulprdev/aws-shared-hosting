# =============================================================================
# ALB Module - Application Load Balancer
# =============================================================================
# Creates an ALB with HTTPS support and multiple target groups for sites

terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# -----------------------------------------------------------------------------
# Application Load Balancer
# -----------------------------------------------------------------------------

resource "aws_lb" "main" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = var.security_group_ids
  subnets            = var.subnet_ids

  enable_deletion_protection = var.enable_deletion_protection

  # Access logs (optional)
  dynamic "access_logs" {
    for_each = var.access_logs_bucket != "" ? [1] : []
    content {
      bucket  = var.access_logs_bucket
      prefix  = "${var.project_name}-alb"
      enabled = true
    }
  }

  tags = merge(var.tags, {
    Name = "${var.project_name}-alb"
  })
}

# -----------------------------------------------------------------------------
# Target Group (default)
# -----------------------------------------------------------------------------

resource "aws_lb_target_group" "main" {
  name     = "${var.project_name}-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    enabled             = true
    healthy_threshold   = 2
    interval            = 30
    matcher             = "200,301,302"
    path                = var.health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 5
    unhealthy_threshold = 3
  }

  stickiness {
    type            = "lb_cookie"
    cookie_duration = 86400
    enabled         = var.enable_stickiness
  }

  tags = merge(var.tags, {
    Name = "${var.project_name}-tg"
  })
}

# Register EC2 instance with target group
resource "aws_lb_target_group_attachment" "main" {
  count            = var.register_targets ? 1 : 0
  target_group_arn = aws_lb_target_group.main.arn
  target_id        = var.target_instance_id
  port             = 80
}

# -----------------------------------------------------------------------------
# HTTP Listener (redirects to HTTPS)
# -----------------------------------------------------------------------------

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = var.enable_https ? "redirect" : "forward"

    dynamic "redirect" {
      for_each = var.enable_https ? [1] : []
      content {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }

    # Forward if no SSL certificate
    target_group_arn = var.enable_https ? null : aws_lb_target_group.main.arn
  }
}

# -----------------------------------------------------------------------------
# HTTPS Listener (if certificate provided)
# -----------------------------------------------------------------------------

resource "aws_lb_listener" "https" {
  count             = var.enable_https ? 1 : 0
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.ssl_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.main.arn
  }
}

# -----------------------------------------------------------------------------
# Additional Certificates for SNI (Server Name Indication)
# -----------------------------------------------------------------------------

resource "aws_lb_listener_certificate" "additional" {
  for_each = var.enable_https ? toset(var.additional_certificate_arns) : toset([])

  listener_arn    = aws_lb_listener.https[0].arn
  certificate_arn = each.value
}

# -----------------------------------------------------------------------------
# Additional Target Groups (for multiple sites)
# -----------------------------------------------------------------------------

resource "aws_lb_target_group" "sites" {
  for_each = { for site in var.sites : site.name => site }

  # Max 32 chars - use short prefix + truncated site name (replace underscores with hyphens)
  name     = "sh-${substr(replace(each.value.name, "_", "-"), 0, 25)}-tg"
  port     = each.value.port
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    enabled             = true
    healthy_threshold   = 2
    interval            = 30
    matcher             = "200,301,302"
    path                = each.value.health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 5
    unhealthy_threshold = 3
  }

  tags = merge(var.tags, {
    Name = "sh-${each.value.name}-tg"
    Site = each.value.name
  })
}

# Register EC2 with site target groups
resource "aws_lb_target_group_attachment" "sites" {
  for_each = var.register_targets ? { for site in var.sites : site.name => site } : {}

  target_group_arn = aws_lb_target_group.sites[each.key].arn
  target_id        = var.target_instance_id
  port             = each.value.port
}

# -----------------------------------------------------------------------------
# Listener Rules (host-based routing for multiple sites)
# -----------------------------------------------------------------------------

resource "aws_lb_listener_rule" "sites_https" {
  for_each = var.enable_https ? { for site in var.sites : site.name => site } : {}

  listener_arn = aws_lb_listener.https[0].arn
  priority     = each.value.priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.sites[each.key].arn
  }

  condition {
    host_header {
      values = each.value.domains
    }
  }
}

resource "aws_lb_listener_rule" "sites_http" {
  for_each = var.enable_https ? {} : { for site in var.sites : site.name => site }

  listener_arn = aws_lb_listener.http.arn
  priority     = each.value.priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.sites[each.key].arn
  }

  condition {
    host_header {
      values = each.value.domains
    }
  }
}
