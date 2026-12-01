
pipeline {
    agent any

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
    }

    triggers {
        githubPush()
    }

    parameters {
        string(name: 'SUPABASE_URL', defaultValue: 'https://fzpzwdhgsbowqzbuyxpk.supabase.co')
        string(name: 'DOCKERHUB_NAMESPACE', defaultValue: '')
        choice(name: 'DEPLOY_CLOUD', choices: ['aws', 'azure'],
            description: 'Terraform target. Azure deploys to East US 2.')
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
                DEPLOY_KEY = credentials('deployment-ssh-key')
            }

            steps {
                script {
                    def provision = { root, stateFile ->
                        withEnv(['TF_ROOT=' + root, 'TF_STATE_FILE=' + stateFile]) {
                            sh '''
                                set -eu
                                set +x
                                export TF_VAR_ssh_public_key
                                TF_VAR_ssh_public_key=$(ssh-keygen -y -P "" -f "$DEPLOY_KEY")

                                mkdir -p "$HOME/iqtest-tfstate"

                                terraform -chdir="$TF_ROOT" init -reconfigure \\
                                    -backend-config="path=$HOME/iqtest-tfstate/$TF_STATE_FILE"

                                terraform -chdir="$TF_ROOT" apply -auto-approve -input=false
                            '''

                            env.DEPLOY_IP = sh(
                                script: 'terraform -chdir="$TF_ROOT" output -raw public_ip',
                                returnStdout: true
                            ).trim()
                        }
                    }

                    env.DEPLOY_CLOUD = params.DEPLOY_CLOUD ?: 'aws'
                    if (env.DEPLOY_CLOUD == 'azure') {
                        env.DEPLOY_USER = 'azureuser'
                        withEnv([
                            'TF_VAR_subscription_id=6b3aaf39-c6ab-4ffe-9ea8-095666f13815',
                            'ARM_USE_MSI=true',
                            'ARM_USE_CLI=false'
                        ]) {
                            provision('terraform/azure', 'azure-eastus2.tfstate')
                        }
                    } else {
                        env.DEPLOY_USER = 'ubuntu'
                        withCredentials([
                            string(credentialsId: 'aws-access-key-id', variable: 'AWS_ACCESS_KEY_ID'),
                            string(credentialsId: 'aws-secret-access-key', variable: 'AWS_SECRET_ACCESS_KEY')
                        ]) {
                            provision('terraform', 'aws.tfstate')
                        }
                    }

                    echo('Deployment VM: ' + env.DEPLOY_IP)
                }
            }
        }

        stage('Ansible Configuration') {
            environment {
                DEPLOY_KEY = credentials('deployment-ssh-key')
            }

            steps {
                sh '''
                    export ANSIBLE_CONFIG="$WORKSPACE/ansible/ansible.cfg"

                    ansible-playbook -i "$DEPLOY_IP," \\
                        -u "$DEPLOY_USER" \\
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
                sh '''
                    set -eu
                    set +x

                    ssh -i "$DEPLOY_KEY" -o StrictHostKeyChecking=accept-new $DEPLOY_USER@$DEPLOY_IP \\
                        "mkdir -p ~/iqtest-deploy/docker"

                    scp -i "$DEPLOY_KEY" compose.deploy.yaml \\
                        $DEPLOY_USER@$DEPLOY_IP:iqtest-deploy/

                    scp -i "$DEPLOY_KEY" docker/nginx.deploy.conf \\
                        $DEPLOY_USER@$DEPLOY_IP:iqtest-deploy/docker/

                    printf '%s\\n' "$WEB_IMAGE" "$API_IMAGE" "$GEMINI_API_KEY" |
                    ssh -i "$DEPLOY_KEY" $DEPLOY_USER@$DEPLOY_IP '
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
                sh '''
                    set -eu
                    git branch --show-current
                    set +x

                    mkdir -p .jenkins-deploy

                    envsubst '$WEB_IMAGE $API_IMAGE' \\
                        < kubernetes/deployment.yaml \\
                        > .jenkins-deploy/deployment.yaml

                    ssh -i "$DEPLOY_KEY" $DEPLOY_USER@$DEPLOY_IP \\
                        "mkdir -p ~/iqtest-deploy/kubernetes"

                    scp -i "$DEPLOY_KEY" \\
                        .jenkins-deploy/deployment.yaml \\
                        kubernetes/service.yaml \\
                        kubernetes/configmap.yaml \\
                        $DEPLOY_USER@$DEPLOY_IP:iqtest-deploy/kubernetes/

                    printf '%s\\n' "$WEB_IMAGE" "$API_IMAGE" "$GEMINI_API_KEY" |
                    ssh -i "$DEPLOY_KEY" $DEPLOY_USER@$DEPLOY_IP '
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

                    if [ "$DEPLOY_CLOUD" = azure ]; then
                        ssh -i "$DEPLOY_KEY" "$DEPLOY_USER@$DEPLOY_IP" \\
                            'curl -fsS --retry 10 --retry-connrefused http://127.0.0.1:30080/ > /dev/null'
                    else
                        curl -fsS --retry 10 --retry-connrefused "http://$DEPLOY_IP:30080/" > /dev/null
                    fi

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
