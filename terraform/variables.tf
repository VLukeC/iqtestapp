
variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "resource_group_name" {
  description = "Existing Azure resource group"
  type        = string
  default     = "rg-iqtest-jenkins"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "canadaeast"
}

variable "vm_name" {
  description = "Deployment virtual machine name"
  type        = string
  default     = "iqtest-deployment"
}

variable "vm_size" {
  description = "Azure virtual machine size"
  type        = string
  default     = "Standard_B2s"
}

variable "admin_username" {
  description = "Deployment server username"
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "SSH public key for the deployment VM"
  type        = string
}

variable "subnet_name" {
  description = "Existing Azure subnet name"
  type        = string
  default     = "iqtest-jenkinsSubnet"
}
