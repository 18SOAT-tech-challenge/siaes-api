terraform {
  # Configuração parcial: bucket, key e region são informados via `-backend-config`
  # (arquivo backend.hcl local ou parâmetros da pipeline CI/CD).
  # Requer Terraform >= 1.10 para locking nativo no S3 sem DynamoDB.
  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}
