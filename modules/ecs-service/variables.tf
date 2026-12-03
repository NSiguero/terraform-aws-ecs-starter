variable "name" {
  description = "Prefix, for example myapp-prod."
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Public subnets (no NAT in this pattern)."
  type        = list(string)
}

variable "alb_security_group_id" {
  type = string
}

variable "target_group_arn" {
  type = string
}

variable "ecr_repository_url" {
  type = string
}

variable "initial_image_tag" {
  description = "Tag for the first task definition only. The pipeline registers new revisions afterwards."
  type        = string
  default     = "bootstrap"
}

variable "container_port" {
  type    = number
  default = 8000
}

variable "cpu" {
  type    = number
  default = 256
}

variable "memory" {
  type    = number
  default = 512
}

variable "min_tasks" {
  type    = number
  default = 1
}

variable "max_tasks" {
  type    = number
  default = 3
}

variable "cpu_target_percent" {
  type    = number
  default = 60
}

variable "db_secret_arn" {
  description = "ARN of the RDS-managed master secret (JSON with username and password)."
  type        = string
}

variable "db_host" {
  type = string
}

variable "log_retention_days" {
  type    = number
  default = 30
}

variable "tags" {
  description = "Cost allocation tags. They reach the tasks through propagate_tags."
  type        = map(string)
  default     = {}
}

variable "region" {
  description = "Region for the awslogs driver."
  type        = string
}
