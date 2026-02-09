# Terraform - AWS Infrastructure

Infrastructure as Code for multi-site shared hosting on AWS.

## Architecture

```
                         ┌─────────────────┐
                         │   Cloudflare    │
                         │   (DNS/Proxy)   │
                         └────────┬────────┘
                                  │
┌─────────────────────────────────▼─────────────────────────────────┐
│                              VPC                                   │
│  ┌─────────────────────────────────────────────────────────────┐  │
│  │                    Public Subnets                            │  │
│  │  ┌─────────────────────────────────────────────────────┐    │  │
│  │  │              Application Load Balancer              │    │  │
│  │  │         (SSL termination, path routing)             │    │  │
│  │  └──────────────────────┬──────────────────────────────┘    │  │
│  └─────────────────────────┼───────────────────────────────────┘  │
│                            │                                       │
│  ┌─────────────────────────▼───────────────────────────────────┐  │
│  │                    Private Subnets                           │  │
│  │  ┌───────────────────┐          ┌───────────────────┐       │  │
│  │  │   EC2 (Docker)    │          │    RDS MySQL      │       │  │
│  │  │  ┌─────────────┐  │          │                   │       │  │
│  │  │  │ WordPress   │  │ ────────▶│  Multi-site DB    │       │  │
│  │  │  │ Laravel     │  │          │                   │       │  │
│  │  │  │ PHP sites   │  │          └───────────────────┘       │  │
│  │  │  └─────────────┘  │                                      │  │
│  │  │   + EBS Volume    │                                      │  │
│  │  └───────────────────┘                                      │  │
│  └─────────────────────────────────────────────────────────────┘  │
└───────────────────────────────────────────────────────────────────┘
```

## Modules

| Module | Purpose |
|--------|---------|
| `vpc` | VPC, subnets, internet gateway, NAT |
| `security` | Security groups for ALB, EC2, RDS |
| `alb` | Application Load Balancer, listeners, target groups |
| `ec2-docker` | EC2 instance with Docker, EBS volume, SSM access |
| `rds` | MySQL database instance |
| `ecr` | Container registry for custom Docker images |
| `static-site` | S3 + CloudFront for static sites |

## Projects

| Project | Description |
|---------|-------------|
| `shared-hosting` | Multi-site hosting (WordPress, Laravel, PHP) |
| `static-hosting` | Static sites via S3/CloudFront |
| `terraform-backend` | S3 bucket for Terraform state |

## Usage

```bash
cd terraform/projects/shared-hosting

# Initialize
terraform init

# Preview changes
terraform plan

# Apply changes
terraform apply

# View outputs
terraform output
```

## Adding a New Site

1. Edit `terraform.tfvars` - add site to the `sites` list:
   ```hcl
   sites = [
     # ... existing sites ...
     {
       name              = "newsite"
       type              = "wordpress"  # or "laravel", "php"
       port              = 8100
       domains           = ["newsite.com", "www.newsite.com"]
       priority          = 200
       health_check_path = "/health"
       db_name           = "newsite_db"
     },
   ]
   ```

2. Run `terraform apply`

3. Add DNS validation records in Cloudflare (from `terraform output`)

4. Run Ansible to deploy: `cd ansible && ansible-playbook playbooks/deploy.yml`

## State Management

Terraform state is stored remotely in S3 with DynamoDB locking:
- **Bucket**: `devops-terraform-state-*`
- **Lock Table**: `terraform-locks`

## Outputs

Key outputs available after apply:

| Output | Description |
|--------|-------------|
| `alb_dns_name` | ALB endpoint for DNS configuration |
| `ec2_instance_id` | Instance ID for SSM connections |
| `rds_endpoint` | Database connection endpoint |
| `ecr_registry` | ECR URL for Docker images |
| `site_certificate_statuses` | SSL certificate validation status |