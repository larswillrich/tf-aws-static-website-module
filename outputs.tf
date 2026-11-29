output "bucket_name" {
  description = "Name of the S3 bucket that holds the website files."
  value       = aws_s3_bucket.static-website-bucket.id
}

output "cloudfront_distribution_id" {
  description = "ID of the CloudFront distribution (needed for cache invalidations)."
  value       = aws_cloudfront_distribution.s3_distribution.id
}

output "cloudfront_domain_name" {
  description = "Default *.cloudfront.net domain of the distribution."
  value       = aws_cloudfront_distribution.s3_distribution.domain_name
}

output "name_servers" {
  description = "Name servers of the Route53 hosted zone. Set these at your domain registrar before the apply can finish the certificate validation."
  value       = aws_route53_zone.main.name_servers
}

output "website_url" {
  description = "Public HTTPS URL of the website."
  value       = "https://${var.domain}"
}

output "hosted_zone_id" {
  description = "ID of the Route53 hosted zone."
  value       = aws_route53_zone.main.zone_id
}

output "certificate_arn" {
  description = "ARN of the validated ACM certificate (us-east-1)."
  value       = aws_acm_certificate_validation.website.certificate_arn
}
