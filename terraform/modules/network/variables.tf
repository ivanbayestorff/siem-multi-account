variable "name" {
  type = string
}

variable "cidr" {
  type = string
}

variable "az_id" {
  type = string
}

variable "region" {
  type = string
}

variable "hub" {
  description = "Network to peer with"
  type = object({
    name                   = string
    vpc_id                 = string
    cidr                   = string
    private_route_table_id = string
  })
  default = null
}
