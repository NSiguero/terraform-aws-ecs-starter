variable "project" {
  description = "Short project name, used as a prefix on every resource."
  type        = string
  default     = "myapp"

  # "<project>-<environment>" must fit the 28 characters left for the ALB name
  # (AWS limits it to 32 and the module adds "-alb").
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,15}$", var.project))
    error_message = "project must be 1 to 16 characters: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "environment" {
  type    = string
  default = "example"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{0,10}$", var.environment))
    error_message = "environment must be 1 to 11 characters: lowercase letters and digits."
  }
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
