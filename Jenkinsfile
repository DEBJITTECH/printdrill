pipeline {
  agent { label 'printdrill' }
  options { timeout(time: 25, unit: 'MINUTES') }
  stages {
    stage('Test') {
      steps {
        sh 'python3 -m venv .venv && .venv/bin/pip install -r dev.txt && .venv/bin/python -m pytest --cov=app --cov-report=xml'
      }
    }
    stage('Quality') {
      steps {
        withSonarQubeEnv('sonar') { sh 'sonar-scanner' }
      }
    }
    stage('Quality gate') {
      steps { waitForQualityGate abortPipeline: true }
    }
    stage('Build and scan') {
      steps {
        sh '''
          set -eu
          docker build -t printdrill:$GIT_COMMIT .
          trivy image --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 printdrill:$GIT_COMMIT
        '''
      }
    }
  }
}
