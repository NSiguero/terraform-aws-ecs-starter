variable "name" {
  type = string
}

variable "alb_dns_name" {
  type = string
}

variable "origin_secret" {
  description = "Same value the ALB rule checks."
  type        = string
  sensitive   = true
}

variable "origin_header_name" {
  type    = string
  default = "X-Origin-Verify"
}

variable "rate_limit_per_5min" {
  description = "Requests per 5 minutes per client IP before WAF blocks."
  type        = number
  default     = 2000
}
