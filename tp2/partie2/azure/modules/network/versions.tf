# Un module déclare les providers dont il a besoin, sans les configurer :
# la configuration (bloc provider) reste dans l'environnement qui l'appelle.
terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}
