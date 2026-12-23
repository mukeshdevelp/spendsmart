locals {
  public_hostname = regex("^([^/]+)", trimprefix(trimprefix(var.public_base_url, "https://"), "http://"))[0]

  harbor_pull_secret_json = (
    var.use_ecr_images || var.harbor_dockerconfig_path == "" || !fileexists(var.harbor_dockerconfig_path)
    ? null
    : file(var.harbor_dockerconfig_path)
  )

  helm_values = {
    publicBaseUrl = var.public_base_url
    imagePullSecrets = var.use_ecr_images ? [] : [
      { name = "harbor-ldc-coe-regcred" }
    ]

    secrets = {
      create        = true
      encryptionKey = var.encryption_key
      cloudsentry = {
        create              = var.deploy_cloudsentry && var.create_cloudsentry_secrets
        geminiApiKey        = var.gemini_api_key
        awsAccessKeyId      = var.aws_access_key_id
        awsSecretAccessKey  = var.aws_secret_access_key
        awsRegion           = var.aws_region
        uniteconproApiKey   = var.uniteconpro_api_key
      }
    }

    keycloakRealm = {
      bootstrap  = var.keycloak_enabled
      name       = var.keycloak_realm
      clientId   = var.keycloak_client_id
      demoUser   = var.keycloak_demo_user
      demoPassword = var.keycloak_demo_password
    }

    global = {
      storageClass = var.storage_class
      security = {
        allowInsecureImages = true
      }
    }

    postgresql = {
      enabled = var.postgres_enabled
      auth = {
        username = var.postgres_username
        password = var.postgres_password
        database = var.postgres_database_name
      }
      primary = {
        persistence = {
          storageClass = var.storage_class
        }
      }
    }

    clickhouse = {
      enabled = var.clickhouse_enabled
      auth = {
        username = var.clickhouse_username
        password = var.clickhouse_password
        database = var.clickhouse_database_name
      }
      persistence = {
        storageClass = var.storage_class
      }
    }

    keycloak = {
      enabled = var.keycloak_enabled
      auth = {
        adminUser     = var.keycloak_admin_user
        adminPassword = var.keycloak_admin_password
      }
      externalDatabase = {
        password = var.postgres_password
      }
      extraEnvVars = [
        { name = "KC_PROXY_HEADERS", value = "xforwarded" },
        { name = "KC_HOSTNAME", value = local.public_hostname },
        { name = "KC_HOSTNAME_URL", value = var.public_base_url },
      ]
    }

    backend = {
      enabled = true
      image = {
        repository = var.backend_image_repository
        tag        = var.backend_image_tag
      }
    }

    frontend = {
      enabled = true
      image = {
        repository = var.frontend_image_repository
        tag        = var.frontend_image_tag
      }
      service = {
        type       = "NodePort"
        nodePort   = var.alb_target_port
      }
    }

    engine = {
      enabled = var.engine_enabled
      image = {
        repository = var.engine_image_repository
        tag        = var.engine_image_tag
      }
    }

    cloudsentry = {
      enabled = var.deploy_cloudsentry
      image = {
        repository = var.cloudsentry_image_repository
        tag        = var.cloudsentry_image_tag
      }
    }
  }
}

resource "kubernetes_namespace_v1" "apps" {
  count = var.enabled ? 1 : 0

  metadata {
    name = var.apps_namespace
  }
}

resource "kubernetes_annotations" "default_storage_class" {
  count = var.enabled ? 1 : 0

  api_version = "storage.k8s.io/v1"
  kind        = "StorageClass"
  force       = true

  metadata {
    name = var.storage_class
  }

  annotations = {
    "storageclass.kubernetes.io/is-default-class" = "true"
  }
}

resource "kubernetes_secret_v1" "harbor_pull" {
  count = var.enabled && !var.use_ecr_images && local.harbor_pull_secret_json != null ? 1 : 0

  metadata {
    name      = "harbor-ldc-coe-regcred"
    namespace = var.apps_namespace
  }

  type = "kubernetes.io/dockerconfigjson"

  data = {
    ".dockerconfigjson" = local.harbor_pull_secret_json
  }

  depends_on = [kubernetes_namespace_v1.apps]
}

resource "helm_release" "spendsmart" {
  count = var.enabled ? 1 : 0

  name       = var.helm_release_name
  chart      = var.chart_path
  namespace  = var.apps_namespace
  timeout    = 1200
  wait       = true
  atomic     = false
  max_history = 5

  values = [yamlencode(local.helm_values)]

  depends_on = [
    kubernetes_namespace_v1.apps,
    kubernetes_annotations.default_storage_class,
    kubernetes_secret_v1.harbor_pull,
  ]
}