variable "region" {
  type = string
}

variable "rules_dir" {
  type = string
}

variable "server_name" {
  description = "Name tag of the Wazuh server"
  type        = string
}

variable "server_role" {
  description = "IAM role of the Wazuh server"
  type        = string
}
