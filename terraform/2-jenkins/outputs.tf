output "network_vpc_id" {
  value = data.terraform_remote_state.network.outputs.vpc_id
}

output "ami_id" {
  value = data.aws_ami.al2023.id
}
