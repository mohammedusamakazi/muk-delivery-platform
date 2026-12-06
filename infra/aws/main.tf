# Optional AWS target: one EKS cluster per environment (dev, stage, prod), each reconciled by its
# own Argo CD from this repository. Terraform builds the cluster only; Argo CD is bootstrapped with
# the same script as on kind (scripts/bootstrap.sh). CI validates this code and never applies it.

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "muk-${var.environment}"
  azs  = slice(data.aws_availability_zones.available.names, 0, 3)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.9.0"

  name = local.name
  cidr = "10.50.0.0/16"

  azs             = local.azs
  private_subnets = ["10.50.0.0/20", "10.50.16.0/20", "10.50.32.0/20"]
  public_subnets  = ["10.50.128.0/24", "10.50.129.0/24", "10.50.130.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = var.environment != "prod" # one NAT per AZ only where it matters

  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name               = local.name
  kubernetes_version = var.kubernetes_version

  endpoint_public_access                   = true
  enable_cluster_creator_admin_permissions = true

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  addons = {
    coredns    = {}
    kube-proxy = {}
    eks-pod-identity-agent = {
      before_compute = true
    }
    vpc-cni = {
      before_compute = true
    }
    # Volumes for the CloudNativePG databases, with a gp3 default StorageClass.
    aws-ebs-csi-driver = {
      configuration_values = jsonencode({ defaultStorageClass = { enabled = true } })
    }
  }

  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.node_instance_types
      min_size       = 2
      max_size       = var.node_count + 2
      desired_size   = var.node_count
    }
  }
}
