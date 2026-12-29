data "aws_caller_identity" "current" {}

# -----------------------------------------------------------------------------
# S3 Bucket para Remote State (Terraform >= 1.10 com native use_lockfile = true)
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "terraform_state" {
  bucket = var.state_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------------
# GitHub Actions OIDC Provider (sem chaves estáticas AWS_ACCESS_KEY_ID)
# -----------------------------------------------------------------------------
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 0 : 1
  url   = "https://token.actions.githubusercontent.com"
}

locals {
  oidc_provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn
}

# -----------------------------------------------------------------------------
# IAM Role assumida pelo GitHub Actions (Terraform Infra + Deploy EKS/ECR)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "github_actions_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repository}:*"]
    }
  }
}

resource "aws_iam_role" "github_actions_deploy" {
  name               = "${var.project_name}-github-actions-deploy"
  description        = "Role OIDC utilizada pelo GitHub Actions para provisionar Terraform e realizar deploy no EKS."
  assume_role_policy = data.aws_iam_policy_document.github_actions_assume_role.json
}

# Acesso ao bucket S3 de state (inclui s3:DeleteObject para o arquivo .tflock)
data "aws_iam_policy_document" "terraform_state_access" {
  statement {
    sid       = "ListStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.terraform_state.arn]
  }

  statement {
    sid    = "ManageStateAndLockObjects"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject"
    ]
    resources = ["${aws_s3_bucket.terraform_state.arn}/*"]
  }
}

resource "aws_iam_role_policy" "terraform_state_access" {
  name   = "${var.project_name}-terraform-state-access"
  role   = aws_iam_role.github_actions_deploy.id
  policy = data.aws_iam_policy_document.terraform_state_access.json
}

# Permissões para provisionamento de VPC, EKS, RDS, ECR e addons via Terraform e CD
data "aws_iam_policy_document" "infra_and_deploy" {
  statement {
    sid    = "AllowInfrastructureProvisioningAndDeploy"
    effect = "Allow"
    actions = [
      "ec2:*",
      "eks:*",
      "rds:*",
      "ecr:*",
      "iam:*",
      "kms:*",
      "logs:*",
      "autoscaling:*",
      "elasticloadbalancing:*",
      "ssm:GetParameter",
      "sts:GetCallerIdentity"
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "infra_and_deploy" {
  name   = "${var.project_name}-infra-and-deploy"
  role   = aws_iam_role.github_actions_deploy.id
  policy = data.aws_iam_policy_document.infra_and_deploy.json
}
