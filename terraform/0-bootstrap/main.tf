# S3 bucket that stores the remote state of every other layer.
# Created once and intentionally left out of the daily teardown.
resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket_name

  lifecycle {
    # fail any plan that tries to delete the state bucket
    prevent_destroy = true
  }

  tags = {
    Name = "alpenglow-demo-tfstate-bucket"
  }
}

# keep previous state versions so a bad apply can be rolled back
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# encrypt state at rest
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# state can contain sensitive values: block every form of public access
resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
