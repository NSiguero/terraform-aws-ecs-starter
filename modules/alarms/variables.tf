variable "name" {
  type = string
}

variable "alert_email" {
  description = "Where alarms go. The subscription must be confirmed by hand."
  type        = string
}

variable "cluster_name" {
  type = string
}

variable "service_name" {
  type = string
}

variable "alb_arn_suffix" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}

variable "db_identifier" {
  type = string
}
