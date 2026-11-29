variable "domain" {
  description = "Domain name of the website, e.g. example.com. Used for the S3 bucket, the hosted zone, the certificate and the CloudFront alias."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.domain))
    error_message = "The domain must be a valid lowercase DNS name, e.g. example.com."
  }
}

variable "default_root_object" {
  description = "Object served for requests to the root URL, usually index.html."
  type        = string
  default     = "index.html"
}

variable "aws_region" {
  description = "AWS region for the S3 bucket and Route53-related resources. ACM certificates always use us-east-1 because CloudFront requires it."
  type        = string
  default     = "eu-central-1"
}

variable "price_class" {
  description = "CloudFront price class (PriceClass_100, PriceClass_200 or PriceClass_All). Limits the edge locations used."
  type        = string
  default     = "PriceClass_200"

  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.price_class)
    error_message = "price_class must be PriceClass_100, PriceClass_200 or PriceClass_All."
  }
}

variable "error_document" {
  description = "Object served for missing pages (S3 error document). CloudFront answers 403 and 404 responses with this object and status 404. Relative path, e.g. error.html."
  type        = string
  default     = "error.html"

  validation {
    condition     = length(var.error_document) > 0 && !startswith(var.error_document, "/")
    error_message = "error_document must be a non-empty object key without a leading slash, e.g. error.html."
  }
}

variable "tags" {
  description = "Tags applied to the S3 bucket, hosted zone, ACM certificate and CloudFront distribution."
  type        = map(string)
  default     = {}
}

variable "bucket_force_destroy" {
  description = "Delete all objects in the bucket when the bucket is destroyed. Keep false unless the content is disposable."
  type        = bool
  default     = false
}
