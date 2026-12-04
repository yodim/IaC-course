# TP2, partie 2 : modules et état distant

Séance 3.

## Objectif

Partager l'état Terraform dans le cloud, découper le code de la séance 2 en modules, puis déployer deux environnements (dev et test) à partir des mêmes modules.

Le TP existe en deux versions, Azure et AWS : les étapes et les questions sont les mêmes, seul le code change.

| | Azure | AWS |
| --- | --- | --- |
| Dossier de départ | `azure/` | `aws/` |
| Stockage de l'état | Compte de stockage et conteneur `tfstate` | Compartiment S3 |
| Backend | `azurerm` | `s3` |
| Verrou de l'état | Bail posé sur le blob | Fichier `.tflock` dans le compartiment |
| Ressources de la séance 2 | 8 | 9 |
| Version de Terraform | 1.6 ou plus | 1.15 ou plus (pour que le backend accepte `aws login`) |

Dans la suite, `<cloud>` vaut `azure` ou `aws`.

## Déroulement

| Étape | Contenu |
| --- | --- |
| 1. Créer le stockage de l'état | Azure : compte de stockage, conteneur, rôle d'accès. AWS : compartiment S3 |
| 2. Migrer l'état | Bloc `backend` et migration de l'état local |
| 3. Découper en modules | Modules `network` et `vm`, blocs `moved`, plan sans changement |
| 4. Déployer test | Dossier `envs/test`, autre clé d'état |
| 5. Tester le verrouillage | Deux commandes en même temps sur dev |
| 6. Dérive, puis destruction | Ouvrir la règle SSH à la main, corriger, détruire |

## Fichiers fournis

Dans `azure/` et dans `aws/` :

| Élément | Contenu | À faire |
| --- | --- | --- |
| `scripts/creer-stockage-etat.sh` | Crée le stockage de l'état (étape 1) | Le lancer une seule fois par groupe |
| `envs/dev/backend.tf` | Bloc `backend` | Mettre le nom du compte de stockage (Azure) ou du compartiment (AWS) |
| `envs/dev/moved.tf` | Les deux premiers blocs `moved` | Écrire les autres |
| `modules/network/` | `versions.tf` et fichiers à remplir | Écrire le module |
| `modules/vm/` | `versions.tf` et fichiers à remplir | Écrire le module |

## Point de départ : redéployer la séance 2

En début de séance, chaque groupe redéploie sa VM de la séance 2, sans modifier le code.

Sur Azure :

```bash
cd ~/<depot-du-groupe>/tp2
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init
terraform apply
```

Sur AWS :

```bash
cd ~/<depot-du-groupe>/tp2
aws login                  # si la session de la séance 2 a expiré
terraform init
terraform apply
```

Le plan doit annoncer 8 ressources à créer sur Azure, 9 sur AWS, et la connexion SSH doit fonctionner.

## Étape 1 : créer le stockage de l'état

Copier le dossier `scripts` dans `tp2`, puis lancer le script avec l'identifiant du groupe :

```bash
cp -r ~/IaC-course/tp2/partie2/<cloud>/scripts ~/<depot-du-groupe>/tp2/
bash scripts/creer-stockage-etat.sh g1
```

### Azure

Le script enchaîne les commandes suivantes :

```bash
GROUPE=g1
RG=rg-tfstate-$GROUPE
SA=sttfstate$GROUPE$RANDOM      # nom unique dans Azure

az provider register --namespace Microsoft.Storage
az group create -n $RG -l francecentral
az storage account create -n $SA -g $RG -l francecentral \
  --sku Standard_LRS --min-tls-version TLS1_2 \
  --allow-blob-public-access false
az storage account blob-service-properties update \
  -n $SA -g $RG --enable-versioning true
az storage container-rm create -n tfstate \
  --storage-account $SA -g $RG
az role assignment create --role "Storage Blob Data Contributor" \
  --assignee $(az ad signed-in-user show --query id -o tsv) \
  --scope $(az storage account show -n $SA -g $RG --query id -o tsv)
```

- Le nom du compte doit être unique dans tout Azure : 3 à 24 minuscules et chiffres.
- Le rôle peut mettre quelques minutes à devenir actif.

### AWS

Le script enchaîne les commandes suivantes :

