terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

resource "terraform_data" "kubernetes_workloads" {
  count = var.enabled ? 1 : 0

  triggers_replace = {
    bundle = nonsensitive(sha256(jsonencode({
      postgres_enabled   = var.postgres_enabled
      clickhouse_enabled = var.clickhouse_enabled
      keycloak_enabled   = var.keycloak_enabled
      backend_image      = "${var.backend_image_repository}:${var.backend_image_tag}"
      frontend_image     = "${var.frontend_image_repository}:${var.frontend_image_tag}"
      harbor_config      = var.harbor_dockerconfig_path != "" && fileexists(var.harbor_dockerconfig_path) ? filesha256(var.harbor_dockerconfig_path) : "none"
      chart_branch       = var.helm_chart_branch
      deploy_cloudsentry = var.deploy_cloudsentry
      engine_enabled     = var.engine_enabled
    })))
  }

  provisioner "local-exec" {
    when        = create
    interpreter = ["/bin/bash", "-c"]
    command     = <<-EOT
      set -Eeuo pipefail
      export AWS_REGION='${var.aws_region}'
      export EKS_CLUSTER_NAME='${var.eks_cluster_name}'
      export NAMESPACE='${var.apps_namespace}'
      export POSTGRES_USERNAME='${var.postgres_username}'
      export POSTGRES_DATABASE='${var.postgres_database_name}'
      export KEYCLOAK_DATABASE='${var.keycloak_database_name}'
      export DEPLOY_POSTGRES='${var.postgres_enabled}'
      export DEPLOY_CLICKHOUSE='${var.clickhouse_enabled}'
      export DEPLOY_KEYCLOAK='${var.keycloak_enabled}'
      export BACKEND_IMAGE_REPOSITORY='${var.backend_image_repository}'
      export BACKEND_IMAGE_TAG='${var.backend_image_tag}'
      export FRONTEND_IMAGE_REPOSITORY='${var.frontend_image_repository}'
      export FRONTEND_IMAGE_TAG='${var.frontend_image_tag}'
      export DEPLOY_CLOUDSENTRY='${var.deploy_cloudsentry}'
      export ENGINE_ENABLED='${var.engine_enabled}'
      export VITE_KEYCLOAK_REALM='${var.keycloak_realm}'
      export VITE_KEYCLOAK_CLIENT_ID='${var.keycloak_client_id}'
      export VITE_KEYCLOAK_URL='http://spendsmart-keycloak.${var.apps_namespace}.svc.cluster.local:8080'
      export CHART_BRANCH='${var.helm_chart_branch}'
      export HELM_RELEASE='${var.helm_release_name}'
      ${var.harbor_dockerconfig_path != "" ? "export HARBOR_DOCKERCONFIG_PATH='${var.harbor_dockerconfig_path}'" : ""}
      '${var.repo_root}/scripts/deploy-databases.sh'
      '${var.repo_root}/scripts/deploy-app.sh'
    EOT

    environment = {
      POSTGRES_PASSWORD       = var.postgres_password
      CLICKHOUSE_PASSWORD     = var.clickhouse_password
      KEYCLOAK_ADMIN_PASSWORD = var.keycloak_admin_password
    }
  }
}