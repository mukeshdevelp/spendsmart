# Register each node group's ASG with the ALB target group — new instances auto-attach (single apply).
resource "aws_autoscaling_attachment" "eks_frontend_nodeport" {
  for_each = var.enabled ? var.eks_node_autoscaling_groups : {}

  autoscaling_group_name = each.value
  lb_target_group_arn    = var.alb_target_group_arn

  depends_on = [helm_release.spendsmart]
}