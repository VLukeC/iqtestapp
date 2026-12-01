output "public_ip" {
  value = aws_instance.deployment.public_ip
}

output "private_ip" {
  value = aws_instance.deployment.private_ip
}

output "instance_id" {
  value = aws_instance.deployment.id
}
