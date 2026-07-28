variable "name_prefix" {
  description = "Prefix used for naming resources, e.g. myapp-dev"
  type        = string
}

variable "environment" {
  description = "Environment name (dev, prod, ...)"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "availability_zones" {
  description = "AZs to place subnets in. Hardcoded (not looked up via a data source) so `terraform plan` works in CI without real AWS credentials. Must have at least as many entries as the longer of public_subnet_cidrs / private_subnet_cidrs."
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "nat_gateway_count" {
  description = "Number of NAT gateways to create (1 for dev, up to len(public_subnets) for prod HA)"
  type        = number
  default     = 1
}

variable "container_port" {
  description = "Port the application container listens on"
  type        = number
  default     = 80
}

variable "db_port" {
  description = "Port the database listens on"
  type        = number
  default     = 5432
}
