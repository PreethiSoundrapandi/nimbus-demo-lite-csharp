variable "project_id" {
  type        = string
  description = "Dedicated GCP demo project ID."
}
variable "region" {
  type    = string
  default = "asia-south1"
}
variable "name_prefix" {
  type    = string
  default = "nimbus-demo"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.name_prefix))
    error_message = "Use 3-21 lowercase letters, digits, hyphens."
  }
}
variable "owner_email" {
  type    = string
  default = ""
}
variable "allowed_cidr" {
  type        = string
  default     = "203.0.113.10/32"
  description = "Restrict legacy demo ports to a trusted source CIDR. Replace before deployment."
}
variable "enable_legacy_vm" {
  type        = bool
  default     = false
  description = "Create the legacy demo VM only when explicitly enabled."
}
variable "enable_legacy_exposure" {
  type        = bool
  default     = false
  description = "Expose legacy MySQL 3306; keep false except during a controlled scan."
}
variable "legacy_tls_exposure" {
  type        = bool
  default     = false
  description = "Expose legacy TLS only during a controlled scan."
}
variable "domain_name" {
  type        = string
  default     = ""
  description = "Optional DNS name for HTTPS load balancer and Cloud CDN. Point DNS A record at load_balancer_ip output."
}
variable "monthly_budget_usd" {
  type    = number
  default = 50
}
variable "db_tier" {
  type    = string
  default = "db-g1-small"
}
variable "billing_account_id" {
  type        = string
  default     = ""
  description = "Optional billing account ID (XXXXXX-XXXXXX-XXXXXX) for budget alerts."
}
