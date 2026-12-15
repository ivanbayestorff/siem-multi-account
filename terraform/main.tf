locals {
  cidrs = {
    management  = "10.0.0.0/16"
    development = "10.1.0.0/16"
    production  = "10.2.0.0/16"
  }
}

module "network_management" {
  source    = "./modules/network"
  providers = { aws = aws, aws.hub = aws }

  name   = "management"
  cidr   = local.cidrs.management
  az_id  = var.az_id
  region = var.region
}

module "network_development" {
  source    = "./modules/network"
  providers = { aws = aws.development, aws.hub = aws }

  name   = "development"
  cidr   = local.cidrs.development
  az_id  = var.az_id
  region = var.region
  hub    = module.network_management
}

module "network_production" {
  source    = "./modules/network"
  providers = { aws = aws.production, aws.hub = aws }

  name   = "production"
  cidr   = local.cidrs.production
  az_id  = var.az_id
  region = var.region
  hub    = module.network_management
}

module "cloudtrail" {
  source = "./modules/cloudtrail"
  region = var.region
}

module "wazuh_server" {
  source = "./modules/wazuh-server"

  region          = var.region
  vpc_id          = module.network_management.vpc_id
  subnet_id       = module.network_management.private_subnet_id
  agent_cidrs     = [local.cidrs.development, local.cidrs.production]
  trail_bucket    = module.cloudtrail.bucket
  organization_id = module.cloudtrail.organization_id
  alert_email     = var.alert_email
  wazuh_version   = var.wazuh_version
  accounts = {
    development = var.development_account_id
    production  = var.production_account_id
  }
}

module "agent_development" {
  source    = "./modules/wazuh-agent"
  providers = { aws = aws.development }

  name          = "development"
  vpc_id        = module.network_development.vpc_id
  subnet_id     = module.network_development.private_subnet_id
  manager_ip    = module.wazuh_server.private_ip
  wazuh_version = var.wazuh_version
}

module "agent_production" {
  source    = "./modules/wazuh-agent"
  providers = { aws = aws.production }

  name          = "production"
  vpc_id        = module.network_production.vpc_id
  subnet_id     = module.network_production.private_subnet_id
  manager_ip    = module.wazuh_server.private_ip
  wazuh_version = var.wazuh_version
}

module "detection_rules" {
  source = "./modules/detection-rules"

  region      = var.region
  rules_dir   = "${path.root}/../detections"
  server_name = module.wazuh_server.name
  server_role = module.wazuh_server.role_name
}
