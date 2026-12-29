# -----------------------------------------------------------------------------
# Repositório Amazon ECR para imagens Docker da SIAES API
# -----------------------------------------------------------------------------
resource "aws_ecr_repository" "siaes_api" {
  name                 = local.ecr_repo_name
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = local.common_tags
}

resource "aws_ecr_lifecycle_policy" "siaes_api" {
  repository = aws_ecr_repository.siaes_api.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Mantém apenas as últimas 10 imagens para controle de custos de armazenamento."
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
