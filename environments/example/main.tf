# This file only wires modules together. No resources of its own except the
# origin secret shared by CloudFront and the ALB.

locals {
  name = "${var.project}-${var.environment}"
}

# Shared secret between CloudFront (adds it) and the ALB (requires it).
# It lives in the state file: keep the state in an encrypted bucket with locking.
resource "random_password" "origin_secret" {
  length  = 48
  special = false
}

module "network" {
  source   = "../../modules/network"
  name     = local.name
  vpc_cidr = var.vpc_cidr
}

module "ecr" {
  source = "../../modules/ecr"
  name   = local.name
}

module "alb" {
  source            = "../../modules/alb"
  name              = local.name
  vpc_id            = module.network.vpc_id
  public_subnet_ids = module.network.public_subnet_ids
  container_port    = var.container_port
  origin_secret     = random_password.origin_secret.result
}

module "ecs_service" {
  source                = "../../modules/ecs-service"
  name                  = local.name
  vpc_id                = module.network.vpc_id
  subnet_ids            = module.network.public_subnet_ids
  alb_security_group_id = module.alb.security_group_id
  target_group_arn      = module.alb.target_group_arn
  ecr_repository_url    = module.ecr.repository_url
  container_port        = var.container_port
  region                = var.region
  db_secret_arn         = module.database.master_secret_arn
  db_host               = module.database.address
  tags                  = { Service = local.name }
}

module "database" {
  source                  = "../../modules/rds-postgres"
  name                    = local.name
  vpc_id                  = module.network.vpc_id
  subnet_ids              = module.network.private_data_subnet_ids
  tasks_security_group_id = module.ecs_service.tasks_security_group_id
}

module "cloudfront" {
  source        = "../../modules/cloudfront"
  name          = local.name
  alb_dns_name  = module.alb.dns_name
  origin_secret = random_password.origin_secret.result

  providers = {
    aws.us_east_1 = aws.us_east_1
  }
}

module "alarms" {
  source                  = "../../modules/alarms"
  name                    = local.name
  alert_email             = var.alert_email
  cluster_name            = module.ecs_service.cluster_name
  service_name            = module.ecs_service.service_name
  alb_arn_suffix          = module.alb.arn_suffix
  target_group_arn_suffix = module.alb.target_group_arn_suffix
  db_identifier           = module.database.identifier
}

module "github_oidc" {
  source             = "../../modules/github-oidc"
  name               = local.name
  github_repo        = var.github_repo
  create_provider    = var.create_oidc_provider
  ecr_repository_arn = module.ecr.repository_arn
  cluster_name       = module.ecs_service.cluster_name
  task_role_arns     = module.ecs_service.task_role_arns
  db_arn             = module.database.arn
}
