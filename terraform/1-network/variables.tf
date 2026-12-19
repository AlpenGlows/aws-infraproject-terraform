variable "aws_region" {
  description = "Region where resources are created"
  type        = string
  default     = "eu-central-1"
}

variable "tags" {
  description = "Tags added to every resource"
  type        = map(string)
  default     = {}
}
