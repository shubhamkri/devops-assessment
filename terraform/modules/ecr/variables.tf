variable "repositories" {
  description = "Repository names to create"
  type        = list(string)
}

variable "kms_key_arn" {
  description = "KMS key used to encrypt images"
  type        = string
}

variable "max_image_count" {
  description = "Number of images retained per repository"
  type        = number
  default     = 50
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}
