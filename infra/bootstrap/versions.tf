terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = upper(var.project_name)
      Phase     = "fase-2"
      Component = "bootstrap"
      ManagedBy = "terraform"
    }
  }
}
