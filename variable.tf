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
