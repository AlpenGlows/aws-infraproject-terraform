resource "aws_iam_role" "jenkins" {
  name = "alpenglow-jenkins-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# SSM Session Manager access: no SSH keys, no inbound ports
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.jenkins.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "jenkins" {
  name = "alpenglow-jenkins-profile"
  role = aws_iam_role.jenkins.name
}

# read the generated admin password, nothing else
resource "aws_iam_role_policy" "jenkins_read_admin_password" {
  name = "read-jenkins-admin-password"
  role = aws_iam_role.jenkins.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ssm:GetParameter"
      Resource = aws_ssm_parameter.jenkins_admin_password.arn
    }]
  })
}

# read the GitLab deploy token (created manually in SSM, never stored in Terraform)
resource "aws_iam_role_policy" "jenkins_read_gitlab_token" {
  name = "read-gitlab-token"
  role = aws_iam_role.jenkins.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "ssm:GetParameters"
      Resource = [
        "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/alpenglow/jenkins/gitlab-user",
        "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/alpenglow/jenkins/gitlab-token"
      ]
    }]
  })
}

# push images and Helm charts to our ECR repositories only
resource "aws_iam_role_policy" "jenkins_ecr_push" {
  name = "jenkins-ecr-push"
  role = aws_iam_role.jenkins.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # needed by docker login / helm registry login; AWS only supports "*" here
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer"
        ]
        # 3 image repositories + 1 chart repository
        Resource = concat(
          data.terraform_remote_state.ecr.outputs.app_repository_arns,
          [data.terraform_remote_state.ecr.outputs.chart_repository_arn]
        )
      }
    ]
  })
}
