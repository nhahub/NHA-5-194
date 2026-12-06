output "instance_id" {
  value = aws_instance.adaptiveops.id
}

output "public_ip" {
  value = aws_instance.adaptiveops.public_ip
}

output "s3_bucket" {
  value = aws_s3_bucket.artifacts.bucket
}

output "ansible_inventory_line" {
  description = "Paste into ansible/inventory/aws.ini under [k8s_hosts]"
  value       = "aws1 ansible_host=${aws_instance.adaptiveops.public_ip} ansible_user=ubuntu ansible_ssh_private_key_file=~/.ssh/adaptiveops"
}
