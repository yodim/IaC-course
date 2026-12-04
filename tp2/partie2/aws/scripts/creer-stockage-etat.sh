#!/bin/bash
# Étape 1 : crée le stockage de l'état Terraform du groupe, sur AWS.
# Usage : bash scripts/creer-stockage-etat.sh g1 [eu-west-3]
# À lancer une seule fois par groupe : ce compartiment est géré hors de Terraform
# et survit à terraform destroy.
set -euo pipefail

GROUPE="${1:?Usage : $0 <groupe> [region]}"
REGION="${2:-eu-west-3}"

# Le nom d'un compartiment S3 est unique dans tout AWS : le numéro du compte le rend unique.
COMPTE="$(aws sts get-caller-identity --query Account --output text)"
BUCKET="tfstate-${GROUPE}-${COMPTE}"

echo "Compte AWS    : ${COMPTE}"
echo "Compartiment  : ${BUCKET}"
echo "Région        : ${REGION}"

# Hors de us-east-1, la région du compartiment doit être précisée deux fois.
if [ "$REGION" = "us-east-1" ]; then
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" > /dev/null
else
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
    --create-bucket-configuration LocationConstraint="$REGION" > /dev/null
fi

# Versionnement : permet de récupérer une version précédente de l'état.
aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled

# Aucun accès public, même par erreur.
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# Chiffrement côté serveur (déjà actif par défaut sur les nouveaux compartiments).
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

echo
echo "Terminé. Nom à reporter dans envs/dev/backend.tf et envs/test/backend.tf :"
echo "  bucket = \"${BUCKET}\""
