pipeline {
    agent any

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 20, unit: 'MINUTES')
    }

    triggers {
        githubPush()
    }

    parameters {
        string(name: 'SUPABASE_URL', defaultValue: 'https://fzpzwdhgsbowqzbuyxpk.supabase.co', description: 'Hosted Supabase API URL for the published web image')
        string(name: 'DOCKERHUB_NAMESPACE', defaultValue: '', description: 'Docker Hub user or organization. Leave blank to use the login username.')
    }

    stages {
        stage('Checkout main') {
            steps {
                script {
                    def revision = checkout scm
                    if (!(revision.GIT_BRANCH in ['origin/main', 'main', 'refs/heads/main', 'refs/remotes/origin/main'])) {
                        error('Configure the Pipeline from SCM to check out */main.')
                    }
                    env.GIT_COMMIT = revision.GIT_COMMIT
                    echo "Building main commit ${env.GIT_COMMIT}"
                }
            }
        }

        stage('Build') {
            environment {
                VITE_SUPABASE_URL = 'http://127.0.0.1:15421'
                VITE_SUPABASE_ANON_KEY = 'local-selenium-test-key'
                VITE_SUPABASE_SAME_ORIGIN = 'false'
            }
            steps {
                sh 'npm ci'
                sh 'npm run typecheck'
                sh 'npm run build'
            }
        }

        stage('Selenium Tests') {
            steps {
                sh 'sh selenuim_test/run-ci.sh'
            }
            post {
                always {
                    archiveArtifacts artifacts: 'ci-artifacts/*.log', allowEmptyArchive: true
                }
            }
        }

        stage('Docker Build and Push') {
            steps {
                withCredentials([
                    usernamePassword(credentialsId: 'dockerhub', usernameVariable: 'DOCKERHUB_USER', passwordVariable: 'DOCKERHUB_TOKEN'),
                    string(credentialsId: 'supabase-publishable-key', variable: 'VITE_SUPABASE_ANON_KEY')
                ]) {
                    sh '''
                        set +x
                        export DOCKER_CONFIG
                        DOCKER_CONFIG=$(mktemp -d)
                        trap 'rm -rf "$DOCKER_CONFIG"' EXIT
                        printf '%s\n' "$DOCKERHUB_TOKEN" | docker login --username "$DOCKERHUB_USER" --password-stdin

                        namespace=${DOCKERHUB_NAMESPACE:-$DOCKERHUB_USER}
                        tag="build-$BUILD_NUMBER-$(git rev-parse --short=12 "$GIT_COMMIT")"
                        web="docker.io/$namespace/iqtestapp:$tag"
                        api="docker.io/$namespace/iqtestapp-api:$tag"

                        docker build --tag "$web" \
                            --build-arg "VITE_SUPABASE_URL=$SUPABASE_URL" \
                            --build-arg VITE_SUPABASE_ANON_KEY \
                            --build-arg VITE_SUPABASE_SAME_ORIGIN=false .
                        docker build --tag "$api" --file api/Dockerfile .
                        docker push "$web"
                        docker push "$api"
                    '''
                }
            }
        }
    }
}
