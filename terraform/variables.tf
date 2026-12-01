
variable "aws_region" {
  type    = string
  default = "ca-central-1"
}

variable "instance_type" {
  type    = string
  default = "c7i-flex.large"
}

variable "ssh_public_key" {
  type = string
}

variable "jenkins_ip" {
  type    = string
  default = "40.86.209.167/32"
}
