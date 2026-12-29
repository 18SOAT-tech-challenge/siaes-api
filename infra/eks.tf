# -----------------------------------------------------------------------------
# Cluster Amazon EKS com Managed Node Group privado e EKS Access Entries
# -----------------------------------------------------------------------------
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = local.cluster_name
  cluster_version = var.eks_cluster_version

  # Permite acesso kubectl externo (CI/CD e máquina local) e comunicação interna privada.
  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true

  # Garante acesso admin automático para a identidade/role que cria o cluster.
  enable_cluster_creator_admin_permissions = true

  # Permite conceder acesso admin a usuários/roles adicionais (ex.: usuário IAM local).
  access_entries = {
    for name, arn in var.eks_admin_principal_arns : name => {
      principal_arn = arn
      policy_associations = {
        admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  cluster_addons = {
    coredns = {
      most_recent = true
    }
    kube-proxy = {
      most_recent = true
    }
    vpc-cni = {
      most_recent = true
    }
  }

  eks_managed_node_groups = {
    default = {
      name           = "${var.project_name}-nodes"
      instance_types = var.eks_node_instance_types
      capacity_type  = var.eks_node_capacity_type

      min_size     = var.eks_node_min_size
      desired_size = var.eks_node_desired_size
      max_size     = var.eks_node_max_size

      disk_size = 30
    }
  }

  tags = local.common_tags
}
