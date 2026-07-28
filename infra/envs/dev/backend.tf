#terraform {
#  backend "s3" {
#    bucket         = "hotelbook-terraform-state-dev"
#    key            = "dev/terraform.tfstate"
#    region         = "us-east-1"
#    dynamodb_table = "hotelbook-terraform-locks-dev"
#    encrypt        = true
#  }
#}
