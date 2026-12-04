# Les ressources créées en séance 2 changent d'adresse en entrant dans les modules.
# Ces blocs indiquent à Terraform qu'il s'agit des mêmes objets : rien n'est recréé.

moved {
  from = azurerm_resource_group.rg
  to   = module.network.azurerm_resource_group.rg
}

moved {
  from = azurerm_linux_virtual_machine.vm
  to   = module.vm.azurerm_linux_virtual_machine.vm
}

# À compléter : un bloc par ressource, huit au total.
# Les adresses de départ (from) sont celles de votre code de la séance 2 :
# terraform state list les affiche toutes.
