output "vpc_id" {
  description = "ID da VPC dedicada."
  value       = module.vpc.vpc_id
}

output "eks_cluster_name" {
  description = "Nome do cluster Amazon EKS."
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Endpoint público/privado da API do Kubernetes no EKS."
  value       = module.eks.cluster_endpoint
}

output "ecr_repository_url" {
  description = "URL do repositório Amazon ECR para push/pull da imagem Docker."
  value       = aws_ecr_repository.siaes_api.repository_url
}

output "rds_identifier" {
  description = "Identificador da instância RDS PostgreSQL."
  value       = module.rds.db_instance_identifier
}

output "rds_endpoint" {
  description = "Endpoint completo (host:porta) do Amazon RDS PostgreSQL."
  value       = module.rds.db_instance_endpoint
}

output "rds_address" {
  description = "Hostname do Amazon RDS PostgreSQL (sem porta)."
  value       = module.rds.db_instance_address
}

output "rds_port" {
  description = "Porta do Amazon RDS PostgreSQL."
  value       = module.rds.db_instance_port
}

output "rds_db_name" {
  description = "Nome do banco de dados inicial criado no RDS."
  value       = module.rds.db_instance_name
}

output "rds_username" {
  description = "Usuário administrador do banco RDS."
  value       = module.rds.db_instance_username
}

output "configure_kubectl_command" {
  description = "Comando para configurar o kubeconfig local apontando para este cluster EKS."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "get_ingress_url_command" {
  description = "Comando para consultar o DNS público do AWS NLB do NGINX Ingress Controller."
  value       = "kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'"
}
