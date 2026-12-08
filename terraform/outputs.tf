output "instance_ip" {
  description = "Set this value as the GitHub Actions secret EC2_HOST."
  value       = aws_instance.app.public_ip
}

output "instance_id" {
  value = aws_instance.app.id
}

output "app_url" {
  value = "http://${aws_instance.app.public_ip}:3000"
}

output "ssh_command" {
  value = "ssh -i \"${var.private_key_path}\" ec2-user@${aws_instance.app.public_ip}"
}

output "security_group_id" {
  value = aws_security_group.app.id
}
