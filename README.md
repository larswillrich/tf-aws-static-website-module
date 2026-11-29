# tf-aws-static-website-module

A Terraform module that hosts a static website on AWS with HTTPS, a CDN and DNS in one step.

Serving a static site from S3 is easy, but HTTPS with a custom domain and a CDN takes several
services that have to be wired together correctly. This module creates all of them for you:

```
                    +-----------+        +--------------+         +-----------------+
 visitor ---HTTPS-->| Route53   |------->| CloudFront   |--OAI--->| S3 bucket       |
                    | A record  |        | (CDN, TLS)   |         | (private, your  |
                    +-----------+        +--------------+         |  site files)    |
                          |                     ^                 +-----------------+
                          | DNS validation      | certificate
                          v                     |
                    +-----------+        +--------------+
                    | Route53   |<-------| ACM          |
                    | zone      |        | (us-east-1)  |
                    +-----------+        +--------------+
```

## Features

- **S3 bucket** for the website files, with no public access. Only the CloudFront origin access
  identity (OAI) can read objects.
- **ACM certificate** for your domain, validated automatically through DNS.
- **CloudFront distribution** as CDN and TLS terminator. HTTP is redirected to HTTPS, responses are
  compressed, and IPv6 is enabled.
- **Route53 hosted zone** with an `A` record for the domain (alias to CloudFront) and the `NS` record
  for the zone apex.
- **Outputs** for the bucket name, the CloudFront distribution ID and domain, and the name servers.

## Tech stack

- [Terraform](https://developer.hashicorp.com/terraform) (>= 1.3)
- [AWS provider](https://registry.terraform.io/providers/hashicorp/aws/latest) (>= 4.0)
- AWS services: S3, CloudFront, ACM, Route53

## Project structure

| File            | Purpose                                                                  |
| --------------- | ------------------------------------------------------------------------ |
| `main.tf`       | Providers and all AWS resources (bucket, DNS, certificate, CDN)          |
| `variable.tf`   | Input variables                                                          |
| `outputs.tf`    | Output values                                                            |
| `versions.tf`   | Required Terraform and provider versions                                 |
| `.gitignore`    | Ignores local Terraform state, `.terraform/` and variable files          |

## Prerequisites

- Terraform 1.3 or newer
- An AWS account and credentials that may create S3, CloudFront, ACM and Route53 resources
  (for example via `AWS_PROFILE` or the `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` environment variables)
- A domain you control, whose registrar you can change the name servers for

## Usage

Add the module to your Terraform configuration:

```hcl
module "static-website" {
  source              = "github.com/larswillrich/tf-aws-static-website-module"
  domain              = "yourdomain.com"
  default_root_object = "index.html"
}

output "name_servers" {
  value = module.static-website.name_servers
}
```

Then deploy:

```sh
terraform init
terraform plan
terraform apply
```

### Step 1: delegate the domain to Route53

The module creates a Route53 hosted zone. To use it, set the name servers from the `name_servers`
output as the name servers of your domain at your registrar.

The ACM certificate is validated through DNS. The validation only succeeds once the registrar points
to the new name servers. **If you apply before delegating the domain, `terraform apply` waits and
eventually fails on the certificate validation.** In that case, delegate the domain and run
`terraform apply` again.

### Step 2: upload your website

The module creates the infrastructure but no content. Upload your files to the bucket, then clear the
CloudFront cache so that new files are served right away:

```sh
aws s3 sync ./public "s3://$(terraform output -raw bucket_name)" --delete
aws cloudfront create-invalidation \
  --distribution-id "$(terraform output -raw cloudfront_distribution_id)" \
  --paths "/*"
```

Your site is then available at `https://yourdomain.com`. DNS changes and the first CloudFront
deployment can take several minutes.

## Configuration

### Input variables

| Name                  | Description                                                                                   | Type     | Default          | Required |
| --------------------- | --------------------------------------------------------------------------------------------- | -------- | ---------------- | -------- |
| `domain`              | Domain of the website, e.g. `example.com`. Used for the bucket, zone, certificate and alias. | `string` | -                | yes      |
| `default_root_object` | Object served for the root URL.                                                               | `string` | `"index.html"`   | no       |
| `aws_region`          | Region for the S3 bucket and the Route53 zone. ACM always uses `us-east-1`.                   | `string` | `"eu-central-1"` | no       |
| `price_class`         | CloudFront price class: `PriceClass_100`, `PriceClass_200` or `PriceClass_All`.               | `string` | `"PriceClass_200"` | no     |

### Outputs

| Name                          | Description                                                       |
| ----------------------------- | ----------------------------------------------------------------- |
| `bucket_name`                 | Name of the S3 bucket that holds the website files.               |
| `cloudfront_distribution_id`  | CloudFront distribution ID, used for cache invalidations.         |
| `cloudfront_domain_name`      | Default `*.cloudfront.net` domain of the distribution.            |
| `name_servers`                | Name servers of the Route53 hosted zone (set these at your registrar). |

No secrets are needed by the module itself. AWS credentials are read by the AWS provider from the
standard environment variables or from your AWS profile.

## Notes and limitations

- **Provider configuration in the module.** The module defines its own `aws` providers (region and
  the `us-east-1` alias for ACM). Terraform therefore needs them at the module level. Calling the
  module with `count` or `for_each`, or with a different provider configuration, is not supported.
- **Redirect rules.** The bucket contains a website routing rule that redirects `docs/` to
  `documents/`. S3 routing rules only apply to the S3 website endpoint, which CloudFront does not
  use. The rule is kept for compatibility, but it has no effect on the CloudFront URL.
- **Single domain.** Only `domain` is added to the certificate and the CloudFront aliases. `www.`
  and other subdomains are not configured.
- **Resource names.** Changing resource names in `main.tf` makes Terraform destroy and recreate the
  affected resources.

## Costs

Costs are pay-as-you-go. The figures below are a rough estimate at the time of writing. Check the
pricing pages for current prices.

* **CloudFront**: charged per use.
  * Regional data transfer out to the internet: up to $0.140 per GB (first 10 GB).
  * Regional data transfer out to the origin: up to $0.160 per GB.
  * HTTP requests: up to $0.0220 per 10,000 requests.
  * Source: https://aws.amazon.com/cloudfront/pricing/
* **S3**: storage, requests and data transfer.
  * Storage: $0.023 per GB per month (first 50 TB).
  * Requests: up to $0.005 per 1,000 requests (GET requests from CloudFront are cheaper).
  * Data transfer to CloudFront is free.
  * Source: https://aws.amazon.com/s3/pricing/
* **ACM**: certificates are free for public certificates used with CloudFront.
* **Route53**:
  * $0.50 per hosted zone per month (first 25 zones).
  * $0.40 per million queries (first billion queries per month).

Besides the AWS costs, you pay for the domain, typically between 10 and 30 euro per year for
standard domains.

For a small site with under about 10,000 requests per month, the total is usually a few dollars per
month, mostly for the hosted zone and the domain.

No responsibility is taken for the correctness of this information.

## Development

Format and validate the code before committing:

```sh
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

## License

No license file is included in this repository. Until one is added, all rights are reserved by the
author.
