# Un module déclare les providers dont il a besoin, sans les configurer :
# la configuration (bloc provider) reste dans l'environnement qui l'appelle.
terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.23"
    }
  }
}
