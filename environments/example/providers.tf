terraform {
  required_version = ">= 1.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.81"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.5"
    }
  }

  # One state per environment, in an encrypted bucket with locking. Fill in and uncomment:
  # backend "s3" {
  #   bucket         = "example-tfstate-123456789012"
  #   key            = "myapp/example/terraform.tfstate"
  #   region         = "eu-west-1"
  #   encrypt        = true
  #   dynamodb_table = "example-tfstate-lock"
  # }
}

locals {
  # Every resource gets these tags. The ECS service propagates them to its tasks,
  # which is what makes Fargate cost attributable per project in Cost Explorer.
  default_tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = local.default_tags
  }
}

# WAF for CloudFront must be created in us-east-1.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = local.default_tags
  }
}
