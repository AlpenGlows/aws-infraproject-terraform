#!/bin/bash
# Jenkins bootstrap: Java, Jenkins, plugins, JCasC, secrets from SSM, Docker, Helm
# stop on the first error and log every command (output: /var/log/cloud-init-output.log)
set -euxo pipefail

dnf update -y

# Java runtime for Jenkins
dnf install -y java-21-amazon-corretto-headless fontconfig

# Jenkins package repository
curl -fsSL -o /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/redhat-stable/jenkins.repo
rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key

dnf install -y jenkins

# plugin list rendered by Terraform
cat > /tmp/plugins.txt <<'EOF'
${plugins}
EOF

# install plugins offline before the first start
curl -fsSL -o /tmp/jenkins-plugin-manager.jar https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/2.16.0/jenkins-plugin-manager-2.16.0.jar
java -jar /tmp/jenkins-plugin-manager.jar \
  --war /usr/share/java/jenkins.war \
  --plugin-download-directory /var/lib/jenkins/plugins \
  --plugin-file /tmp/plugins.txt
chown -R jenkins:jenkins /var/lib/jenkins/plugins

# JCasC configuration file
mkdir -p /var/lib/jenkins/casc_configs
cat > /var/lib/jenkins/casc_configs/jenkins.yaml <<'EOF'
${jenkins_yaml}
EOF
chown -R jenkins:jenkins /var/lib/jenkins/casc_configs

# disable command tracing so secrets never reach the log
set +x

ADMIN_PASSWORD=$(aws ssm get-parameter \
  --name "${admin_password_param}" \
  --with-decryption \
  --query Parameter.Value \
  --output text \
  --region ${aws_region})

# GitLab deploy token (created manually in SSM)
GITLAB_USER=$(aws ssm get-parameters \
  --names /alpenglow/jenkins/gitlab-user \
  --query "Parameters[0].Value" \
  --output text \
  --region ${aws_region})

GITLAB_TOKEN=$(aws ssm get-parameters \
  --names /alpenglow/jenkins/gitlab-token \
  --with-decryption \
  --query "Parameters[0].Value" \
  --output text \
  --region ${aws_region})

# pass secrets to Jenkins as environment variables (file readable by root only)
mkdir -p /etc/systemd/system/jenkins.service.d
cat > /etc/systemd/system/jenkins.service.d/override.conf <<EOF
[Service]
Environment="JAVA_OPTS=-Djava.awt.headless=true -Djenkins.install.runSetupWizard=false"
Environment="CASC_JENKINS_CONFIG=/var/lib/jenkins/casc_configs/jenkins.yaml"
Environment="ADMIN_PASSWORD=$ADMIN_PASSWORD"
Environment="GITLAB_USER=$GITLAB_USER"
Environment="GITLAB_TOKEN=$GITLAB_TOKEN"
EOF
chmod 600 /etc/systemd/system/jenkins.service.d/override.conf

set -x

# Docker (image builds) and git (checkout)
dnf install -y docker git
systemctl enable --now docker
# let the jenkins user run docker without sudo
usermod -aG docker jenkins

# Helm (pinned version) for packaging and pushing charts
curl -fsSL -o /tmp/helm.tar.gz https://get.helm.sh/helm-v4.3.2-linux-amd64.tar.gz
tar -xzf /tmp/helm.tar.gz -C /tmp
install -m 0755 /tmp/linux-amd64/helm /usr/local/bin/helm

systemctl daemon-reload
systemctl enable --now jenkins
