locals {
  public_hostname = regex("^([^/]+)", trimprefix(trimprefix(var.public_base_url, "https://"), "http://"))[0]

  harbor_pull_secret_json = (
    var.use_ecr_images || var.harbor_dockerconfig_path == "" || !fileexists(var.harbor_dockerconfig_path)
    ? null
    : file(var.harbor_dockerconfig_path)
  )

  # Skip Helm secret templates when TF_VAR_* are unset (2nd apply without sourcing ~/.bashrc).
  cloudsentry_secrets_create = (
    var.deploy_cloudsentry
    && var.create_cloudsentry_secrets
    && trimspace(var.gemini_api_key) != ""
    && trimspace(var.aws_access_key_id) != ""
    && trimspace(var.aws_secret_access_key) != ""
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
        create              = local.cloudsentry_secrets_create
        geminiApiKey        = var.gemini_api_key
        awsAccessKeyId      = var.aws_access_key_id
        awsSecretAccessKey  = var.aws_secret_access_key
        awsRegion           = var.aws_region
        uniteconproApiKey   = var.uniteconpro_api_key
      }
    }

    postInstallBootstrap = {
      enabled = var.keycloak_enabled || var.clickhouse_enabled
      image   = "curlimages/curl:8.5.0"
    }

    keycloakRealm = {
      name         = var.keycloak_realm
      clientId     = var.keycloak_client_id
      demoUser     = var.keycloak_demo_user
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
      shards         = 1
      replicaCount   = 1
      keeper = {
        enabled = false
      }
      zookeeper = {
        enabled = false
      }
      persistence = {
        storageClass = var.storage_class
      }
    }

    keycloak = {
      enabled = var.keycloak_enabled
      extraEnvVarsCM = "${var.helm_release_name}-keycloak-env"
      auth = {
        adminUser     = var.keycloak_admin_user
        adminPassword = var.keycloak_admin_password
      }
      externalDatabase = {
        password = var.postgres_password
      }
      server = {
        proxyHeaders        = "xforwarded"
        httpEnabled         = true
        hostnameStrict      = false
        hostnameStrictHttps = startswith(var.public_base_url, "https://")
      }
    }

    backend = {
      enabled                   = true
      waitForClickHouseDatabase = var.clickhouse_enabled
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
        type     = "NodePort"
        nodePort = var.alb_target_port
      }
      configMap = {
        data = {
          VITE_KEYCLOAK_CLIENT_ID = var.keycloak_client_id
          VITE_KEYCLOAK_REALM     = var.keycloak_realm
        }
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

  depends_on = [time_sleep.wait_for_eks_nodes]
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