terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# Create ECR repos for each microservice (if not present)
resource "aws_ecr_repository" "repos" {
  for_each = toset(var.ecr_repos)
  name     = each.value
  image_scanning_configuration {
    scan_on_push = true
  }
}

# DynamoDB for posts
resource "aws_dynamodb_table" "posts" {
  name         = var.ddb_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "post_id"

  attribute {
    name = "post_id"
    type = "S"
  }

  tags = {
    Project = "ai-blog"
  }
}

# SNS topic for notifications & alarms
resource "aws_sns_topic" "alerts" {
  name = "ai-blog-alerts"
}

resource "aws_sns_topic_subscription" "email_sub" {
  count     = var.sns_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.sns_email
}

# IAM role for App Runner to access DynamoDB & SNS & Comprehend (if needed)
resource "aws_iam_role" "apprunner_role" {
  name = "apprunner-exec-role-ai-blog"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = { Service = "tasks.apprunner.amazonaws.com" }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_policy" "apprunner_policy" {
  name        = "apprunner-ai-blog-policy"
  description = "Allow App Runner to access DynamoDB, SNS, and Comprehend (if used)"
  policy      = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:Scan",
          "dynamodb:GetItem",
          "dynamodb:Query",
          "dynamodb:UpdateItem"
        ]
        Resource = aws_dynamodb_table.posts.arn
      },
      {
        Effect = "Allow"
        Action = [
          "sns:Publish"
        ]
        Resource = aws_sns_topic.alerts.arn
      },
      {
        Effect = "Allow"
        Action = [
          "comprehend:DetectSentiment",
          "comprehend:DetectEntities",
          "comprehend:DetectKeyPhrases"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "apprunner_policy_attach" {
  role       = aws_iam_role.apprunner_role.name
  policy_arn = aws_iam_policy.apprunner_policy.arn
}

# App Runner services (one per microservice)
# We'll create an App Runner service per ECR repo, using the image_tag passed
resource "aws_apprunner_service" "services" {
  for_each = toset(var.ecr_repos)

  service_name = "${each.value}-service"

  source_configuration {
    image_repository {
      image_identifier      = "${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/${each.value}:${var.image_tag}"
      image_repository_type = "ECR"
      image_configuration {
        port = "8080"
        runtime_environment_variables = {
          # set common envs
          "DDB_TABLE"     = var.ddb_table_name
          "AWS_REGION"    = var.aws_region
          "SNS_TOPIC_ARN" = aws_sns_topic.alerts.arn
        }
      }
    }
    authentication_configuration {
      # App Runner can pull from same-account ECR automatically in many cases.
      # If needed, you can configure connection_arn or service role.
    }
  }

  instance_configuration {
    cpu    = "1024"
    memory = "2048"
  }

  auto_scaling_configuration_arn = null

  tags = {
    Project = "ai-blog"
    Service = each.value
  }
}

# CloudWatch alarms: CPUUtilization per App Runner service
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  for_each = aws_apprunner_service.services

  alarm_name          = "${each.key}-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "CPUUtilization"
  namespace           = "AWS/AppRunner"
  statistic           = "Average"
  period              = 60
  threshold           = 75

  dimensions = {
    ServiceName = each.value.service_name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}

output "apprunner_urls" {
  description = "App Runner service URLs"
  value = { for k, s in aws_apprunner_service.services : k => s.service_url }
}

output "dynamodb_table" {
  value = aws_dynamodb_table.posts.name
}

output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}
