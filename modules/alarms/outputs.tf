output "topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "confirm_subscription_reminder" {
  value = "Open the confirmation email sent to ${var.alert_email} and click the link, then run scripts/check-sns-subscription.sh ${aws_sns_topic.alerts.arn}"
}
