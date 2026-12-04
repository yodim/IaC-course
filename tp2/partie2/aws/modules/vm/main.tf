# Module vm : image Ubuntu (source de données) et instance EC2.
#
# À compléter : déplacer ici la source de données aws_ami et l'instance
# de la séance 2, en gardant le même nom de ressource (vm).
# Le module reçoit le contenu de la clé publique (ssh_public_key), pas son chemin :
# il ne lit aucun fichier du poste qui l'appelle.
#
# Attention au bloc user_data : avec user_data_replace_on_change = true,
# le moindre caractère différent recrée la VM. Le texte produit doit rester
# exactement celui de la séance 2.
