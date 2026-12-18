terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0, < 7.0"
    }

    github = {
      source  = "integrations/github"
      version = ">= 6.13, < 7.0"
    }
  }
}
