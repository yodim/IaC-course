# TP3, partie 1 : configurer les VM avec Ansible

Séance 4.

## Objectif

Configurer une machine Ubuntu avec Ansible (comptes de l'équipe, pare-feu, PostgreSQL), puis montrer que le playbook est idempotent.

La machine peut être la VM du TP2, dans le cloud, une VM locale ou un serveur sur site. Le TP ne dépend pas des séances précédentes : un groupe qui n'a pas de VM dans le cloud le fait sur une autre cible.

## Déroulement

| Étape | Contenu |
| --- | --- |
| 0. Préparer la cible | VM du TP2, VM locale ou serveur sur site, ou WSL en dernier recours |
| 1. Construire l'inventaire | Inventaire de la cible, `ansible.cfg`, premier ping |
| 2. Commandes ad hoc | Facts, commande simple, paquet installé deux fois |
| 3. Organiser les variables | `group_vars` all et db, clés SSH de l'équipe |
| 4. Configuration de base | Paquets, comptes, sudo, pare-feu |
| 5. PostgreSQL | Modèle, handler, base et utilisateur |
| 6. Vérifier et relancer | `--check --diff`, puis `changed=0` |

## Fichiers fournis

| Élément | Contenu | À faire |
| --- | --- | --- |
| `ansible.cfg` | Configuration d'Ansible pour le dossier | Rien, à relire |
| `scripts/generer-inventaire.sh` | Écrit `inventory/hosts.yml` depuis la sortie Terraform | VM du TP2 seulement : le lancer après chaque déploiement |
| `inventory/group_vars/all.yml` | Paquets de base et membres du groupe | Mettre les prénoms des membres |
| `inventory/group_vars/db.yml` | Paramètres de PostgreSQL | Rien |
| `site.yml` | Les deux plays, en partie écrits | Compléter les tâches et le handler |
| `templates/tp3.conf.j2` | Modèle de configuration de PostgreSQL | Le compléter |
| `.gitignore` | Seules les clés publiques vont dans le dépôt | Rien |

## Choisir sa cible

La cible est une machine Ubuntu 24.04 qu'Ansible configure. Les étapes 2 à 6 sont les mêmes pour toutes les cibles : seuls la préparation et l'inventaire changent.

| | VM du TP2 | VM locale ou serveur sur site | WSL seul |
| --- | --- | --- | --- |
| Machine | VM de l'environnement dev (Azure ou AWS) | Ubuntu Server 24.04 sur VirtualBox, Hyper-V, VMware, Proxmox, ou un serveur de la salle | Votre propre distribution Ubuntu de WSL |
| Connexion | SSH, compte `azureuser`, clé `~/.ssh/id_rsa` | SSH, votre compte sur la machine, clé `~/.ssh/id_rsa` | Aucune : Ansible agit en local |
| Préparation | Redéployer dev | Copier la clé, régler sudo, une seule fois | Vérifier systemd |
| Inventaire | Généré par `scripts/generer-inventaire.sh` | Écrit à la main | Écrit à la main |

Une VM, dans le cloud ou sur site, est la cible conseillée. WSL seul est une solution de repli : sans SSH ni pare-feu, une partie du TP n'a plus d'objet.

## Avant de commencer

- Travaillez dans le dossier personnel de WSL (`~/`), pas sous `/mnt/c` : Ansible ignore un `ansible.cfg` placé dans un dossier modifiable par tous.
- Copiez les fichiers fournis dans un dossier `tp3` du dépôt du groupe :

  ```bash
  cp -r ~/IaC-course/tp3/partie1 ~/<depot-du-groupe>/tp3
  cd ~/<depot-du-groupe>/tp3
  ```

- Installez les collections utilisées par le playbook, si elles manquent :

  ```bash
  ansible-galaxy collection install ansible.posix community.general community.postgresql
  ```

- Vérifiez que vous avez une paire de clés `~/.ssh/id_rsa` (créée en séance 2). Sinon : `ssh-keygen -t rsa -b 4096`.

## Étape 0 : préparer la cible

### VM du TP2

```bash
terraform -chdir=~/<depot-du-groupe>/tp2/envs/dev apply
```

Sur AWS, relancez d'abord `aws login` si la session a expiré.

Rien d'autre à faire : au premier démarrage de la VM, cloud-init a créé le compte `azureuser`, y a installé votre clé publique et lui a donné `sudo` sans mot de passe.

### VM locale ou serveur sur site

Il faut une machine Ubuntu Server 24.04 avec un serveur SSH, et le compte créé à l'installation. Depuis WSL, une seule fois :

```bash
ssh-copy-id -i ~/.ssh/id_rsa.pub <compte>@<ip>   # le mot de passe est demandé une dernière fois
ssh <compte>@<ip>                                # doit maintenant entrer sans mot de passe
```

Puis, sur la machine, autorisez `sudo` sans mot de passe pour ce compte :

```bash
echo "<compte> ALL=(ALL) NOPASSWD:ALL" | sudo tee /etc/sudoers.d/90-ansible
sudo chmod 0440 /etc/sudoers.d/90-ansible
```

Si vous préférez garder le mot de passe de `sudo`, ajoutez `-K` aux commandes `ansible` avec `-b` et à `ansible-playbook` : Ansible le demandera au lancement.

Testez `ssh <compte>@<ip>` depuis WSL avant d'aller plus loin. Une VM en accès par pont, ou un serveur de la salle, est joignable directement. Avec certains réseaux virtuels (commutateur par défaut de Hyper-V, NAT de VirtualBox), WSL ne voit pas la VM sans réglage supplémentaire.

### WSL seul

Le playbook s'applique à votre propre distribution : il y crée les comptes de l'équipe et y installe PostgreSQL.

- `systemctl is-system-running` doit répondre `running` ou `degraded`. Sinon, ajoutez `[boot]` puis `systemd=true` dans `/etc/wsl.conf`, lancez `wsl --shutdown` dans PowerShell, puis rouvrez WSL.
- `pg_version`, dans `group_vars/db.yml`, suit la version d'Ubuntu : `"16"` pour 24.04, `"14"` pour 22.04 (`lsb_release -r` pour vérifier).
- Ajoutez `-K` aux commandes `ansible` avec `-b` et à `ansible-playbook` : `sudo` demande votre mot de passe.

## Étape 1 : construire l'inventaire

### VM du TP2

```bash
bash scripts/generer-inventaire.sh
```

Le script lit l'IP de la VM avec `terraform output -raw public_ip` et écrit `inventory/hosts.yml`, avec la VM dans le groupe `db` et le compte `azureuser`. Il accepte deux arguments facultatifs : le dossier de l'environnement (`../tp2/envs/dev` par défaut) et le nom de l'hôte (`vm-tp2-g1` par défaut, à adapter au numéro du groupe).

Il est à relancer après chaque redéploiement, puisque l'IP change. Si SSH refuse la connexion à cause d'une clé d'hôte qui a changé, supprimer l'ancienne entrée avec `ssh-keygen -R <ip>`.

### VM locale ou serveur sur site

Écrivez `inventory/hosts.yml` :

```yaml
all:
  vars:
    ansible_ssh_common_args: "-o StrictHostKeyChecking=accept-new"
  children:
    db:
      hosts:
        vm-locale:
          ansible_host: 192.168.1.50   # IP de la machine
          ansible_user: mehdi          # votre compte sur la machine
```

### WSL seul

Écrivez `inventory/hosts.yml` :

```yaml
all:
  children:
    db:
      hosts:
        wsl:
          ansible_connection: local
          ansible_python_interpreter: /usr/bin/python3
```

### Dans tous les cas

```bash
ansible-inventory --graph
ansible all -m ansible.builtin.ping
```

Résultat attendu : `"ping": "pong"`.

## Étape 2 : commandes ad hoc

Depuis le dossier `tp3` :

```bash
# 1. Mémoire de la machine, lue dans les facts
ansible all -m ansible.builtin.setup -a "filter=ansible_memtotal_mb"

# 2. Une commande simple
ansible all -a "uptime"

# 3. Installer htop, deux fois de suite
ansible all -b -m ansible.builtin.apt -a "name=htop update_cache=true"
ansible all -b -m ansible.builtin.apt -a "name=htop"
```

Notez, pour chaque commande, le statut affiché : `SUCCESS` ou `CHANGED`.

Question : la commande `uptime` affiche `CHANGED` alors qu'elle ne modifie rien. Pourquoi ? Et pourquoi la deuxième commande `apt` affiche-t-elle `SUCCESS` ?

## Étape 3 : organiser les variables

Arborescence du dossier `tp3` :

```text
tp3/
├── ansible.cfg
├── site.yml
├── inventory/
│   ├── hosts.yml
│   └── group_vars/
│       ├── all.yml
│       └── db.yml
├── templates/
│   └── tp3.conf.j2
├── scripts/
│   └── generer-inventaire.sh
└── files/cles/
    ├── amina.pub
    └── karim.pub
```

1. Dans `group_vars/all.yml`, remplacez la liste `admins` par les prénoms des membres du groupe.
2. Chaque membre dépose sa clé publique dans `files/cles/<nom>.pub` :

   ```bash
   mkdir -p files/cles
   ssh-keygen -t ed25519            # seulement si vous n'avez pas encore de clé
   cp ~/.ssh/id_ed25519.pub files/cles/<nom>.pub
   ```

À noter :

- `acl` est nécessaire pour agir avec le compte `postgres`.
- Le mot de passe en clair dans `db.yml` est provisoire : il sera chiffré avec Ansible Vault en séance 5.

## Étape 4 : configuration de base

Le premier play de `site.yml`, dans l'ordre :

1. Paquets de base
2. Groupe `admins`
3. Un compte par membre
4. Clé SSH de chaque membre
5. `sudo` sans mot de passe
6. SSH autorisé, puis pare-feu actif

Les tâches 4 à 6 sont fournies. Écrivez les tâches 1 à 3, avec les modules `ansible.builtin.apt`, `ansible.builtin.group` et `ansible.builtin.user`.

Autoriser SSH avant d'activer le pare-feu : dans l'ordre inverse, Ansible perd sa connexion à la machine.

Les deux tâches du pare-feu portent l'étiquette `pare-feu`. Sur WSL seul, ne les lancez pas : `ansible-playbook site.yml -K --skip-tags pare-feu`.

Vérification, sur une VM : chaque membre se connecte avec son propre compte et sa propre clé (`ssh amina@<ip>`), puis lance `sudo -n true`, qui doit réussir sans mot de passe.

## Étape 5 : PostgreSQL

Le second play installe PostgreSQL et crée l'utilisateur et la base de l'application. À compléter :

- `templates/tp3.conf.j2`, avec `listen_addresses` et `max_connections` lus dans les variables `pg_*` ;
- la tâche qui écrit ce fichier sur la machine avec le module `ansible.builtin.template`, vers `/etc/postgresql/{{ pg_version }}/main/conf.d/90-tp3.conf`, et qui notifie le handler ;
- le handler `Redémarrer PostgreSQL` ;
- la tâche qui garantit que le service est démarré et activé.

À retenir sur les tâches fournies :

- `python3-psycopg2` est requis par les modules `community.postgresql` ;
- `become_user: postgres` : les tâches SQL s'exécutent avec le compte système `postgres` ;
- `no_log: true` : le mot de passe n'apparaît pas dans la sortie.

Pour vérifier, sur la machine :

```bash
sudo -u postgres psql -c "SHOW max_connections;"
```

## Étape 6 : vérifier, prévisualiser, relancer

1. `ansible-playbook site.yml` : première exécution, lire le `PLAY RECAP`.
2. `ansible-playbook site.yml` : deuxième exécution, `changed=0` attendu.
3. Passer `pg_max_connections` à 80, puis `ansible-playbook site.yml --check --diff`. Lire la différence annoncée : rien n'est encore modifié.
4. `ansible-playbook site.yml` : le modèle change et le handler redémarre PostgreSQL. Vérifier avec `SHOW max_connections`.
5. Relancer : `changed=0`.

En fin de séance, sur la VM du TP2 : `terraform destroy` dans `envs/dev`, en gardant le stockage de l'état. Une VM locale se garde : elle resservira en séance 5.

Question : si le fichier de configuration était écrit par une commande shell (`echo … > fichier`), que montrerait la deuxième exécution ?

## Captures à garder

- `ansible-inventory --graph` et le ping.
- Le `PLAY RECAP` des deux premières exécutions.
- La différence affichée par `--check --diff`.
- `SHOW max_connections` après la modification.
