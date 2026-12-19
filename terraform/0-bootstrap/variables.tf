variable "aws_region" {
  description = "Region for the state bucket"
  type        = string
  default     = "eu-central-1"
}

variable "state_bucket_name" {
  description = "Globally unique name of the Terraform state bucket. Must match the bucket in every backend.tf / data.tf"
  type        = string
  default     = "your-tfstate-bucket"
}
