# Let EKS nodes join and become schedulable before Helm installs PVC workloads.
resource "time_sleep" "wait_for_eks_nodes" {
  count = var.enabled ? 1 : 0

  create_duration = "${var.eks_node_schedule_wait_seconds}s"
}