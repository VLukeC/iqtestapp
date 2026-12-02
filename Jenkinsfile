
pipeline {
    agent any

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
    }

    triggers {
        githubPush()
        pollSCM('* * * * *')
    }

    parameters {
        string(name: 'SUPABASE_URL', defaultValue: 'https://fzpzwdhgsbowqzbuyxpk.supabase.co')
        string(name: 'DOCKERHUB_NAMESPACE', defaultValue: '')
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
                sh label: 'Install npm dependencies', script: 'npm ci'
                sh label: 'Check TypeScript types', script: 'npm run typecheck'
                sh label: 'Build the web app', script: 'npm run build'
            }
        }

        stage('Selenium Tests') {
            steps {
                sh label: 'Run Selenium tests', script: 'sh selenuim_test/run-ci.sh'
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
                    sh label: 'Build and publish web and API images', script: '''
                        set -eu
                        set +x

                        export DOCKER_CONFIG
                        DOCKER_CONFIG=$(mktemp -d)
                        trap 'rm -rf "$DOCKER_CONFIG"' EXIT

                        printf '%s\\n' "$DOCKERHUB_TOKEN" | docker login --username "$DOCKERHUB_USER" --password-stdin

                        namespace=${DOCKERHUB_NAMESPACE:-$DOCKERHUB_USER}
                        tag="build-$BUILD_NUMBER-$(git rev-parse --short=12 "$GIT_COMMIT")"

                        web="docker.io/$namespace/iqtestapp:$tag"
                        api="docker.io/$namespace/iqtestapp-api:$tag"

                        docker build --tag "$web" \\
                            --build-arg "VITE_SUPABASE_URL=$SUPABASE_URL" \\
                            --build-arg VITE_SUPABASE_ANON_KEY \\
                            --build-arg VITE_SUPABASE_SAME_ORIGIN=false .

                        docker build --tag "$api" --file api/Dockerfile .

                        docker push "$web"
                        docker push "$api"

                        echo "$web" > .web-image
                        echo "$api" > .api-image
                    '''

                    script {
                        env.WEB_IMAGE = readFile('.web-image').trim()
                        env.API_IMAGE = readFile('.api-image').trim()
                    }
                }
            }
        }

        stage('Terraform Deployment') {
            environment {
                AWS_ACCESS_KEY_ID = credentials('aws-access-key-id')
                AWS_SECRET_ACCESS_KEY = credentials('aws-secret-access-key')
                DEPLOY_KEY = credentials('deployment-ssh-key')
            }

            steps {
                sh label: 'Initialize Terraform', script: '''
                    set -eu
                    mkdir -p "$HOME/iqtest-tfstate"

                    terraform -chdir=terraform init -reconfigure \\
                        -backend-config="path=$HOME/iqtest-tfstate/aws.tfstate"
                '''

                sh label: 'Apply Terraform configuration', script: '''
                    set -eu
                    set +x

                    export TF_VAR_ssh_public_key
                    TF_VAR_ssh_public_key=$(ssh-keygen -y -P "" -f "$DEPLOY_KEY")

                    terraform -chdir=terraform apply -auto-approve -input=false
                '''

                script {
                    env.DEPLOY_IP = sh(
                        label: 'Read the deployment VM public IP',
                        script: 'terraform -chdir=terraform output -raw public_ip',
                        returnStdout: true
                    ).trim()

                    echo "Deployment VM: ${env.DEPLOY_IP}"
                }
            }
        }

        stage('Ansible Configuration') {
            environment {
                DEPLOY_KEY = credentials('deployment-ssh-key')
            }

            steps {
                sh label: 'Configure the deployment VM with Ansible', script: '''
                    export ANSIBLE_CONFIG="$WORKSPACE/ansible/ansible.cfg"

                    ansible-playbook -i "$DEPLOY_IP," \\
                        -u ubuntu \\
                        --private-key "$DEPLOY_KEY" \\
                        --ssh-common-args="-o StrictHostKeyChecking=accept-new -o IdentitiesOnly=yes" \\
                        ansible/playbook.yml
                '''
            }
        }

        stage('Container Execution') {
            environment {
                DEPLOY_KEY = credentials('deployment-ssh-key')
                GEMINI_API_KEY = credentials('gemini-api-key')
            }

            steps {
                sh label: 'Deploy and verify Docker Compose services', script: '''
                    set -eu
                    set +x

                    ssh -i "$DEPLOY_KEY" -o StrictHostKeyChecking=accept-new ubuntu@$DEPLOY_IP \\
                        "mkdir -p ~/iqtest-deploy/docker"

                    scp -i "$DEPLOY_KEY" compose.deploy.yaml \\
                        ubuntu@$DEPLOY_IP:iqtest-deploy/

                    scp -i "$DEPLOY_KEY" docker/nginx.deploy.conf \\
                        ubuntu@$DEPLOY_IP:iqtest-deploy/docker/

                    printf '%s\\n' "$WEB_IMAGE" "$API_IMAGE" "$GEMINI_API_KEY" |
                    ssh -i "$DEPLOY_KEY" ubuntu@$DEPLOY_IP '
                        set -eu

                        IFS= read -r WEB_IMAGE
                        IFS= read -r API_IMAGE
                        IFS= read -r GEMINI_API_KEY

                        export WEB_IMAGE API_IMAGE GEMINI_API_KEY

                        cd ~/iqtest-deploy

                        sudo --preserve-env=WEB_IMAGE,API_IMAGE,GEMINI_API_KEY \\
                            docker compose -f compose.deploy.yaml pull

                        sudo --preserve-env=WEB_IMAGE,API_IMAGE,GEMINI_API_KEY \\
                            docker compose -f compose.deploy.yaml up -d --wait

                        sudo --preserve-env=WEB_IMAGE,API_IMAGE,GEMINI_API_KEY \\
                            docker compose -f compose.deploy.yaml ps

                        curl -fsS --retry 10 --retry-connrefused \\
                            http://127.0.0.1:3000/ > /dev/null

                        echo "Docker application running successfully"
                    '
                '''
            }
        }

        stage('Kubernetes Orchestration') {
            environment {
                DEPLOY_KEY = credentials('deployment-ssh-key')
                GEMINI_API_KEY = credentials('gemini-api-key')
            }

            steps {
                sh label: 'Deploy and verify Kubernetes workloads', script: '''
                    set -eu
                    set +x

                    mkdir -p .jenkins-deploy

                    envsubst '$WEB_IMAGE $API_IMAGE' \\
                        < kubernetes/deployment.yaml \\
                        > .jenkins-deploy/deployment.yaml

                    ssh -i "$DEPLOY_KEY" ubuntu@$DEPLOY_IP \\
                        "mkdir -p ~/iqtest-deploy/kubernetes"

                    scp -i "$DEPLOY_KEY" \\
                        .jenkins-deploy/deployment.yaml \\
                        kubernetes/service.yaml \\
                        kubernetes/configmap.yaml \\
                        ubuntu@$DEPLOY_IP:iqtest-deploy/kubernetes/

                    printf '%s\\n' "$WEB_IMAGE" "$API_IMAGE" "$GEMINI_API_KEY" |
                    ssh -i "$DEPLOY_KEY" ubuntu@$DEPLOY_IP '
                        set -eu

                        IFS= read -r WEB_IMAGE
                        IFS= read -r API_IMAGE
                        IFS= read -r GEMINI_API_KEY

                        export WEB_IMAGE API_IMAGE GEMINI_API_KEY

                        cd ~/iqtest-deploy

                        sudo --preserve-env=WEB_IMAGE,API_IMAGE,GEMINI_API_KEY \\
                            docker compose -f compose.deploy.yaml down

                        printf "%s" "$GEMINI_API_KEY" |
                            sudo k3s kubectl create secret generic iqtest-secrets \\
                            --from-file=GEMINI_API_KEY=/dev/stdin \\
                            --dry-run=client -o yaml |
                            sudo k3s kubectl apply --server-side -f -

                        sudo k3s kubectl apply -f kubernetes/configmap.yaml
                        sudo k3s kubectl apply -f kubernetes/service.yaml
                        sudo k3s kubectl apply -f kubernetes/deployment.yaml

                        sudo k3s kubectl rollout status deployment/iqtest-web --timeout=300s
                        sudo k3s kubectl rollout status deployment/iqtest-api --timeout=300s
                        sudo k3s kubectl rollout status deployment/iqtest-gateway --timeout=300s

                        sudo k3s kubectl get nodes
                        sudo k3s kubectl get pods
                        sudo k3s kubectl get services
                    '

                    curl -fsS --retry 10 --retry-connrefused \\
                        "http://$DEPLOY_IP:30080/" > /dev/null

                    echo "Kubernetes application running successfully"
                '''
            }
        }
    }

    post {
        success {
            echo 'Pipeline completed successfully!'
        }

        failure {
            echo 'Pipeline failed. Check console output.'
        }
    }
}
