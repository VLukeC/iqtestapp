output "vm_name" {
  value = azurerm_linux_virtual_machine.deployment.name
}

output "private_ip" {
  value = azurerm_network_interface.deployment.private_ip_address
}

output "public_ip" {
  value = azurerm_public_ip.deployment.ip_address
}

output "admin_username" {
  value = var.admin_username
}
