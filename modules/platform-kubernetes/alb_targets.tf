data "aws_instances" "eks_nodes" {
  count = var.enabled ? 1 : 0

  filter {
    name   = "tag:eks:cluster-name"
    values = [var.eks_cluster_name]
  }

  filter {
    name   = "instance-state-name"
    values = ["running"]
  }
}

resource "aws_lb_target_group_attachment" "eks_frontend_nodeport" {
  for_each = var.enabled ? toset(data.aws_instances.eks_nodes[0].ids) : toset([])

  target_group_arn = var.alb_target_group_arn
  target_id        = each.value
  port             = var.alb_target_port

  depends_on = [helm_release.spendsmart]
}