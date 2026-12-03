variable "name" {
  description = "Prefix for the ALB name. AWS limits load balancer names to 32 characters, and \"-alb\" is added."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{0,26}[a-zA-Z0-9]$", var.name))
    error_message = "name must be 2 to 28 characters: letters, digits and hyphens, not starting or ending with a hyphen."
  }
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "container_port" {
  type    = number
  default = 8000
}

variable "health_check_path" {
  type    = string
  default = "/health"
}

variable "origin_secret" {
  description = "Value of the X-Origin-Verify header that CloudFront adds. Requests without it get a 403."
  type        = string
  sensitive   = true
}

variable "origin_header_name" {
  type    = string
  default = "X-Origin-Verify"
}

variable "rule_priority" {
  description = "Priority of the forward rule. See the lifecycle note in main.tf before changing the rule."
  type        = number
  default     = 100
}
