output "instance_id" {
  value = aws_instance.wazuh.id
}

output "private_ip" {
  value = aws_instance.wazuh.private_ip
}

output "name" {
  value = aws_instance.wazuh.tags["Name"]
}

output "role_name" {
  value = aws_iam_role.wazuh.name
}

output "admin_password_parameter" {
  value = aws_ssm_parameter.admin_password.name
}
