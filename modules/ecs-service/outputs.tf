output "cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "service_name" {
  value = aws_ecs_service.app.name
}

output "task_family" {
  value = aws_ecs_task_definition.app.family
}

output "tasks_security_group_id" {
  value = aws_security_group.tasks.id
}

output "task_role_arns" {
  description = "Roles the deploy role may pass to ECS."
  value       = [aws_iam_role.execution.arn, aws_iam_role.task.arn]
}
