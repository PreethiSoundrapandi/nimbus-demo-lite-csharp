resource "google_identity_platform_config" "default" {
  project = var.project_id
  sign_in {
    email {
      enabled           = true
      password_required = true
    }
  }
  depends_on = [google_project_service.apis]
}
resource "google_service_account" "payment" { account_id = "${var.name_prefix}-payment" }
resource "google_service_account" "webhook" { account_id = "${var.name_prefix}-webhook" }
resource "google_service_account" "export" { account_id = "${var.name_prefix}-export" }
resource "google_project_iam_member" "cloudsql" {
  for_each = {
    payment = google_service_account.payment.email
    webhook = google_service_account.webhook.email
  }
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${each.value}"
}
resource "google_secret_manager_secret_iam_member" "payment_acquirer" {
  secret_id = google_secret_manager_secret.secrets["acquirer-api-key"].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.payment.email}"
}
resource "google_secret_manager_secret_iam_member" "payment_db_connection" {
  secret_id = google_secret_manager_secret.db_connection.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.payment.email}"
}
resource "google_secret_manager_secret_iam_member" "webhook_db_connection" {
  secret_id = google_secret_manager_secret.db_connection.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.webhook.email}"
}
resource "google_secret_manager_secret_iam_member" "webhook_hmac" {
  secret_id = google_secret_manager_secret.secrets["webhook-hmac"].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.webhook.email}"
}
resource "google_kms_crypto_key_iam_member" "payment_token_sign" {
  crypto_key_id = google_kms_crypto_key.token.id
  role          = "roles/cloudkms.signerVerifier"
  member        = "serviceAccount:${google_service_account.payment.email}"
}
resource "google_kms_crypto_key_iam_member" "payment_pq_sign" {
  crypto_key_id = google_kms_crypto_key.pq.id
  role          = "roles/cloudkms.signerVerifier"
  member        = "serviceAccount:${google_service_account.payment.email}"
}
resource "google_storage_bucket_iam_member" "payment_storage" {
  bucket = google_storage_bucket.data.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.payment.email}"
}
locals {
  images = {
    payment = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.containers.repository_id}/payment:latest"
    webhook = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.containers.repository_id}/webhook:latest"
    export  = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.containers.repository_id}/export:latest"
  }
}
resource "google_cloud_run_v2_service" "payment" {
  name     = "${var.name_prefix}-payment"
  location = var.region
  ingress  = var.domain_name == "" ? "INGRESS_TRAFFIC_ALL" : "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  template {
    service_account = google_service_account.payment.email
    volumes {
      name = "cloudsql"
      cloud_sql_instance { instances = [google_sql_database_instance.ledger.connection_name] }
    }
    containers {
      image = local.images.payment
      ports { container_port = 8080 }
      env {
        name  = "GCP_PROJECT"
        value = var.project_id
      }
      env {
        name  = "ACQUIRER_SECRET"
        value = google_secret_manager_secret.secrets["acquirer-api-key"].secret_id
      }
      env {
        name  = "TOKEN_KEY_VERSION"
        value = "${google_kms_crypto_key.token.id}/cryptoKeyVersions/1"
      }
      env {
        name  = "PQC_KEY_VERSION"
        value = "${google_kms_crypto_key.pq.id}/cryptoKeyVersions/1"
      }
      env {
        name = "DATABASE_URL"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_connection.secret_id
            version = "latest"
          }
        }
      }
      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }
    }
  }
  depends_on = [
    google_secret_manager_secret_version.acquirer,
    google_secret_manager_secret_version.db_connection,
    google_sql_user.app,
    google_project_iam_member.cloudsql["payment"],
    google_secret_manager_secret_iam_member.payment_acquirer,
    google_secret_manager_secret_iam_member.payment_db_connection,
    google_kms_crypto_key_iam_member.payment_token_sign,
    google_kms_crypto_key_iam_member.payment_pq_sign
  ]
}
resource "google_cloud_run_v2_service" "webhook" {
  name     = "${var.name_prefix}-webhook"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"
  template {
    service_account = google_service_account.webhook.email
    volumes {
      name = "cloudsql"
      cloud_sql_instance { instances = [google_sql_database_instance.ledger.connection_name] }
    }
    containers {
      image = local.images.webhook
      ports { container_port = 8080 }
      env {
        name  = "GCP_PROJECT"
        value = var.project_id
      }
      env {
        name  = "WEBHOOK_SECRET_NAME"
        value = google_secret_manager_secret.secrets["webhook-hmac"].secret_id
      }
      env {
        name = "DATABASE_URL"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_connection.secret_id
            version = "latest"
          }
        }
      }
      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }
    }
  }
  depends_on = [google_secret_manager_secret_version.webhook, google_secret_manager_secret_version.db_connection, google_sql_user.app, google_secret_manager_secret_iam_member.webhook_hmac, google_secret_manager_secret_iam_member.webhook_db_connection, google_project_iam_member.cloudsql["webhook"]]
}
resource "google_cloud_run_v2_service" "export" {
  name     = "${var.name_prefix}-quick-export"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"
  template {
    service_account = google_service_account.export.email
    containers {
      image = local.images.export
      ports { container_port = 8080 }
    }
  }
}
resource "google_cloud_run_v2_service_iam_member" "public_export" {
  name     = google_cloud_run_v2_service.export.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}
resource "google_cloud_run_v2_service_iam_member" "public_payment" {
  name     = google_cloud_run_v2_service.payment.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}
resource "google_cloud_run_v2_service_iam_member" "public_webhook" {
  name     = google_cloud_run_v2_service.webhook.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}
resource "google_service_account" "legacy_vm" {
  account_id   = "${var.name_prefix}-legacy-vm"
  display_name = "Nimbus legacy scan VM (no application roles)"
}
