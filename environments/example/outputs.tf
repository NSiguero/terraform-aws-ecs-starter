output "url" {
  description = "Do not share it before the first image is deployed: an empty origin answers 502, not a page."
  value       = "https://${module.cloudfront.domain_name}"
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}

output "deploy_role_arn" {
  description = "Role for the GitHub Actions workflow."
  value       = module.github_oidc.role_arn
}

output "confirm_subscription" {
  value = module.alarms.confirm_subscription_reminder
}
