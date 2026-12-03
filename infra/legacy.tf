resource "google_compute_firewall" "legacy_tls" {
  count         = var.legacy_tls_exposure ? 1 : 0
  name          = "${var.name_prefix}-legacy-tls"
  network       = google_compute_network.main.name
  direction     = "INGRESS"
  source_ranges = [var.allowed_cidr]
  target_tags   = ["nimbus-legacy"]
  allow {
    protocol = "tcp"
    ports    = ["8443"]
  }
}
resource "google_compute_firewall" "legacy_mysql" {
  count         = var.enable_legacy_exposure ? 1 : 0
  name          = "${var.name_prefix}-legacy-mysql"
  network       = google_compute_network.main.name
  direction     = "INGRESS"
  source_ranges = [var.allowed_cidr]
  target_tags   = ["nimbus-legacy"]
  allow {
    protocol = "tcp"
    ports    = ["3306"]
  }
}
resource "google_compute_firewall" "iap_ssh" {
  count         = var.enable_legacy_vm ? 1 : 0
  name          = "${var.name_prefix}-iap-ssh"
  network       = google_compute_network.main.name
  direction     = "INGRESS"
  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["nimbus-legacy"]
  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}
resource "google_compute_instance" "legacy" {
  count        = var.enable_legacy_vm ? 1 : 0
  name         = "${var.name_prefix}-legacy-core"
  machine_type = "e2-small"
  zone         = "${var.region}-a"
  tags         = ["nimbus-legacy"]
  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 20
      type  = "pd-balanced"
    }
  }
  network_interface {
    subnetwork = google_compute_subnetwork.main.id
    access_config {}
  }
  metadata_startup_script = templatefile("${path.module}/../legacy/startup.sh.tftpl", { mysql_password = random_password.legacy_mysql.result })
  service_account {
    email  = google_service_account.legacy_vm.email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }
  allow_stopping_for_update = true
  depends_on                = [google_project_service.apis]
}
