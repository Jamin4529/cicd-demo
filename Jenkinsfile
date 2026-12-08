pipeline {
  agent any
  environment {
    REG_HOST   = 'crpi-tjun99zn8ah3mbad-vpc.cn-hangzhou.personal.cr.aliyuncs.com'
    REG        = "${REG_HOST}/lijatu"
    IMAGE_APP  = "${REG}/app"
    IMAGE_DASH = "${REG}/dashboard"
  }
  stages {
    stage('变更检测') {
      steps {
        script {
          def diff = sh(script: 'git diff --name-only HEAD~1 HEAD || echo ALL',
                        returnStdout: true).trim()
          env.BUILD_APP  = (diff == 'ALL' || diff =~ /app\//) ? 'true' : 'false'
          env.BUILD_DASH = (diff == 'ALL' || diff =~ /dashboard\//) ? 'true' : 'false'
        }
      }
    }
    stage('构建镜像') {
      when { environment name: 'BUILD_APP', value: 'true' }
      steps {
        script {
          env.SHA = env.GIT_COMMIT[0..7]
          withCredentials([usernamePassword(credentialsId: 'acr',
              usernameVariable: 'ACR_USER', passwordVariable: 'ACR_PWD')]) {
            sh 'echo "$ACR_PWD" | docker login "$REG_HOST" -u "$ACR_USER" --password-stdin'
          }
          sh 'DOCKER_BUILDKIT=1 docker build --provenance=false --sbom=false -t "$IMAGE_APP:$SHA" app/'
          sh 'docker push "$IMAGE_APP:$SHA"'
        }
      }
    }
    stage('构建看板') {
      when { environment name: 'BUILD_DASH', value: 'true' }
      steps {
        script {
          env.SHA = env.GIT_COMMIT[0..7]
          withCredentials([usernamePassword(credentialsId: 'acr',
              usernameVariable: 'ACR_USER', passwordVariable: 'ACR_PWD')]) {
            sh 'echo "$ACR_PWD" | docker login "$REG_HOST" -u "$ACR_USER" --password-stdin'
          }
          sh 'DOCKER_BUILDKIT=1 docker build --provenance=false --sbom=false -t "$IMAGE_DASH:$SHA" dashboard/'
          sh 'docker push "$IMAGE_DASH:$SHA"'
        }
      }
    }
    stage('部署') {
      when { environment name: 'BUILD_APP', value: 'true' }
      steps {
        sh 'kubectl -n prod set image deployment/app app="$IMAGE_APP:$SHA"'
        sh 'kubectl -n prod rollout status deployment/app --timeout=120s'
      }
    }
    stage('部署看板') {
      when { environment name: 'BUILD_DASH', value: 'true' }
      steps {
        sh 'kubectl -n prod set image deployment/dashboard dashboard="$IMAGE_DASH:$SHA"'
        sh 'kubectl -n prod rollout status deployment/dashboard --timeout=120s'
      }
    }
  }
  post {
    failure {
      script {
        // 构建失败 → 钉钉机器人（消息含关键词"告警"过安全过滤）
        dingtalkSend text: "告警 Jenkins 构建失败：${env.JOB_NAME} #${env.BUILD_NUMBER}，请检查 ${env.BUILD_URL}"
      }
    }
  }
}
