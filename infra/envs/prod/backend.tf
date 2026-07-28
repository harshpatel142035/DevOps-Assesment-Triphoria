#terraform {
#  backend "s3" {
#    bucket         = "hotelbook-terraform-state-prod"
#    key            = "prod/terraform.tfstate"
#    region         = "us-east-1"
#    dynamodb_table = "hotelbook-terraform-locks-prod"
#    encrypt        = true
#  }
#}
