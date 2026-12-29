variable "aws_region" {
  description = "Região AWS onde o bucket de state e o provedor OIDC serão configurados."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefixo de nomenclatura dos recursos do projeto."
  type        = string
  default     = "siaes"
}

variable "state_bucket_name" {
  description = "Nome globalmente único do bucket S3 que armazenará o Terraform remote state (.tfstate e .tflock)."
  type        = string
}

variable "github_repository" {
  description = "Repositório GitHub (org/repo) autorizado a assumir a IAM Role via OIDC."
  type        = string
  default     = "18SOAT-tech-challenge/SIAES_API"
}

variable "create_oidc_provider" {
  description = "Defina como false caso a conta AWS já possua o provedor OIDC token.actions.githubusercontent.com."
  type        = bool
  default     = true
}