```bash
GROUPE=g1
COMPTE=$(aws sts get-caller-identity --query Account --output text)
BUCKET=tfstate-$GROUPE-$COMPTE  # nom unique dans tout AWS

aws s3api create-bucket --bucket $BUCKET --region eu-west-3 \
  --create-bucket-configuration LocationConstraint=eu-west-3
aws s3api put-bucket-versioning --bucket $BUCKET \
  --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket $BUCKET \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket $BUCKET \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
```

- Le nom d'un compartiment est unique dans tout AWS : le numéro du compte évite les doublons.
- Aucun rôle à donner : l'utilisateur `terraform` de la séance 2 a déjà tous les droits sur le compte.

### Dans les deux cas

- Ces ressources sont créées hors de Terraform : elles hébergent l'état et survivent à `terraform destroy`. Elles servent jusqu'au projet.
- Notez le nom affiché à la fin.

## Étape 2 : migrer l'état vers le backend

1. Copier `<cloud>/envs/dev/backend.tf` dans le dossier `tp2` (il rejoindra `envs/dev` à l'étape 3) et y mettre le nom du compte de stockage ou du compartiment.
2. Lancer `terraform init -migrate-state`, puis répondre `yes` pour copier l'état local.
3. Vérifier que l'état est bien arrivé : le blob `dev.terraform.tfstate` dans le portail Azure, ou l'objet `dev.terraform.tfstate` dans la console S3.
4. Supprimer les fichiers `terraform.tfstate` locaux, devenus inutiles.
5. Lancer `terraform plan` : aucun changement attendu.

```bash
terraform init -migrate-state
terraform state list
terraform plan
```

Sur AWS, le backend lit la session `aws login` à partir de Terraform 1.15 (`terraform version` pour vérifier). Avec une version plus ancienne, ou si `terraform init` répond `No valid credential sources found`, exportez la session dans le terminal avant de relancer :

```bash
eval "$(aws configure export-credentials --format env)"
```

Le groupe qui utilise une clé d'accès (`aws configure`) n'a rien à faire.

## Étape 3 : découper en modules

Arborescence cible du dossier `tp2` :

```text
tp2/
├── scripts/
│   └── creer-stockage-etat.sh
├── modules/
│   ├── network/
│   └── vm/
└── envs/
    ├── dev/
    └── test/
```

Les deux modules et leur interface, sur Azure :

| Module | Contient | Entrées | Sorties |
| --- | --- | --- | --- |
| `network` | Groupe de ressources, réseau, sous-réseau, NSG, association | `prefix`, `location`, `address_space`, `allowed_ssh_ip`, `tags` | `resource_group_name`, `location`, `subnet_id` |
| `vm` | IP publique, carte réseau, VM | `prefix`, `location`, `resource_group_name`, `subnet_id`, `vm_size`, `admin_username`, `ssh_public_key`, `tags` | `public_ip` |

Sur AWS :

| Module | Contient | Entrées | Sorties |
| --- | --- | --- | --- |
| `network` | VPC, passerelle Internet, sous-réseau, table de routage et association, groupe de sécurité et ses deux règles | `prefix`, `vpc_cidr`, `allowed_ssh_ip` | `subnet_id`, `security_group_id` |
| `vm` | Image Ubuntu (source de données), instance | `prefix`, `subnet_id`, `security_group_id`, `instance_type`, `admin_username`, `ssh_public_key` | `public_ip` |

1. Copier `<cloud>/modules` dans `tp2`, et y déplacer le code des ressources. Gardez les mêmes noms de ressources et les mêmes noms dans le cloud.
2. Déplacer les fichiers de la séance 2 dans `envs/dev`. Le `main.tf` de dev appelle les deux modules. Le bloc `provider` reste dans l'environnement, pas dans les modules.
3. Ajouter `<cloud>/envs/dev/moved.tf` dans `envs/dev`, avec un bloc par ressource : huit sur Azure, neuf sur AWS. Les deux premiers sont fournis.
4. Relancer `terraform init` dans `envs/dev` : même backend, donc même état.

Le module `vm` reçoit le contenu de la clé publique, pas son chemin : la lecture du fichier (`file("~/.ssh/id_rsa.pub")`) se fait dans l'environnement.

Sur AWS :

- Les étiquettes communes restent dans le bloc `default_tags` du provider, dans l'environnement.
- Les sources de données (`aws_ami`, `aws_availability_zones`) suivent leurs ressources dans les modules, mais n'ont pas besoin de bloc `moved`.
- Le texte produit par `user_data` doit rester identique à celui de la séance 2, au caractère près : avec `user_data_replace_on_change = true`, la moindre différence recrée la VM.

Résultat attendu de `terraform plan` :

```text
Plan: 0 to add, 0 to change, 0 to destroy.
```

Le plan liste les ressources déplacées (« has moved to ») et aucune modification. Lancez ensuite `terraform apply` pour enregistrer les déplacements dans l'état.

Si le plan annonce une destruction, ne pas appliquer : il manque un bloc `moved`, une adresse est mal écrite, ou un nom a changé.

## Étape 4 : l'environnement test

```bash
cp -r envs/dev envs/test
cd envs/test
rm moved.tf
rm -rf .terraform
# backend.tf : key = "test.terraform.tfstate"
# terraform.tfvars : valeurs de test
terraform init
terraform plan -out test.plan
terraform apply test.plan
```

Valeurs de test, dans `envs/test/terraform.tfvars`, sur Azure :

```hcl
groupe         = "g1"
prefix         = "tp2-g1-test"
address_space  = ["10.1.0.0/16"]
allowed_ssh_ip = "203.0.113.10"
```

Sur AWS :

```hcl
groupe         = "g1"
prefix         = "tp2-g1-test"
vpc_cidr       = "10.1.0.0/16"
allowed_ssh_ip = "203.0.113.10"
```

Supprimez bien `.terraform` avant l'init : sinon Terraform propose de migrer l'état de dev vers test.

À vérifier :

- le plan annonce huit ressources à créer sur Azure, neuf sur AWS ;
- deux groupes de ressources dans le portail, ou deux VPC dans la console ;
- deux fichiers d'état dans le conteneur `tfstate` ou dans le compartiment.

## Étape 5 : tester le verrouillage

1. Terminal 1, dans `envs/dev` : `terraform apply`. Laisser la question de confirmation ouverte.
2. Terminal 2, dans `envs/dev`, au même moment : `terraform plan`. Lire l'erreur : qui détient le verrou, et pour quelle opération ?
3. Terminal 1 répond `no`. Terminal 2 relance son plan : il passe.

Sur AWS, pendant que le terminal 1 attend, le fichier `dev.terraform.tfstate.tflock` est visible dans le compartiment.

Question : pourquoi ne faut-il jamais utiliser `terraform force-unlock` pendant qu'un collègue travaille ?

## Étape 6 : provoquer une dérive, puis détruire

1. Ouvrir la règle SSH de dev à tout Internet, à la main : dans le portail Azure, sur le NSG, source `Any` ; dans la console AWS (EC2, Groupes de sécurité), sur le groupe de sécurité, source `0.0.0.0/0`.
2. Lancer `terraform plan -refresh-only` et lire la dérive détectée.
3. Lancer `terraform apply` : la règle revient à l'IP de la salle.
4. Détruire `envs/test`, puis `envs/dev`, avec `terraform destroy`.

Gardez le stockage de l'état (compte de stockage ou compartiment).

Question : que se serait-il passé si la règle était restée ouverte à tout Internet jusqu'à la prochaine exécution de Terraform ?

## Captures à garder

- Le plan vide après les blocs `moved`.
- L'erreur de verrouillage.
- La dérive détectée par `plan -refresh-only`.
- Les deux fichiers d'état dans le conteneur ou le compartiment.

## Rapport à rendre

Chaque groupe rend un rapport en PDF, de 3 à 5 pages avec les captures. Il explique ce que vous avez fait, étape par étape, avec les réponses aux questions (étapes 5 et 6, et question de réflexion).

Un `README.md` dans le dossier `tp2` est souhaitable.

## Question de réflexion

Le pipeline de la séance 6 devra lire l'état et poser le verrou : avec quelle identité, et quels droits minimum ?

## Pour la séance 4

- Pousser le code (modules et envs) sur la branche principale du dépôt du groupe.
- Garder le stockage de l'état : il sert jusqu'au projet.
- Vérifier qu'Ansible fonctionne dans WSL : `ansible --version`.
- Relire les sorties Terraform : elles alimenteront l'inventaire Ansible.
