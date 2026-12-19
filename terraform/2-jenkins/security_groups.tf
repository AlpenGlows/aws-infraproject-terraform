# no ingress rules at all: Jenkins is reached through an SSM port-forward tunnel
resource "aws_security_group" "jenkins" {
  name        = "alpenglow-jenkins-sg"
  description = "Jenkins EC2"
  vpc_id      = data.terraform_remote_state.network.outputs.vpc_id

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "alpenglow-jenkins-sg"
  }
}
