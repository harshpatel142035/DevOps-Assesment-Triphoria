terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region
    skip_credentials_validation = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
}

module "network" {
  source = "../../modules/network"

  name_prefix           = local.name_prefix
  environment            = var.environment
  vpc_cidr               = var.vpc_cidr
  public_subnet_cidrs   = var.public_subnet_cidrs
  private_subnet_cidrs  = var.private_subnet_cidrs
  availability_zones     = var.availability_zones
  nat_gateway_count      = 2 # one NAT per AZ for HA in prod
  container_port         = var.container_port
  db_port                = var.db_port
}

module "rds" {
  source = "../../modules/rds"

  name_prefix             = local.name_prefix
  environment             = var.environment
  private_subnet_ids     = module.network.private_subnet_ids
  rds_security_group_id  = module.network.rds_security_group_id

  engine                   = var.db_engine
  engine_version           = var.db_engine_version
  instance_class           = var.db_instance_class
  allocated_storage        = var.db_allocated_storage
  db_name                  = var.db_name
  db_port                  = var.db_port
  multi_az                 = true # prod runs multi-AZ
  backup_retention_period  = var.db_backup_retention_period
  deletion_protection      = var.db_deletion_protection
}

module "ecs" {
  source = "../../modules/ecs"

  name_prefix            = local.name_prefix
  environment            = var.environment
  aws_region             = var.aws_region
  vpc_id                 = module.network.vpc_id
  public_subnet_ids     = module.network.public_subnet_ids
  private_subnet_ids    = module.network.private_subnet_ids
  alb_security_group_id = module.network.alb_security_group_id
  ecs_security_group_id = module.network.ecs_security_group_id

  container_image = var.container_image
  container_port   = var.container_port
  task_cpu         = var.task_cpu
  task_memory      = var.task_memory
  desired_count    = var.desired_count

  db_endpoint = module.rds.db_endpoint
  db_port     = var.db_port
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
}
