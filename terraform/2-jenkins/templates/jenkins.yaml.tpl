# Jenkins Configuration-as-Code (JCasC)
# $${VAR} is escaped for Terraform and resolved by Jenkins from environment variables at runtime
jenkins:
  systemMessage: "Jenkins - provisioned by Terraform"
  securityRealm:
    local:
      allowsSignup: false
      users:
        - id: "alpenglow"
          password: "$${ADMIN_PASSWORD}"
  authorizationStrategy:
    loggedInUsersCanDoAnything:
      allowAnonymousRead: false

credentials:
  system:
    domainCredentials:
      - credentials:
          - usernamePassword:
              scope: GLOBAL
              id: "gitlab-deploy-token"
              description: "GitLab deploy token (read_repository)"
              username: "$${GITLAB_USER}"
              password: "$${GITLAB_TOKEN}"

# seed job created with Job DSL: polls the app repo and runs its Jenkinsfile
jobs:
  - script: >
      pipelineJob('voting-app') {
        definition {
          cpsScm {
            scm {
              git {
                remote {
                  url('${app_repo_url}')
                  credentials('gitlab-deploy-token')
                }
                branch('*/main')
              }
            }
            scriptPath('Jenkinsfile')
            lightweight(true)
          }
        }
        properties {
          pipelineTriggers {
            triggers {
              pollSCM {
                scmpoll_spec('H/5 * * * *')
              }
            }
          }
        }
      }
