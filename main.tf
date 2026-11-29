# Providers
#
# CloudFront only accepts ACM certificates from us-east-1, so the certificate
# resources use a dedicated provider alias. All other resources use var.aws_region.
#
# Based on the CloudFront requirements for custom domains (HTTPS / certificates):
# https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cnames-and-https-requirements.html
provider "aws" {
  alias  = "acm"
  region = "us-east-1"
}

provider "aws" {
  region = var.aws_region
}

# S3 bucket holding the website files. It is NOT publicly readable: only the
# CloudFront origin access identity may read objects (see the bucket policy below).
resource "aws_s3_bucket" "static-website-bucket" {
  bucket        = var.domain
  force_destroy = var.bucket_force_destroy
  tags          = var.tags

  website {
    index_document = var.default_root_object
    error_document = var.error_document

    routing_rules = <<EOF
[{
    "Condition": {
        "KeyPrefixEquals": "docs/"
    },
    "Redirect": {
        "ReplaceKeyPrefixWith": "documents/"
    }
}]
EOF
  }
}

resource "aws_s3_bucket_public_access_block" "static-website-bucket" {
  bucket = aws_s3_bucket.static-website-bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "static-website-bucket" {
  bucket = aws_s3_bucket.static-website-bucket.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "CloudFrontReadGetObject"
      Effect    = "Allow"
      Principal = { AWS = aws_cloudfront_origin_access_identity.default.iam_arn }
      Action    = ["s3:GetObject"]
      Resource  = ["${aws_s3_bucket.static-website-bucket.arn}/*"]
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.static-website-bucket]
}

# DNS
resource "aws_route53_zone" "main" {
  name = var.domain
  tags = var.tags
}

resource "aws_route53_record" "root_domain" {
  zone_id = aws_route53_zone.main.zone_id
  name    = var.domain
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.s3_distribution.domain_name
    zone_id                = aws_cloudfront_distribution.s3_distribution.hosted_zone_id
    evaluate_target_health = false
  }
}

# Explicit NS record for the zone apex, matching the name servers of the hosted zone.
resource "aws_route53_record" "website-ns" {
  zone_id = aws_route53_zone.main.zone_id
  name    = var.domain
  type    = "NS"
  ttl     = "172800"

  records = aws_route53_zone.main.name_servers
}

# TLS certificate (must live in us-east-1 for CloudFront)
resource "aws_acm_certificate" "cert" {
  provider          = aws.acm
  domain_name       = var.domain
  validation_method = "DNS"
  tags              = var.tags

  lifecycle {
    create_before_destroy = true
  }
}

# Certificate validation via DNS records in the hosted zone.
# `domain_validation_options` is a set whose contents are only known after apply,
# so the for_each keys come from the static domain name (the certificate only
# covers `var.domain`) and the record values are looked up per domain.
resource "aws_route53_record" "cert_validation" {
  provider = aws.acm
  for_each = toset([var.domain])

  name = one([
    for dvo in aws_acm_certificate.cert.domain_validation_options : dvo.resource_record_name
    if dvo.domain_name == each.key
  ])
  type = one([
    for dvo in aws_acm_certificate.cert.domain_validation_options : dvo.resource_record_type
    if dvo.domain_name == each.key
  ])
  zone_id = aws_route53_zone.main.zone_id
  records = [
    one([
      for dvo in aws_acm_certificate.cert.domain_validation_options : dvo.resource_record_value
      if dvo.domain_name == each.key
    ])
  ]
  ttl = 60
}

resource "aws_acm_certificate_validation" "website" {
  provider        = aws.acm
  certificate_arn = aws_acm_certificate.cert.arn

  validation_record_fqdns = [
    for record in aws_route53_record.cert_validation : record.fqdn
  ]
}

resource "aws_cloudfront_origin_access_identity" "default" {
  comment = "Read access to the ${var.domain} website bucket"
}

# CDN
resource "aws_cloudfront_distribution" "s3_distribution" {
  origin {
    s3_origin_config {
      origin_access_identity = aws_cloudfront_origin_access_identity.default.cloudfront_access_identity_path
    }
    domain_name = aws_s3_bucket.static-website-bucket.bucket_regional_domain_name
    origin_id   = aws_s3_bucket.static-website-bucket.id
  }

  aliases = [var.domain]

  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = var.default_root_object

  default_cache_behavior {
    viewer_protocol_policy = "redirect-to-https"
    compress               = true
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    # This needs to match the `origin_id` above.
    target_origin_id = aws_s3_bucket.static-website-bucket.id
    min_ttl          = 0
    default_ttl      = 86400
    max_ttl          = 31536000

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  price_class = var.price_class
  tags        = var.tags

  # The bucket answers missing objects with 403 (no ListBucket permission), so
  # both codes are mapped to the error document configured for the bucket.
  custom_error_response {
    error_code            = 403
    response_code         = 404
    response_page_path    = "/${var.error_document}"
    error_caching_min_ttl = 10
  }

  custom_error_response {
    error_code            = 404
    response_code         = 404
    response_page_path    = "/${var.error_document}"
    error_caching_min_ttl = 10
  }

  viewer_certificate {
    # Wait for the DNS validation to finish before CloudFront uses the certificate.
    acm_certificate_arn = aws_acm_certificate_validation.website.certificate_arn
    ssl_support_method  = "sni-only"
  }
}
