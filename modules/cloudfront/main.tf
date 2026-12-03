# WAFv2 web ACLs for CloudFront must live in us-east-1, hence the provider alias.
resource "aws_wafv2_web_acl" "this" {
  provider = aws.us_east_1

  name  = "${var.name}-cf"
  scope = "CLOUDFRONT"

  default_action {
    allow {}
  }

  rule {
    name     = "rate-limit"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = var.rate_limit_per_5min
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.name}-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.name}-cf"
    sampled_requests_enabled   = true
  }
}

# AWS managed policies, referenced by their fixed ids.
locals {
  caching_disabled_policy_id           = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad" # CachingDisabled
  all_viewer_except_host_header_policy = "b689b0a8-53d0-40ab-baf2-68738e2966ac" # AllViewerExceptHostHeader
}

resource "aws_cloudfront_distribution" "this" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = var.name
  web_acl_id      = aws_wafv2_web_acl.this.arn
  price_class     = "PriceClass_100"

  origin {
    origin_id   = "alb"
    domain_name = var.alb_dns_name

    # The secret header proves the request came through this distribution (and so
    # through the WAF). The ALB answers 403 to anything without it.
    custom_header {
      name  = var.origin_header_name
      value = var.origin_secret
    }

    # CloudFront to ALB is plain HTTP here so the example needs no domain or
    # certificate. For production traffic with sensitive data, give the ALB an ACM
    # certificate on a real domain and switch this to https-only.
    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id         = "alb"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = local.caching_disabled_policy_id
    origin_request_policy_id = local.all_viewer_except_host_header_policy
    compress                 = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
