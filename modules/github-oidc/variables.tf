variable "name" {
  type = string
}

variable "github_repo" {
  description = "owner/repo allowed to assume the role."
  type        = string
}

variable "branch" {
  type    = string
  default = "main"
}

variable "create_provider" {
  description = "false if the account already has the GitHub OIDC provider."
  type        = bool
  default     = true
}

variable "existing_provider_arn" {
  type    = string
  default = null
}

variable "ecr_repository_arn" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "task_role_arns" {
  type = list(string)
}

variable "db_arn" {
  type = string
}
