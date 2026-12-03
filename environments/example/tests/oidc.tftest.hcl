# Offline checks with mocked providers: no AWS account or credentials needed.
# A run block without asserts passes when the plan succeeds.
# Run with: terraform -chdir=environments/example test

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    }
  }

  # Policy documents are computed by the provider; the mock must return a valid JSON object.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_data "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    }
  }
}

mock_provider "aws" {
  alias = "us_east_1"
}

mock_provider "random" {}

run "creates_the_oidc_provider_by_default" {
  command = plan
}

# Regression: with create_oidc_provider = false the trust policy used to get a null
# principal ("Null value found in list") because no provider ARN was ever passed.
run "reuses_an_existing_oidc_provider" {
  command = plan

  variables {
    create_oidc_provider = false
  }
}

run "rejects_a_project_name_that_breaks_the_alb_name_limit" {
  command = plan

  variables {
    project = "a-very-long-project-name"
  }

  expect_failures = [var.project]
}
