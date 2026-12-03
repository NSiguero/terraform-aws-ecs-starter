variable "project" {
  description = "Short project name, used as a prefix on every resource."
  type        = string
  default     = "myapp"
}

variable "environment" {
  type    = string
  default = "example"
}

variable "region" {
  type    = string
  default = "eu-west-1"
}

variable "vpc_cidr" {
  description = "Check existing VPCs first: aws ec2 describe-vpcs."
  type        = string
  default     = "10.100.0.0/16"
}

variable "container_port" {
  type    = number
  default = 8000
}

variable "alert_email" {
  description = "Alarm recipient. Confirm the subscription email after the first apply."
  type        = string
  default     = "alerts@example.com"
}

variable "github_repo" {
  description = "owner/repo that may deploy."
  type        = string
  default     = "your-org/your-repo"
}

variable "create_oidc_provider" {
  description = "false if the account already has a GitHub OIDC provider."
  type        = bool
  default     = true
}
