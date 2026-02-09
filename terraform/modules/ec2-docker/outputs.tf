# =============================================================================
# EC2 Docker Module - Outputs
# =============================================================================

output "instance_id" {
  description = "ID of the EC2 instance"
  value       = aws_instance.main.id
}

output "instance_arn" {
  description = "ARN of the EC2 instance"
  value       = aws_instance.main.arn
}

output "private_ip" {
  description = "Private IP address of the instance"
  value       = aws_instance.main.private_ip
}

output "public_ip" {
  description = "Public IP address of the instance"
  value       = var.allocate_elastic_ip ? aws_eip.main[0].public_ip : aws_instance.main.public_ip
}

output "elastic_ip" {
  description = "Elastic IP address (if allocated)"
  value       = var.allocate_elastic_ip ? aws_eip.main[0].public_ip : null
}

output "instance_profile_name" {
  description = "Name of the IAM instance profile"
  value       = aws_iam_instance_profile.ec2.name
}

output "instance_role_arn" {
  description = "ARN of the IAM role"
  value       = aws_iam_role.ec2.arn
}

output "key_pair_name" {
  description = "Name of the SSH key pair (if created)"
  value       = var.ssh_public_key != "" ? aws_key_pair.main[0].key_name : null
}

output "ebs_data_volume_id" {
  description = "ID of the EBS data volume (if created)"
  value       = var.enable_ebs_data_volume ? aws_ebs_volume.data[0].id : null
}

output "ebs_data_volume_arn" {
  description = "ARN of the EBS data volume (if created)"
  value       = var.enable_ebs_data_volume ? aws_ebs_volume.data[0].arn : null
}
