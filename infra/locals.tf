locals {
  cluster_name  = "${var.project_name}-${var.environment}-eks"
  db_identifier = "${var.project_name}-${var.environment}-postgres"
  ecr_repo_name = "${var.project_name}-api"

  common_tags = {
    Project     = upper(var.project_name)
    Environment = var.environment
    Phase       = "fase-2"
    ManagedBy   = "terraform"
  }
}
