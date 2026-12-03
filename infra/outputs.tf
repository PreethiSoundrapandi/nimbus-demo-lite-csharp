output "project_id" { value = var.project_id }
output "payment_api_url" { value = google_cloud_run_v2_service.payment.uri }
output "webhook_url" { value = "${google_cloud_run_v2_service.webhook.uri}/webhooks/partner" }
output "quick_export_url" { value = google_cloud_run_v2_service.export.uri }
output "legacy_tls_url" {
  value = var.enable_legacy_vm ? "https://${google_compute_instance.legacy[0].network_interface[0].access_config[0].nat_ip}:8443/" : "disabled - enable_legacy_vm=true to create the legacy VM"
}

output "legacy_mysql_endpoint" {
  value = var.enable_legacy_vm && var.enable_legacy_exposure ? "${google_compute_instance.legacy[0].network_interface[0].access_config[0].nat_ip}:3306" : "disabled - requires enable_legacy_vm=true and enable_legacy_exposure=true"
}
output "cloud_sql_connection_name" { value = google_sql_database_instance.ledger.connection_name }
output "cloud_storage_bucket" { value = google_storage_bucket.data.name }
output "kms_key_names" {
  value = {
    data         = google_kms_crypto_key.data.id
    classical    = google_kms_crypto_key.token.id
    partner_rsa  = google_kms_crypto_key.partner_rsa.id
    pq_ml_dsa_65 = google_kms_crypto_key.pq.id
  }
}
output "identity_platform_project" { value = var.project_id }
output "load_balancer_ip" {
  value = var.domain_name == "" ? null : google_compute_global_forwarding_rule.https[0].ip_address
}
output "cdn_bucket_backend" { value = google_compute_backend_bucket.cdn.name }
