resource "google_kms_key_ring" "main" {
  name       = "${var.name_prefix}-keyring"
  location   = var.region
  depends_on = [google_project_service.apis]
}
resource "google_kms_crypto_key" "data" {
  name            = "data-aes256"
  key_ring        = google_kms_key_ring.main.id
  purpose         = "ENCRYPT_DECRYPT"
  rotation_period = "7776000s"
}
resource "google_kms_crypto_key" "token" {
  name     = "token-ecdsa-p256"
  key_ring = google_kms_key_ring.main.id
  purpose  = "ASYMMETRIC_SIGN"
  version_template { algorithm = "EC_SIGN_P256_SHA256" }
}
resource "google_kms_crypto_key" "partner_rsa" {
  name     = "partner-rsa2048"
  key_ring = google_kms_key_ring.main.id
  purpose  = "ASYMMETRIC_SIGN"
  version_template { algorithm = "RSA_SIGN_PKCS1_2048_SHA256" }
}
resource "google_kms_crypto_key" "pq" {
  name     = "pq-ml-dsa-65"
  key_ring = google_kms_key_ring.main.id
  purpose  = "ASYMMETRIC_SIGN"
  version_template { algorithm = "PQ_SIGN_ML_DSA_65" }
}
resource "random_password" "db" {
  length  = 32
  special = true
}
resource "random_password" "acquirer" {
  length  = 48
  special = false
}
resource "random_password" "webhook" {
  length  = 48
  special = false
}
resource "random_password" "legacy_mysql" {
  length  = 24
  special = false
}
resource "google_secret_manager_secret" "secrets" {
  for_each  = toset(["db-password", "acquirer-api-key", "webhook-hmac"])
  secret_id = "${var.name_prefix}-${each.key}"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}
resource "google_secret_manager_secret_version" "db" {
  secret      = google_secret_manager_secret.secrets["db-password"].id
  secret_data = random_password.db.result
}
resource "google_secret_manager_secret_version" "acquirer" {
  secret      = google_secret_manager_secret.secrets["acquirer-api-key"].id
  secret_data = random_password.acquirer.result
}
resource "google_secret_manager_secret_version" "webhook" {
  secret      = google_secret_manager_secret.secrets["webhook-hmac"].id
  secret_data = random_password.webhook.result
}
resource "google_storage_bucket" "data" {
  name                        = "${var.project_id}-${var.name_prefix}-data"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true
  versioning { enabled = true }
  encryption { default_kms_key_name = google_kms_crypto_key.data.id }
  depends_on = [google_project_service.apis, google_kms_crypto_key_iam_member.storage_cmek]
}
resource "google_storage_bucket_object" "settlement_sample" {
  name         = "settlements/2026/settlement-sample.csv"
  bucket       = google_storage_bucket.data.name
  content      = "txn_id,merchant_id,amount_usd,currency,status\nTXN-0001,MRC-1001,42.50,USD,SETTLED\nTXN-0002,MRC-1002,13.99,USD,SETTLED\nTXN-0003,MRC-1001,250.00,USD,PENDING\n"
  content_type = "text/csv"
}
resource "google_sql_database_instance" "ledger" {
  name                = "${var.name_prefix}-ledger"
  region              = var.region
  database_version    = "POSTGRES_16"
  deletion_protection = false
  encryption_key_name = google_kms_crypto_key.data.id
  settings {
    tier              = var.db_tier
    edition           = "ENTERPRISE"
    availability_type = "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = 10
    disk_autoresize   = false
    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = false
    }
    ip_configuration {
      ipv4_enabled    = true
      private_network = google_compute_network.main.id
      ssl_mode        = "ENCRYPTED_ONLY"
    }
  }
  depends_on = [google_service_networking_connection.private_vpc, google_kms_crypto_key_iam_member.cloudsql_cmek]
}
resource "google_sql_database" "ledger" {
  name     = "ledger"
  instance = google_sql_database_instance.ledger.name
}
resource "google_sql_user" "app" {
  name     = "nimbus_app"
  instance = google_sql_database_instance.ledger.name
  password = random_password.db.result
}
resource "google_secret_manager_secret" "db_connection" {
  secret_id = "${var.name_prefix}-database-connection"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}
resource "google_secret_manager_secret_version" "db_connection" {
  secret      = google_secret_manager_secret.db_connection.id
  secret_data = "Host=/cloudsql/${google_sql_database_instance.ledger.connection_name};Database=ledger;Username=nimbus_app;Password=${random_password.db.result};SSL Mode=Disable"
}
resource "google_project_service_identity" "cloudsql" {
  provider   = google-beta
  project    = var.project_id
  service    = "sqladmin.googleapis.com"
  depends_on = [google_project_service.apis]
}
data "google_storage_project_service_account" "gcs_account" {
  project    = var.project_id
  depends_on = [google_project_service.apis]
}
resource "google_kms_crypto_key_iam_member" "cloudsql_cmek" {
  crypto_key_id = google_kms_crypto_key.data.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${google_project_service_identity.cloudsql.email}"
}
resource "google_kms_crypto_key_iam_member" "storage_cmek" {
  crypto_key_id = google_kms_crypto_key.data.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${data.google_storage_project_service_account.gcs_account.email_address}"
}
