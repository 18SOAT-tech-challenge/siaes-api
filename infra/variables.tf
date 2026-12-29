variable "aws_region" {
  description = "Região AWS onde a infraestrutura será provisionada."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Nome base do projeto usado como prefixo nos recursos."
  type        = string
  default     = "siaes"
}

variable "environment" {
  description = "Identificador do ambiente (ex.: prod, dev, staging)."
  type        = string
  default     = "prod"
}

# -----------------------------------------------------------------------------
# Rede (VPC)
# -----------------------------------------------------------------------------
variable "vpc_cidr" {
  description = "Bloco CIDR da VPC dedicada."
  type        = string
  default     = "10.0.0.0/16"
}

# -----------------------------------------------------------------------------
# Kubernetes (Amazon EKS)
# -----------------------------------------------------------------------------
variable "eks_cluster_version" {
  description = "Versão do Kubernetes para o cluster Amazon EKS."
  type        = string
  default     = "1.31"
}

variable "eks_node_instance_types" {
  description = "Tipos de instância EC2 do Managed Node Group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "eks_node_capacity_type" {
  description = "Tipo de capacidade dos nodes EKS (ON_DEMAND ou SPOT)."
  type        = string
  default     = "ON_DEMAND"
}

variable "eks_node_min_size" {
  description = "Quantidade mínima de nodes no cluster EKS."
  type        = number
  default     = 1
}

variable "eks_node_desired_size" {
  description = "Quantidade desejada de nodes no cluster EKS."
  type        = number
  default     = 1
}

variable "eks_node_max_size" {
  description = "Quantidade máxima de nodes no cluster EKS."
  type        = number
  default     = 2
}

variable "eks_admin_principal_arns" {
  description = "Mapa opcional de ARNs IAM adicionais com permissão administrativa no cluster EKS (ex.: { local_admin = \"arn:aws:iam::123456789012:user/dev\" })."
  type        = map(string)
  default     = {}
}

# -----------------------------------------------------------------------------
# Banco de Dados (Amazon RDS PostgreSQL)
# -----------------------------------------------------------------------------
variable "db_name" {
  description = "Nome do banco de dados inicial criado no RDS."
  type        = string
  default     = "siaes_db"
}

variable "db_username" {
  description = "Usuário administrador do PostgreSQL no RDS."
  type        = string
  default     = "siaes_user"
}

variable "db_password" {
  description = "Senha do PostgreSQL. Quando nula, o Terraform gera uma senha aleatória compatível com Npgsql."
  type        = string
  default     = null
  sensitive   = true
}

variable "db_instance_class" {
  description = "Classe da instância do RDS PostgreSQL."
  type        = string
  default     = "db.t4g.micro"
}

variable "db_allocated_storage" {
  description = "Armazenamento inicial em GB para o RDS."
  type        = number
  default     = 20
}

variable "db_max_allocated_storage" {
  description = "Limite máximo de auto-scaling de armazenamento em GB para o RDS."
  type        = number
  default     = 50
}

variable "db_engine_version" {
  description = "Versão do PostgreSQL no RDS."
  type        = string
  default     = "16.4"
}

variable "db_multi_az" {
  description = "Habilita implantação Multi-AZ no RDS (desabilitado por padrão para controle de custos)."
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------
# Add-ons Helm
# -----------------------------------------------------------------------------
variable "metrics_server_chart_version" {
  description = "Versão do chart Helm do metrics-server."
  type        = string
  default     = "3.12.2"
}

variable "ingress_nginx_chart_version" {
  description = "Versão do chart Helm do ingress-nginx."
  type        = string
  default     = "4.12.0"
}
