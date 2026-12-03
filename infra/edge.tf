# CDN is enabled for synthetic static settlement objects. API traffic uses a serverless NEG.
resource "google_compute_backend_bucket" "cdn" {
  name        = "${var.name_prefix}-cdn-assets"
  bucket_name = google_storage_bucket.data.name
  enable_cdn  = true
}
resource "google_compute_region_network_endpoint_group" "payment" {
  name                  = "${var.name_prefix}-payment-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"
  cloud_run { service = google_cloud_run_v2_service.payment.name }
}
resource "google_compute_backend_service" "payment" {
  name                  = "${var.name_prefix}-payment-backend"
  protocol              = "HTTP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  backend {
    group = google_compute_region_network_endpoint_group.payment.id
  }
}
resource "google_compute_url_map" "main" {
  count           = var.domain_name == "" ? 0 : 1
  name            = "${var.name_prefix}-urlmap"
  default_service = google_compute_backend_service.payment.id
  host_rule {
    hosts        = [var.domain_name]
    path_matcher = "all-paths"
  }
  path_matcher {
    name            = "all-paths"
    default_service = google_compute_backend_service.payment.id
    path_rule {
      paths   = ["/assets/*", "/settlements/*"]
      service = google_compute_backend_bucket.cdn.id
    }
  }
}
resource "google_compute_managed_ssl_certificate" "main" {
  count = var.domain_name == "" ? 0 : 1
  name  = "${var.name_prefix}-managed-cert"
  managed { domains = [var.domain_name] }
}
resource "google_compute_ssl_policy" "modern_pq" {
  count                     = var.domain_name == "" ? 0 : 1
  name                      = "${var.name_prefix}-tls-modern-pq"
  profile                   = "MODERN"
  min_tls_version           = "TLS_1_2"
  post_quantum_key_exchange = "ENABLED"
}
resource "google_compute_target_https_proxy" "main" {
  count            = var.domain_name == "" ? 0 : 1
  name             = "${var.name_prefix}-https-proxy"
  url_map          = google_compute_url_map.main[0].id
  ssl_certificates = [google_compute_managed_ssl_certificate.main[0].id]
  ssl_policy       = google_compute_ssl_policy.modern_pq[0].id
}
resource "google_compute_global_forwarding_rule" "https" {
  count                 = var.domain_name == "" ? 0 : 1
  name                  = "${var.name_prefix}-https-forwarding"
  target                = google_compute_target_https_proxy.main[0].id
  port_range            = "443"
  load_balancing_scheme = "EXTERNAL_MANAGED"
}

