# Ansible - Shared Hosting Deployment

Ansible playbooks for deploying Docker Compose services to the EC2 instance.

## Prerequisites

1. **Ansible installed**
   ```bash
   brew install ansible
   ```

2. **AWS Session Manager Plugin** (for SSM connection)
   ```bash
   brew install --cask session-manager-plugin
   ```

3. **AWS credentials configured**
   ```bash
   aws configure
   # Or use environment variables: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY
   ```

4. **Terraform applied** (infrastructure must exist)
   ```bash
   cd terraform/projects/shared-hosting
   terraform apply
   ```

## Usage

```bash
cd ansible

# Full deployment
ansible-playbook playbooks/deploy.yml

# Dry-run (see what would change, no actual changes)
ansible-playbook playbooks/deploy.yml --check

# Show file differences
ansible-playbook playbooks/deploy.yml --check --diff

# Only deploy specific parts
ansible-playbook playbooks/deploy.yml --tags docker
ansible-playbook playbooks/deploy.yml --tags nginx

# Verbose output (for debugging)
ansible-playbook playbooks/deploy.yml -v
ansible-playbook playbooks/deploy.yml -vvv  # Very verbose
```

## Tags

| Tag | What it does |
|-----|--------------|
| `docker` | Deploy docker-compose.yml and php-fpm config |
| `nginx` | Deploy nginx configs for all sites |
| `laravel` | Create Laravel storage directories |
| `setup` | Create required directories on EC2 |

## Directory Structure

```
ansible/
├── ansible.cfg                 # Ansible configuration
├── requirements.yml            # Required collections
├── inventory/
│   └── hosts.yml              # EC2 instance definition
├── playbooks/
│   └── deploy.yml             # Main deployment playbook
└── roles/
    └── shared_hosting_deploy/
        ├── defaults/main.yml   # Default variables
        ├── handlers/main.yml   # Restart/reload handlers
        ├── tasks/main.yml      # Deployment tasks
        ├── files/
        │   └── php-fpm-custom.conf
        └── templates/
            ├── docker-compose.yml.j2
            ├── nginx-wordpress.conf.j2
            ├── nginx-laravel.conf.j2
            ├── nginx-php.conf.j2
            └── partials/
                ├── _wordpress.yml.j2
                ├── _laravel.yml.j2
                └── _php.yml.j2
```

## How It Works

1. **Reads Terraform outputs** - Gets sites config, ECR registry, DB credentials
2. **Renders templates locally** - docker-compose.yml, nginx configs
3. **Copies to EC2 via SSM** - Secure, no SSH needed
4. **Runs docker-compose up** - Starts/updates containers
5. **Reloads nginx** - Applies new configs

## Adding a New Site

1. Add site to `terraform/projects/shared-hosting/terraform.tfvars`
2. Run `terraform apply`
3. Run `ansible-playbook playbooks/deploy.yml`

## Troubleshooting

### SSM Connection Failed
```bash
# Verify AWS credentials
aws sts get-caller-identity

# Verify instance is running
aws ec2 describe-instances --instance-ids i-0123456789abcdef0

# Test SSM connection directly
aws ssm start-session --target i-0123456789abcdef0
```

### Terraform Output Errors
```bash
# Ensure you're in the right directory
cd terraform/projects/shared-hosting
terraform output sites_config
```