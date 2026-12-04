# Le nom du compartiment est celui affiché par scripts/creer-stockage-etat.sh.
# Le bloc backend n'accepte pas de variables : la valeur est écrite en dur.
# use_lockfile pose le verrou dans le compartiment lui-même (fichier .tflock),
# sans table DynamoDB.
terraform {
  backend "s3" {
    bucket       = "tfstate-g1-123456789012" # à remplacer
    key          = "dev.terraform.tfstate"
    region       = "eu-west-3"
    encrypt      = true
    use_lockfile = true
  }
}
