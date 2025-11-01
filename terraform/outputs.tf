output "apprunner_service_urls" {
  value = { for k, v in aws_apprunner_service.services : k => v.service_url }
  description = "Map of service-name => URL"
}

output "ddb_table_name" {
  value = aws_dynamodb_table.posts.name
}

output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}
