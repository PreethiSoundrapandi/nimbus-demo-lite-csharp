locals {
  prefix = var.name_prefix
  services = toset([
    "run.googleapis.com", "artifactregistry.googleapis.com", "cloudbuild.googleapis.com",
    "compute.googleapis.com", "sqladmin.googleapis.com", "secretmanager.googleapis.com",
    "cloudkms.googleapis.com", "storage.googleapis.com", "identitytoolkit.googleapis.com",
    "iam.googleapis.com", "servicenetworking.googleapis.com", "logging.googleapis.com",
    "monitoring.googleapis.com", "billingbudgets.googleapis.com", "serviceusage.googleapis.com", "cloudresourcemanager.googleapis.com"
  ])
}
resource "google_project_service" "apis" {
  for_each           = local.services
  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}
resource "google_compute_network" "main" {
  name                    = "${local.prefix}-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.apis]
}
resource "google_compute_subnetwork" "main" {
  name                     = "${local.prefix}-subnet"
  region                   = var.region
  network                  = google_compute_network.main.id
  ip_cidr_range            = "10.42.0.0/20"
  private_ip_google_access = true
}
resource "google_compute_global_address" "private_services" {
  name          = "${local.prefix}-private-services"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.main.id
}
resource "google_service_networking_connection" "private_vpc" {
  network                 = google_compute_network.main.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services.name]
  depends_on              = [google_project_service.apis]
}
resource "google_artifact_registry_repository" "containers" {
  location      = var.region
  repository_id = "${local.prefix}-images"
  description   = "Nimbus .NET containers"
  format        = "DOCKER"
  depends_on    = [google_project_service.apis]
}
