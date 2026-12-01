terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}

  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
}

data "azurerm_resource_group" "deployment" {
  name = var.resource_group_name
}

resource "azurerm_virtual_network" "deployment" {
  name                = "${var.vm_name}-vnet"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.deployment.name
  address_space       = ["10.42.0.0/16"]
}

resource "azurerm_subnet" "deployment" {
  name                 = "${var.vm_name}-subnet"
  resource_group_name  = data.azurerm_resource_group.deployment.name
  virtual_network_name = azurerm_virtual_network.deployment.name
  address_prefixes     = ["10.42.0.0/24"]
}

resource "azurerm_public_ip" "deployment" {
  name                = "${var.vm_name}-ip"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.deployment.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_network_security_group" "deployment" {
  name                = "${var.vm_name}-nsg"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.deployment.name

  security_rule {
    name                       = "Allow-Jenkins-SSH"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "${var.jenkins_public_ip}/32"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface" "deployment" {
  name                = "${var.vm_name}-nic"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.deployment.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.deployment.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.deployment.id
  }
}

resource "azurerm_network_interface_security_group_association" "deployment" {
  network_interface_id      = azurerm_network_interface.deployment.id
  network_security_group_id = azurerm_network_security_group.deployment.id
}

resource "azurerm_linux_virtual_machine" "deployment" {
  name                            = var.vm_name
  resource_group_name             = data.azurerm_resource_group.deployment.name
  location                        = var.location
  size                            = var.vm_size
  admin_username                  = var.admin_username
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.deployment.id
  ]

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  depends_on = [
    azurerm_network_interface_security_group_association.deployment
  ]
}
