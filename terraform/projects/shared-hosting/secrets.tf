# =============================================================================
# Secrets Manager - Read secrets from AWS Secrets Manager
# =============================================================================
#
# All secrets are stored in a single consolidated secret with naming convention:
#   - db_username, db_password (shared database credentials)
#   - {site_name}_{key_name} (site-specific keys like laravel_app_key, youtube_api_key)
#
# To add a new secret for a site:
#   1. Add it to AWS Secrets Manager: aws secretsmanager update-secret ...
#   2. Use naming: {site_name}_{key_name} (e.g., mysite_anthropic_key)
#   3. No Terraform changes needed - it will be auto-included in env_vars
#

# -----------------------------------------------------------------------------
# Data Source - Read consolidated secrets
# -----------------------------------------------------------------------------

data "aws_secretsmanager_secret_version" "secrets" {
  secret_id = "shared-hosting/secrets"
}

# -----------------------------------------------------------------------------
# Local values - Parse and organize secrets
# -----------------------------------------------------------------------------

locals {
  # Parse the JSON secret
  secrets = jsondecode(data.aws_secretsmanager_secret_version.secrets.secret_string)

  # Database credentials (shared across all sites)
  db_credentials = {
    username = local.secrets.db_username
    password = local.secrets.db_password
  }
}