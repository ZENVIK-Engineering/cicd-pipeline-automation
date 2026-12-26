// The steps are in pipeline.sh; this file only decides their order.
pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
    timeout(time: 20, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '10'))
  }

  parameters {
    choice(name: 'ACTION', choices: ['release', 'rollback'], description: 'Release this commit, or go back to the version before it')
  }

  stages {
    stage('Test') {
      when { expression { params.ACTION != 'rollback' } }
      steps { sh './pipeline.sh test' }
    }
    stage('Build') {
      when { expression { params.ACTION != 'rollback' } }
      steps { sh './pipeline.sh build' }
    }
    stage('Security scan') {
      when { expression { params.ACTION != 'rollback' } }
      steps { sh './pipeline.sh scan' }
    }
    stage('Deploy') {
      when { expression { params.ACTION != 'rollback' } }
      steps { sh './pipeline.sh deploy' }
    }
    stage('Rollback') {
      when { expression { params.ACTION == 'rollback' } }
      steps { sh './pipeline.sh rollback' }
    }
  }

  post {
    always { sh './pipeline.sh status' }
  }
}
