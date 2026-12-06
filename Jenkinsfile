pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 40, unit: 'MINUTES')
    }

    parameters {
        booleanParam(
            name: 'SIMULATE_POST_DEPLOY_FAILURE',
            defaultValue: false,
            description: 'Demonstrate automatic rollback after deployment'
        )
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Validate Configuration') {
            steps {
                sh '''
                    set -eu

                    echo "===== VALIDATING PROJECT FILES ====="

                    test -f docker-compose.yml
                    test -f docker-compose.ci.yml
                    test -f ci/nginx.conf
                    test -f ci/smoke_test.py
                    test -f seed.sh
                    test -f smokeTest/smokeTest.py
                    test -f ci/deploy.sh
                    test -f k8s/mongodb.yml
                    test -f k8s/ci/jenkins-rbac.yml
                    test -f backend/user-service/Dockerfile
                    test -f backend/product-service/Dockerfile
                    test -f backend/cart-service/Dockerfile
                    test -f backend/order-service/Dockerfile
                    test -f frontend/Dockerfile

                    docker compose config --quiet
                    bash -n ci/deploy.sh
                    bash -n seed.sh
                    command -v curl
                    command -v jq
                    python3 -c "import requests; print('Requests version:', requests.__version__)"

                    python3 --version
                    kind version

                    kubectl --context kind-adaptiveops auth whoami

                    echo "Configuration validation passed"
                '''
            }
        }

        stage('Prepare Version') {
            steps {
                script {
                    def commit = sh(
                        script: 'git rev-parse --short=12 HEAD',
                        returnStdout: true
                    ).trim()

                    env.IMAGE_TAG = "build-${env.BUILD_NUMBER}-${commit}"
                    env.CI_PROJECT = "adaptiveops-ci-${env.BUILD_NUMBER}"

                    echo "Application image tag: ${env.IMAGE_TAG}"
                    echo "CI project name: ${env.CI_PROJECT}"
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                sh '''
                    set -eu

                    echo "===== BUILDING BACKEND IMAGES ====="

                    for service in user-service product-service cart-service order-service
                    do
                        docker build \
                            -t "adaptiveops/$service:$IMAGE_TAG" \
                            "backend/$service"
                    done

                    echo "===== BUILDING FRONTEND IMAGE ====="

                    docker build \
                        --build-arg REACT_APP_USER_SERVICE_URL=/ \
                        --build-arg REACT_APP_PRODUCT_SERVICE_URL=/ \
                        --build-arg REACT_APP_CART_SERVICE_URL=/ \
                        --build-arg REACT_APP_ORDER_SERVICE_URL=/ \
                        -t "adaptiveops/frontend:$IMAGE_TAG" \
                        frontend

                    echo "All application images built successfully"
                '''
            }
        }

        stage('Verify Docker Images') {
            steps {
                sh '''
                    set -eu

                    for service in user-service product-service cart-service order-service frontend
                    do
                        docker image inspect \
                            --format '{{.Id}}' \
                            "adaptiveops/$service:$IMAGE_TAG"
                    done

                    echo "All five application images verified"
                '''
            }
        }

        stage('Test Candidate Images') {
            steps {
                sh '''
                    set -eu

                    compose() {
                        docker compose \
                            -p "$CI_PROJECT" \
                            -f docker-compose.yml \
                            -f docker-compose.ci.yml \
                            "$@"
                    }

                    compose config --quiet
                    compose up -d --no-build

                    echo "===== RUNNING PYTHON SMOKE TESTS ====="

                    python3 -u ci/smoke_test.py \
                        http://127.0.0.1:18082 \
                        --ci-health

                    echo "Candidate images passed smoke testing"

                    echo "===== SEEDING ISOLATED TEST DATABASE ====="
                    ADAPTIVEOPS_SEED_URL=http://127.0.0.1:18082/api bash seed.sh

                    echo "===== RUNNING FUNCTIONAL E-COMMERCE TESTS ====="
                    ADAPTIVEOPS_TEST_URL=http://127.0.0.1:18082 python3 -u smokeTest/smokeTest.py

                    echo "Candidate images passed functional testing"
                '''
            }

            post {
                always {
                    sh '''
                        set -eu

                        compose() {
                            docker compose \
                                -p "$CI_PROJECT" \
                                -f docker-compose.yml \
                                -f docker-compose.ci.yml \
                                "$@"
                        }

                        compose ps -a || true
                        compose down --volumes

                        echo "CI environment removed successfully"
                    '''
                }
            }
        }

        stage('Load Images into Kubernetes') {
            steps {
                sh '''
                    set -eu

                    for service in user-service product-service cart-service order-service frontend
                    do
                        kind load docker-image \
                            "adaptiveops/$service:$IMAGE_TAG" \
                            --name adaptiveops
                    done

                    echo "All five images loaded into Kubernetes"
                '''
            }
        }

        stage('Verify Kubernetes Images') {
            steps {
                sh '''
                    set -eu
                    set +x

                    NODE_IMAGES=$(docker exec \
                        adaptiveops-control-plane crictl images)

                    for service in user-service product-service cart-service order-service frontend
                    do
                        echo "$NODE_IMAGES" | awk \
                            -v image="docker.io/adaptiveops/$service" \
                            -v tag="$IMAGE_TAG" \
                            '
                            $1 == image && $2 == tag {
                                found = 1
                            }

                            END {
                                if (!found) {
                                    exit 1
                                }
                            }
                            '

                        echo "[PASS] $service available inside kind"
                    done

                    echo "All five Kubernetes images verified"
                '''
            }
        }

        stage('Deploy and Verify') {
            steps {
                withEnv([
                    "SIMULATE_POST_DEPLOY_FAILURE=${params.SIMULATE_POST_DEPLOY_FAILURE == true}"
                ]) {
                    sh 'bash ci/deploy.sh'
                }
            }

            post {
                always {
                    archiveArtifacts(
                        artifacts: 'release-state/*',
                        allowEmptyArchive: true
                    )
                }
            }
        }
    }

    post {
        success {
            echo 'AdaptiveOps CI/CD completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Review testing, deployment and rollback logs.'
        }

        always {
            echo 'AdaptiveOps pipeline execution finished.'
        }
    }
}
