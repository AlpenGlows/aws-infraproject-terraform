# Jenkins controller in a private subnet, configured entirely at boot
# (plugins + Configuration-as-Code + seed job), no manual setup wizard
resource "aws_instance" "jenkins" {
  ami           = data.aws_ami.al2023.id
  instance_type = "t3.medium"

  subnet_id              = data.terraform_remote_state.network.outputs.private_subnet_ids[0]
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  iam_instance_profile   = aws_iam_instance_profile.jenkins.name

  user_data = templatefile("${path.module}/templates/user_data.sh.tpl", {
    aws_region = var.aws_region
    plugins    = file("${path.module}/templates/plugins.txt")
    jenkins_yaml = templatefile("${path.module}/templates/jenkins.yaml.tpl", {
      app_repo_url = var.app_repo_url
    })
    admin_password_param = aws_ssm_parameter.jenkins_admin_password.name
  })

  # any change to the bootstrap script rebuilds the instance
  user_data_replace_on_change = true

  # IAM permissions must exist before user_data tries to read SSM
  depends_on = [
    aws_iam_role_policy.jenkins_read_admin_password,
    aws_iam_role_policy.jenkins_read_gitlab_token
  ]

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags = {
    Name = "alpenglow-jenkins"
  }
}
