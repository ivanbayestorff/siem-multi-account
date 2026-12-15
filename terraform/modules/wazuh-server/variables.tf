variable "region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "agent_cidrs" {
  type = list(string)
}

variable "trail_bucket" {
  type = string
}

variable "organization_id" {
  type = string
}

variable "accounts" {
  description = "Member account IDs by name"
  type        = map(string)
  sensitive   = true
}

variable "alert_email" {
  type      = string
  sensitive = true
}

variable "wazuh_version" {
  type = string
}
