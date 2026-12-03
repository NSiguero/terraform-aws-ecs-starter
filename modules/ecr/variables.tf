variable "name" {
  description = "Repository name."
  type        = string
}

variable "keep_last" {
  description = "Images kept by the lifecycle policy."
  type        = number
  default     = 20
}
