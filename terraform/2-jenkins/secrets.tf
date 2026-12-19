# Jenkins admin password: generated once, stored as an SSM SecureString,
# read by the instance at boot
resource "random_password" "jenkins_admin" {
  length  = 24
  special = false
}

resource "aws_ssm_parameter" "jenkins_admin_password" {
  name  = "/alpenglow/jenkins/admin-password"
  type  = "SecureString"
  value = random_password.jenkins_admin.result
}
