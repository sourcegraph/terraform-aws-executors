terraform {
  required_providers {
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.0, < 3.0"
    }
    aws = {
      source = "hashicorp/aws"
      # 5.76.0 added the python3.13 Lambda runtime.
      version = ">= 5.76.0, < 7.0"
    }
  }
}

provider "aws" {
  region = local.region

  default_tags {
    tags = {
      "Name"         = null
      "executor_tag" = null
      "deployment"   = "sourcegraph-executors"
    }
  }
}
