output "role_arn" {
  description = "Put this in the workflow as the role to assume."
  value       = aws_iam_role.deploy.arn
}
