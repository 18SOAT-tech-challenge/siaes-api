# Senha aleatória segura sem caracteres que quebram connection strings Npgsql (; = ' " @ / \)
resource "random_password" "db_password" {
  length           = 24
  special          = true
  override_special = "!#$%*()-_+[]"
}

# Security Group isolado: aceita PostgreSQL (5432) exclusivamente dos worker nodes do EKS
resource "aws_security_group" "rds" {
  name        = "${local.db_identifier}-sg"
  description = "Permite acesso TCP 5432 exclusivamente a partir dos worker nodes do EKS."
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "PostgreSQL from EKS worker nodes"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [module.eks.node_security_group_id]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${local.db_identifier}-sg"
  })
}

# -----------------------------------------------------------------------------
# Banco de Dados Gerenciado Amazon RDS PostgreSQL 16 (privado e criptografado)
# -----------------------------------------------------------------------------
module "rds" {
  source  = "terraform-aws-modules/rds/aws"
  version = "~> 6.10"

  identifier = local.db_identifier

  engine               = "postgres"
  engine_version       = var.db_engine_version
  family               = "postgres16"
  major_engine_version = "16"
  instance_class       = var.db_instance_class

  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_max_allocated_storage
  storage_encrypted     = true

  db_name  = var.db_name
  username = var.db_username
  password = coalesce(var.db_password, random_password.db_password.result)
  port     = 5432

  manage_master_user_password = false

  multi_az               = var.db_multi_az
  publicly_accessible    = false
  create_db_subnet_group = false
  db_subnet_group_name   = module.vpc.database_subnet_group_name
  vpc_security_group_ids = [aws_security_group.rds.id]

  parameters = [
    {
      name  = "rds.force_ssl"
      value = "1"
    }
  ]

  # Configurado para permitir `terraform destroy` limpo ao encerrar os testes/apresentação.
  backup_retention_period = 1
  skip_final_snapshot     = true
  deletion_protection     = false
  apply_immediately       = true

  tags = local.common_tags
}
