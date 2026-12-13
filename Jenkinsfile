pipeline {
  agent any
  options {
    disableConcurrentBuilds()
  }
  parameters {
    choice(name: 'TARGET_ENV', choices: ['prod', 'dev'], description: '目标部署命名空间')
    booleanParam(name: 'FORCE_BUILD_APP', defaultValue: false, description: '手动构建时强制构建部署 app（不依赖变更检测）')
  }
  environment {
    REG_HOST   = 'crpi-<YOUR_ACR_ID>-vpc.cn-hangzhou.personal.cr.aliyuncs.com'
    REG        = "${REG_HOST}/<YOUR_NAMESPACE>"
    IMAGE_APP  = "${REG}/app"
    IMAGE_DASH = "${REG}/dashboard"
    DING_ROBOT = '<YOUR_DINGTALK_ROBOT_ID>'
  }
  stages {
    stage('变更检测') {
      steps {
        script {
          def diff = sh(script: 'git diff --name-only HEAD~1 HEAD || echo ALL',
                        returnStdout: true).trim()
          def forceApp = (params.FORCE_BUILD_APP == true)
          env.SHA        = env.GIT_COMMIT[0..7]
          env.DEPLOY_NS  = params.TARGET_ENV ?: 'prod'
          env.BUILD_APP  = (forceApp || diff == 'ALL' || diff =~ /app\//) ? 'true' : 'false'
          env.BUILD_DASH = (diff == 'ALL' || diff =~ /dashboard\//) ? 'true' : 'false'
        }
      }
    }
    stage('构建镜像') {
      when {
        anyOf {
          environment name: 'BUILD_APP', value: 'true'
          environment name: 'BUILD_DASH', value: 'true'
        }
      }
      steps {
        script {
          if (env.BUILD_APP == 'true') {
            sh 'DOCKER_BUILDKIT=1 docker build --provenance=false --sbom=false -t "$IMAGE_APP:$SHA" app/'
          }
          if (env.BUILD_DASH == 'true') {
            sh 'DOCKER_BUILDKIT=1 docker build --provenance=false --sbom=false -t "$IMAGE_DASH:$SHA" dashboard/'
          }
        }
      }
    }
    stage('安全扫描') {
      when {
        anyOf {
          environment name: 'BUILD_APP', value: 'true'
          environment name: 'BUILD_DASH', value: 'true'
        }
      }
      steps {
        script {
          def targets = []
          if (env.BUILD_APP == 'true')  { targets << "${env.IMAGE_APP}:${env.SHA}" }
          if (env.BUILD_DASH == 'true') { targets << "${env.IMAGE_DASH}:${env.SHA}" }
          for (img in targets) {
            def code = sh(
              script: "docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v /opt/trivy-cache:/root/.cache aquasec/trivy:latest image --db-repository ghcr.m.daocloud.io/aquasecurity/trivy-db:2 --severity HIGH,CRITICAL --exit-code 1 '${img}'",
              returnStatus: true
            )
            if (code != 0) {
              currentBuild.result = 'UNSTABLE'
              dingtalk(
                robot: env.DING_ROBOT,
                type: 'TEXT',
                text: [
                  "告警：${env.JOB_NAME} #${env.BUILD_NUMBER} 镜像检出 HIGH/CRITICAL 漏洞",
                  "镜像：${img}",
                  "详情：${env.BUILD_URL}"
                ]
              )
            }
          }
        }
      }
    }
    stage('推送镜像') {
      when {
        anyOf {
          environment name: 'BUILD_APP', value: 'true'
          environment name: 'BUILD_DASH', value: 'true'
        }
      }
      steps {
        script {
          withCredentials([usernamePassword(credentialsId: 'acr',
              usernameVariable: 'ACR_USER', passwordVariable: 'ACR_PWD')]) {
            sh 'echo "$ACR_PWD" | docker login "$REG_HOST" -u "$ACR_USER" --password-stdin'
          }
          if (env.BUILD_APP == 'true') {
            sh 'docker push "$IMAGE_APP:$SHA"'
          }
          if (env.BUILD_DASH == 'true') {
            sh 'docker push "$IMAGE_DASH:$SHA"'
          }
        }
      }
    }
    stage('部署') {
      when { environment name: 'BUILD_APP', value: 'true' }
      steps {
        script {
          if (env.DEPLOY_NS == 'dev') {
            sh 'kubectl -n dev set image deployment/app-stable app="$IMAGE_APP:$SHA"'
            sh 'kubectl -n dev rollout status deployment/app-stable --timeout=120s'
          } else {
            sh 'kubectl -n prod set image deployment/app-canary app="$IMAGE_APP:$SHA"'
            sh 'kubectl -n prod rollout status deployment/app-canary --timeout=120s'
            sh 'sh deploy/scripts/canary-switch.sh 90 10'
            dingtalk(
              robot: env.DING_ROBOT,
              type: 'TEXT',
              text: [
                "告警：${env.JOB_NAME} #${env.BUILD_NUMBER} 金丝雀已切 10% 流量（${env.SHA}），请在10分钟内确认全量或中止",
                "审批：${env.BUILD_URL}"
              ]
            )
            try {
              timeout(time: 10, unit: 'MINUTES') {
                input message: "金丝雀 10% 流量验证中（${env.SHA}）：确认全量上线至 app-stable？", ok: '确认全量'
              }
              withCredentials([usernamePassword(credentialsId: 'gitee',
                  usernameVariable: 'GIT_USER', passwordVariable: 'GIT_PWD')]) {
                sh 'sh deploy/scripts/gitops-update.sh "$IMAGE_APP" "$SHA"'
              }
              sh '''
                for i in $(seq 1 30); do
                  CUR=$(kubectl -n prod get deploy app-stable -o jsonpath='{.spec.template.spec.containers[0].image}')
                  if echo "$CUR" | grep -q ":$SHA"; then
                    echo "ArgoCD synced app-stable to $CUR"
                    break
                  fi
                  sleep 2
                done
                kubectl -n prod rollout status deployment/app-stable --timeout=120s
              '''
              sh 'sh deploy/scripts/canary-switch.sh 100 0'
            } catch (err) {
              sh 'sh deploy/scripts/canary-switch.sh 100 0'
              error "金丝雀发布已中止或超时，流量已秒级回切至 100% stable：${err.message}"
            }
          }
        }
      }
    }
    stage('部署看板') {
      when { environment name: 'BUILD_DASH', value: 'true' }
      steps {
        script {
          if (env.DEPLOY_NS == 'dev') {
            sh 'kubectl -n dev set image deployment/dashboard dashboard="$IMAGE_DASH:$SHA"'
            sh 'kubectl -n dev rollout status deployment/dashboard --timeout=120s'
          } else {
            withCredentials([usernamePassword(credentialsId: 'gitee',
                usernameVariable: 'GIT_USER', passwordVariable: 'GIT_PWD')]) {
              sh 'sh deploy/scripts/gitops-update.sh "$IMAGE_DASH" "$SHA"'
            }
            sh '''
              for i in $(seq 1 30); do
                CUR=$(kubectl -n prod get deploy dashboard -o jsonpath='{.spec.template.spec.containers[0].image}')
                if echo "$CUR" | grep -q ":$SHA"; then
                  echo "ArgoCD synced dashboard to $CUR"
                  break
                fi
                sleep 2
              done
              kubectl -n prod rollout status deployment/dashboard --timeout=120s
            '''
          }
        }
      }
    }
  }
  post {
    failure {
      script {
        dingtalk(
          robot: env.DING_ROBOT,
          type: 'TEXT',
          text: [
            "告警 Jenkins 构建失败：${env.JOB_NAME} #${env.BUILD_NUMBER}",
            "请检查：${env.BUILD_URL}"
          ]
        )
      }
    }
  }
}
