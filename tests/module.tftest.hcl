# Plan-only tests with mock providers. They need no AWS credentials and create
# no resources. Run them with `terraform init -backend=false` and `terraform test`.

mock_provider "aws" {}

mock_provider "aws" {
  alias = "acm"
}

variables {
  domain = "example.com"
}

run "defaults_keep_bucket_private_and_serve_over_https" {
  command = plan

  assert {
    condition     = aws_s3_bucket.static-website-bucket.bucket == "example.com"
    error_message = "The bucket name must equal the domain."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.static-website-bucket.block_public_acls == true
    error_message = "Public ACLs must be blocked."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.static-website-bucket.restrict_public_buckets == true
    error_message = "Public bucket policies must be restricted."
  }

  assert {
    condition     = aws_s3_bucket.static-website-bucket.force_destroy == false
    error_message = "force_destroy must default to false."
  }

  assert {
    condition     = aws_s3_bucket.static-website-bucket.website[0].index_document == "index.html"
    error_message = "index_document must default to index.html."
  }

  assert {
    condition     = aws_s3_bucket.static-website-bucket.website[0].error_document == "error.html"
    error_message = "error_document must default to error.html."
  }

  assert {
    condition     = aws_cloudfront_distribution.s3_distribution.default_root_object == "index.html"
    error_message = "The CloudFront default root object must default to index.html."
  }

  assert {
    condition     = aws_cloudfront_distribution.s3_distribution.default_cache_behavior[0].viewer_protocol_policy == "redirect-to-https"
    error_message = "HTTP requests must be redirected to HTTPS."
  }

  assert {
    condition     = aws_cloudfront_distribution.s3_distribution.price_class == "PriceClass_200"
    error_message = "The price class must default to PriceClass_200."
  }

  assert {
    condition     = aws_route53_zone.main.name == "example.com"
    error_message = "The hosted zone must be created for the domain."
  }
}

run "custom_values_are_applied" {
  command = plan

  variables {
    price_class          = "PriceClass_All"
    error_document       = "404.html"
    bucket_force_destroy = true

    tags = {
      team = "web"
    }
  }

  assert {
    condition     = aws_s3_bucket.static-website-bucket.force_destroy == true
    error_message = "bucket_force_destroy must be passed to the bucket."
  }

  assert {
    condition     = aws_s3_bucket.static-website-bucket.website[0].error_document == "404.html"
    error_message = "error_document must be passed to the bucket."
  }

  assert {
    condition     = aws_cloudfront_distribution.s3_distribution.price_class == "PriceClass_All"
    error_message = "price_class must be passed to the distribution."
  }

  assert {
    condition     = aws_route53_zone.main.tags["team"] == "web"
    error_message = "tags must be applied to the hosted zone."
  }
}

run "invalid_domain_is_rejected" {
  command = plan

  variables {
    domain = "Not_A_Domain"
  }

  expect_failures = [
    var.domain,
  ]
}

run "invalid_price_class_is_rejected" {
  command = plan

  variables {
    price_class = "PriceClass_Cheap"
  }

  expect_failures = [
    var.price_class,
  ]
}

run "invalid_error_document_is_rejected" {
  command = plan

  variables {
    error_document = "/error.html"
  }

  expect_failures = [
    var.error_document,
  ]
}
