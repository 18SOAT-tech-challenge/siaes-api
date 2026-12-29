output "tf_state_bucket_name" {
  description = "Nome do bucket S3 criado para o backend remoto do Terraform (configurar em GitHub Variable TF_STATE_BUCKET)."
  value       = aws_s3_bucket.terraform_state.id
}

output "github_actions_role_arn" {
  description = "ARN da IAM Role OIDC (configurar em GitHub Secret AWS_ROLE_ARN)."
  value       = aws_iam_role.github_actions_deploy.arn
}

output "oidc_provider_arn" {
  description = "ARN do provedor OIDC do GitHub Actions."
  value       = local.oidc_provider_arn
}

output "aws_account_id" {
  description = "ID da conta AWS onde o bootstrap foi aplicado."
  value       = data.aws_caller_identity.current.account_id
}
