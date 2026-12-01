variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "resource_group_name" {
  description = "Existing resource group managed by the Jenkins deployment identity"
  type        = string
  default     = "rg-iqtest-deploy"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus2"
}

variable "vm_name" {
  description = "Deployment virtual machine name"
  type        = string
  default     = "iqtest-deployment"
}

variable "vm_size" {
  description = "Azure virtual machine size"
  type        = string
  default     = "Standard_D2s_v6"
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

variable "jenkins_public_ip" {
  description = "Static outbound IPv4 address of the Jenkins agent allowed to SSH to the VM"
  type        = string
  default     = "40.86.209.167"

  validation {
    condition     = can(cidrnetmask("${var.jenkins_public_ip}/32"))
    error_message = "jenkins_public_ip must be a single IPv4 address."
  }
}
