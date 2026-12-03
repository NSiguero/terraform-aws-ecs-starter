variable "name" {
  description = "Prefix for resource names, for example myapp-prod."
  type        = string
}

variable "vpc_cidr" {
  description = "Pick a CIDR no other VPC in the account uses."
  type        = string
  default     = "10.100.0.0/16"
}

variable "az_count" {
  type    = number
  default = 2
}
