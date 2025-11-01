variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "aws_account_id" {
  type = string
}

variable "image_tag" {
  type = string
}

variable "ecr_repos" {
  type = list(string)
  default = ["blog-svc", "senti-svc", "notify-svc"]
}

variable "ddb_table_name" {
  type    = string
  default = "ai_blog_posts"
}

variable "sns_email" {
  type    = string
  default = ""  # e.g. your email to confirm subscription
}
