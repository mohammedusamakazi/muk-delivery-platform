output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "configure_kubectl" {
  description = "Command that points kubectl at the new cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "next_step" {
  description = "Hand the cluster to Argo CD (from the repository root)."
  value       = "./scripts/bootstrap.sh ${var.environment}"
}
