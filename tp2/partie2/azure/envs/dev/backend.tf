# Le nom du compte de stockage est celui affiché par scripts/creer-stockage-etat.sh.
# Le bloc backend n'accepte pas de variables : la valeur est écrite en dur.
terraform {
  backend "azurerm" {
    use_cli              = true
    use_azuread_auth     = true
    storage_account_name = "sttfstateg1XXXXX" # à remplacer
    container_name       = "tfstate"
    key                  = "dev.terraform.tfstate"
  }
}
