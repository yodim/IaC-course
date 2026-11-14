# TP2, partie 2 : modules et état distant

Séance 3.

## Objectif

Partager l'état Terraform dans Azure, découper le code de la séance 2 en modules, puis déployer deux environnements (dev et test) à partir des mêmes modules.

## Déroulement

| Étape | Contenu |
| --- | --- |
| 1. Créer le stockage de l'état | Compte de stockage, conteneur, rôle d'accès |
| 2. Migrer l'état | Bloc `backend` et migration de l'état local |
| 3. Découper en modules | Modules `network` et `vm`, blocs `moved`, plan sans changement |
| 4. Déployer test | Dossier `envs/test`, autre clé d'état |
| 5. Tester le verrouillage | Deux commandes en même temps sur dev |
| 6. Dérive, puis destruction | Modifier le NSG dans le portail, corriger, détruire |

## Fichiers fournis

| Élément | Contenu | À faire |
| --- | --- | --- |
| `scripts/creer-stockage-etat.sh` | Crée le stockage de l'état (étape 1) | Le lancer une seule fois par groupe |
| `envs/dev/backend.tf` | Bloc `backend "azurerm"` | Mettre le nom du compte de stockage |
| `envs/dev/moved.tf` | Les deux premiers blocs `moved` | Écrire les six autres |
| `modules/network/` | `versions.tf` et fichiers à remplir | Écrire le module |
| `modules/vm/` | `versions.tf` et fichiers à remplir | Écrire le module |

## Point de départ : redéployer la séance 2

En début de séance, chaque groupe redéploie sa VM de la séance 2, sans modifier le code :

```bash
cd ~/<depot-du-groupe>/tp2
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init
terraform apply
```

Le plan doit annoncer 8 ressources à créer, et la connexion SSH doit fonctionner.

## Étape 1 : créer le stockage de l'état

Copier le dossier `scripts` dans `tp2`, puis lancer le script avec l'identifiant du groupe :

```bash
cp -r ~/IaC-course/tp2/partie2/scripts ~/<depot-du-groupe>/tp2/
bash scripts/creer-stockage-etat.sh g1
```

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

À retenir :

- Ces ressources sont créées hors de Terraform : elles hébergent l'état et survivent à `terraform destroy`. Elles servent jusqu'au projet.
- Le nom du compte doit être unique dans tout Azure : 3 à 24 minuscules et chiffres.
- Le rôle peut mettre quelques minutes à devenir actif.
- Notez le nom du compte affiché à la fin.

## Étape 2 : migrer l'état vers le backend

1. Copier `envs/dev/backend.tf` dans le dossier `tp2` (il rejoindra `envs/dev` à l'étape 3) et y mettre le nom du compte de stockage.
2. Lancer `terraform init -migrate-state`, puis répondre `yes` pour copier l'état local.
3. Vérifier dans le portail que le blob `dev.terraform.tfstate` existe.
4. Supprimer les fichiers `terraform.tfstate` locaux, devenus inutiles.
5. Lancer `terraform plan` : aucun changement attendu.

```bash
terraform init -migrate-state
terraform state list
terraform plan
```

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

Les deux modules et leur interface :

| Module | Contient | Entrées | Sorties |
| --- | --- | --- | --- |
| `network` | Groupe de ressources, réseau, sous-réseau, NSG, association | `prefix`, `location`, `address_space`, `allowed_ssh_ip`, `tags` | `resource_group_name`, `location`, `subnet_id` |
| `vm` | IP publique, carte réseau, VM | `prefix`, `location`, `resource_group_name`, `subnet_id`, `vm_size`, `admin_username`, `ssh_public_key`, `tags` | `public_ip` |

1. Créer `modules/network` et `modules/vm` (les fichiers fournis donnent la structure), et y déplacer le code des ressources. Gardez les mêmes noms de ressources et les mêmes noms dans Azure.
2. Déplacer les fichiers de la séance 2 dans `envs/dev`. Le `main.tf` de dev appelle les deux modules. Le bloc `provider` reste dans l'environnement, pas dans les modules.
3. Ajouter `moved.tf` dans `envs/dev`, avec un bloc par ressource (huit au total). Les deux premiers sont fournis.
4. Relancer `terraform init` dans `envs/dev` : même backend, donc même état.

Le module `vm` reçoit le contenu de la clé publique, pas son chemin : la lecture du fichier (`file("~/.ssh/id_rsa.pub")`) se fait dans l'environnement.

Résultat attendu de `terraform plan` :

```text
Plan: 0 to add, 0 to change, 0 to destroy.
```

Le plan liste huit ressources déplacées (« has moved to ») et aucune modification. Lancez ensuite `terraform apply` pour enregistrer les déplacements dans l'état.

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

Valeurs de test, dans `envs/test/terraform.tfvars` :

```hcl
groupe         = "g1"
prefix         = "tp2-g1-test"
address_space  = ["10.1.0.0/16"]
allowed_ssh_ip = "203.0.113.10"
```

Supprimez bien `.terraform` avant l'init : sinon Terraform propose de migrer l'état de dev vers test.

À vérifier :

- le plan annonce huit ressources à créer ;
- deux groupes de ressources dans le portail ;
- deux blobs dans le conteneur `tfstate`.

## Étape 5 : tester le verrouillage

1. Terminal 1, dans `envs/dev` : `terraform apply`. Laisser la question de confirmation ouverte.
2. Terminal 2, dans `envs/dev`, au même moment : `terraform plan`. Lire l'erreur : qui détient le verrou, et pour quelle opération ?
3. Terminal 1 répond `no`. Terminal 2 relance son plan : il passe.

Question : pourquoi ne faut-il jamais utiliser `terraform force-unlock` pendant qu'un collègue travaille ?

## Étape 6 : provoquer une dérive, puis détruire

1. Dans le portail, sur le NSG de dev, changer la source de la règle SSH en `Any`.
2. Lancer `terraform plan -refresh-only` et lire la dérive détectée.
3. Lancer `terraform apply` : la règle revient à l'IP de la salle.
4. Détruire `envs/test`, puis `envs/dev`, avec `terraform destroy`.

Gardez le compte de stockage de l'état.

Question : que se serait-il passé si la règle était restée ouverte à tout Internet jusqu'à la prochaine exécution de Terraform ?

## Captures à garder

- Le plan vide après les blocs `moved`.
- L'erreur de verrouillage.
- La dérive détectée par `plan -refresh-only`.
- Les deux blobs d'état dans le conteneur.

## Question de réflexion

Le pipeline de la séance 6 devra lire l'état et poser le verrou : avec quelle identité, et quels droits minimum ?

## Pour la séance 4

- Pousser le code (modules et envs) sur la branche principale du dépôt du groupe.
- Garder le compte de stockage de l'état : il sert jusqu'au projet.
- Vérifier qu'Ansible fonctionne dans WSL : `ansible --version`.
- Relire les sorties Terraform : elles alimenteront l'inventaire Ansible.
