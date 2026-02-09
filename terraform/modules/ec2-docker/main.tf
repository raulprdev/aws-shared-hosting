# =============================================================================
# EC2 Docker Module - Compute with Docker
# =============================================================================
# Creates an EC2 instance with Docker installed, ready to run containers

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
# Data Sources
# -----------------------------------------------------------------------------

# Latest Amazon Linux 2023 AMI
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# -----------------------------------------------------------------------------
# IAM Role for EC2
# -----------------------------------------------------------------------------

resource "aws_iam_role" "ec2" {
  name = "${var.project_name}-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

# Allow EC2 to pull from ECR
resource "aws_iam_role_policy_attachment" "ecr_read" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

# Allow SSM for remote management (instead of SSH)
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Allow CloudWatch logs
resource "aws_iam_role_policy_attachment" "cloudwatch" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# Custom policy for S3 access (for backups, deployments, sync operations)
resource "aws_iam_role_policy" "s3_access" {
  name = "${var.project_name}-ec2-s3-policy"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket",
          "s3:DeleteObject"
        ]
        Resource = [
          "arn:aws:s3:::${var.project_name}-*",
          "arn:aws:s3:::${var.project_name}-*/*",
          "arn:aws:s3:::devops-sync-*",
          "arn:aws:s3:::devops-sync-*/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:CreateBucket",
          "s3:DeleteBucket"
        ]
        Resource = [
          "arn:aws:s3:::devops-sync-*"
        ]
      }
    ]
  })
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${var.project_name}-ec2-profile"
  role = aws_iam_role.ec2.name
}

# -----------------------------------------------------------------------------
# Key Pair (optional - prefer SSM Session Manager)
# -----------------------------------------------------------------------------

resource "aws_key_pair" "main" {
  count      = var.ssh_public_key != "" ? 1 : 0
  key_name   = "${var.project_name}-key"
  public_key = var.ssh_public_key

  tags = var.tags
}

# -----------------------------------------------------------------------------
# EC2 Instance
# -----------------------------------------------------------------------------

resource "aws_instance" "main" {
  ami                    = var.ami_id != "" ? var.ami_id : data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = var.security_group_ids
  iam_instance_profile   = aws_iam_instance_profile.ec2.name
  key_name               = var.ssh_public_key != "" ? aws_key_pair.main[0].key_name : null

  # Root volume
  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true

    tags = merge(var.tags, {
      Name = "${var.project_name}-root"
    })
  }

  # User data script to install Docker (gzip compressed due to 16KB limit)
  user_data_base64 = base64gzip(templatefile("${path.module}/templates/user_data.sh", {
    project_name           = var.project_name
    docker_compose         = var.docker_compose_content
    aws_region             = var.aws_region
    ecr_registry           = var.ecr_registry
    rds_endpoint           = var.rds_endpoint
    rds_database           = var.rds_database
    rds_username           = var.rds_username
    rds_password           = var.rds_password
    sites_config           = jsonencode(var.sites_config)
    enable_ebs_data_volume = var.enable_ebs_data_volume
  }))

  # Enable detailed monitoring
  monitoring = var.enable_detailed_monitoring

  # Metadata options (IMDSv2)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tags = merge(var.tags, {
    Name = "${var.project_name}-ec2"
  })

  lifecycle {
    ignore_changes = [ami]  # Don't replace on AMI updates
  }
}

# -----------------------------------------------------------------------------
# Elastic IP (optional)
# -----------------------------------------------------------------------------

resource "aws_eip" "main" {
  count    = var.allocate_elastic_ip ? 1 : 0
  instance = aws_instance.main.id
  domain   = "vpc"

  tags = merge(var.tags, {
    Name = "${var.project_name}-eip"
  })
}

# -----------------------------------------------------------------------------
# EBS Data Volume (optional - for site storage)
# -----------------------------------------------------------------------------

resource "aws_ebs_volume" "data" {
  count = var.enable_ebs_data_volume ? 1 : 0

  availability_zone = aws_instance.main.availability_zone
  size              = var.ebs_data_size
  type              = "gp3"
  encrypted         = true

  # GP3 baseline performance (sufficient for our workload)
  iops       = 3000
  throughput = 125

  tags = merge(var.tags, {
    Name = "${var.project_name}-data"
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_volume_attachment" "data" {
  count = var.enable_ebs_data_volume ? 1 : 0

  device_name = "/dev/xvdf"
  volume_id   = aws_ebs_volume.data[0].id
  instance_id = aws_instance.main.id
}

# -----------------------------------------------------------------------------
# DLM Lifecycle Policy for EBS Backups
# -----------------------------------------------------------------------------

resource "aws_iam_role" "dlm_lifecycle" {
  count = var.enable_ebs_data_volume ? 1 : 0

  name = "${var.project_name}-dlm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "dlm.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "dlm_lifecycle" {
  count = var.enable_ebs_data_volume ? 1 : 0

  name = "${var.project_name}-dlm-policy"
  role = aws_iam_role.dlm_lifecycle[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ec2:CreateSnapshot",
          "ec2:CreateSnapshots",
          "ec2:DeleteSnapshot",
          "ec2:DescribeInstances",
          "ec2:DescribeVolumes",
          "ec2:DescribeSnapshots"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:CreateTags"
        ]
        Resource = "arn:aws:ec2:*::snapshot/*"
      }
    ]
  })
}

resource "aws_dlm_lifecycle_policy" "ebs_backup" {
  count = var.enable_ebs_data_volume ? 1 : 0

  description        = "Daily EBS backup for ${var.project_name}"
  execution_role_arn = aws_iam_role.dlm_lifecycle[0].arn
  state              = "ENABLED"

  policy_details {
    resource_types = ["VOLUME"]

    target_tags = {
      Name = "${var.project_name}-data"
    }

    schedule {
      name = "Daily snapshots"

      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["03:00"]  # 3 AM UTC (low-traffic time)
      }

      retain_rule {
        count = 7  # Keep 7 daily snapshots
      }

      tags_to_add = {
        SnapshotCreator = "DLM"
        Project         = var.project_name
      }

      copy_tags = true
    }
  }

  tags = var.tags
}
