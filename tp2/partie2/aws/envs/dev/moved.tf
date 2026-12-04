# Les ressources créées en séance 2 changent d'adresse en entrant dans les modules.
# Ces blocs indiquent à Terraform qu'il s'agit des mêmes objets : rien n'est recréé.

moved {
  from = aws_vpc.vpc
  to   = module.network.aws_vpc.vpc
}

moved {
  from = aws_instance.vm
  to   = module.vm.aws_instance.vm
}

# À compléter : un bloc par ressource, neuf au total.
# Les adresses de départ (from) sont celles de votre code de la séance 2 :
# terraform state list les affiche toutes.
# Les sources de données (data) n'ont pas besoin de bloc moved :
# Terraform les relit à chaque plan.
