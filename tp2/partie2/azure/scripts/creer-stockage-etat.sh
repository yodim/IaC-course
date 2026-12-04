#!/bin/bash
# Étape 1 : crée le stockage de l'état Terraform du groupe.
# Usage : bash scripts/creer-stockage-etat.sh g1 [francecentral]
# À lancer une seule fois par groupe : ces ressources sont gérées hors de Terraform
# et survivent à terraform destroy.
set -euo pipefail

GROUPE="${1:?Usage : $0 <groupe> [region]}"
LOCATION="${2:-francecentral}"
RG="rg-tfstate-${GROUPE}"
SA="sttfstate${GROUPE}${RANDOM}" # unique dans Azure : 3 à 24 minuscules et chiffres

echo "Groupe de ressources : ${RG}"
echo "Compte de stockage   : ${SA}"

az provider register --namespace Microsoft.Storage --wait
az group create -n "$RG" -l "$LOCATION" -o none

az storage account create -n "$SA" -g "$RG" -l "$LOCATION" \
  --sku Standard_LRS --min-tls-version TLS1_2 \
  --allow-blob-public-access false -o none

# Versionnement des blobs : permet de récupérer une version précédente de l'état.
az storage account blob-service-properties update \
  -n "$SA" -g "$RG" --enable-versioning true -o none

# Création par l'API de gestion : ne dépend pas du rôle sur les données.
az storage container-rm create -n tfstate --storage-account "$SA" -g "$RG" -o none

# Rôle nécessaire au backend avec use_azuread_auth = true.
az role assignment create --role "Storage Blob Data Contributor" \
  --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --scope "$(az storage account show -n "$SA" -g "$RG" --query id -o tsv)" -o none

echo
echo "Terminé. Nom à reporter dans envs/dev/backend.tf et envs/test/backend.tf :"
echo "  storage_account_name = \"${SA}\""
echo "Le rôle peut mettre quelques minutes à devenir actif."
