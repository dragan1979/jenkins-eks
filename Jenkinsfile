import groovy.json.JsonOutput
@Library('my-shared-lib') _

pipeline{
    agent any
    environment {
        APP_NAME = "node-express-app"
        IMAGE_TAG = "${env.BUILD_NUMBER}"
        AWS_PROFILE = 'roles-anywhere'
        AWS_REGION  = 'eu-central-1'
        EKS_CLUSTER_NAME = 'my-aks-cluster'
    }

    // Run Tests: Generate the lcov.info file (we did this in the previous stage).
    // Upload to Sonar: Tell the Sonar Scanner where to find that file.
    // Check the Gate: Tell Jenkins to pause and wait for SonarQube to say "Pass" or "Fail."

    stages{
     
        // ========================================
        // ALWAYS RUN (All branches, all commits)
        // ========================================
     
        //--runInBand: Crucial for Jenkins. It runs tests one-by-one so you don't overwhelm the Jenkins agent's CPU/RAM.
        // --forceExit: Guarantees Jenkins won't hang if a database connection stays "half-open" after a test.
        // For the publishHTML step to work, we need the HTML Publisher Plugin installed in Jenkins.
        // publishHTML: Instead of just "archiving" files, this gives you a button in the Jenkins sidebar that opens your code coverage report directly in the browser.
     
        stage('Tests & Coverage') {
            steps {
                script {
                    // CRITICAL: Install dependencies FIRST
                    echo "Installing dependencies..."
                    installDeps(
                        credentialsId: 'nexus-server',
                        urlCredsId: 'NEXUS_NPM_URL'
                    )
                    
                    echo "Starting temporary MongoDB..."
                    sh """
                        if [ ! \$(docker ps -a -q -f name=test-db) ]; then
                            echo "Creating new MongoDB container..."
                            docker run -d --name test-db -p 27017:27017 mongo:latest
                        elif [ ! \$(docker ps -q -f name=test-db) ]; then
                            echo "Starting existing MongoDB container..."
                            docker start test-db
                        else
                            echo "MongoDB container is already running."
                        fi
                    """

                    try {
                        // Wait for DB to be ready
                        sh "timeout 30s bash -c 'until printf \"\" 2>>/dev/null >/dev/tcp/localhost/27017; do echo \"Waiting for DB...\"; sleep 1; done'"

                        echo "Running All Tests with Coverage..."
                        // Provide ALL required variables from your Joi schema
                        withEnv([
                            "NODE_ENV=test",
                            "MONGODB_URL=mongodb://localhost:27017/testdb", 
                            "JWT_SECRET=dummy-secret-for-tests"
                        ]) {
                            // yarn coverage --reporters=default --reporters=jest-junit does three things simultaneously:
                            // Runs every test (Unit and Integration).
                            // Calculates coverage (which lines of code were hit).
                            // Writes the result to two places: the Console (default) and a file (jest-junit).
                            // While archiveArtifacts is a built-in Jenkins feature, publishHTML is a specialized DevOps tool.
                            // archiveArtifacts: Simply saves the files. To see the report, we have to download
                            // a .zip, extract it, and find index.html. It's tedious.
                            //publishHTML: Creates a live link in the Jenkins sidebar. 
                            // We click "Code Coverage Report," and the HTML page opens directly in the browser.
                        
                            sh "yarn coverage --ci --runInBand --forceExit --reporters=default --reporters=jest-junit"
                        }
                    } 
                    finally {
                        // Publish Test Results (The Green/Red bars in Jenkins)
                        junit testResults: '**/junit.xml', allowEmptyResults: true
                        // Archive HTML Coverage Report (The detailed "which lines" report)
                        publishHTML([
                            allowMissing: true,
                            alwaysLinkToLastBuild: true,
                            keepAll: true,
                            reportDir: 'coverage/lcov-report',
                            reportFiles: 'index.html',
                            reportName: 'Code Coverage Report'
                        ])

                        // This makes the report "Downloadable" as a zip
                        archiveArtifacts artifacts: 'coverage/**/*.html', allowEmptyArchive: true
                        echo "Cleaning up..."
                        sh "docker rm -f test-db || true"
                    }
                }
            }
        }

        stage('Analysis & Lint') {
            steps {
                script {
                    echo "Running lint..."
                    // Dependencies already installed in Tests stage
                    sh "yarn run lint"

                    // SonarQube Quality Gate
                    // When we run yarn coverage, it creates a folder called coverage/. 
                    // Inside that folder is a file named lcov.info. SonarQube can read this file to see exactly which lines tests covered.
                 
                    // def scannerHome = tool 'SonarScanner'
                    // withCredentials([string(credentialsId: 'sonarcloud-token', variable: 'SONAR_TOKEN')]) {
                    //      sh """
                    //          ${scannerHome}/bin/sonar-scanner \
                    //          -Dsonar.projectKey=dragan-actions-course_jenkins \
                    //          -Dsonar.organization=dragan-actions-course \
                    //          -Dsonar.sources=. \
                    //          -Dsonar.host.url=https://sonarcloud.io \
                    //          -Dsonar.token=\$SONAR_TOKEN \
                    //          -Dsonar.javascript.lcov.reportPaths=coverage/lcov.info \
                    //          -Dsonar.qualitygate.wait=true
                    //      """
                    //  }
                }
            }
        }

        // ========================================
        // RUN ON PULL REQUESTS + MASTER
        // (Skip on regular feature branch commits)
        // ========================================

        //We can think of a Shared Library as a Global Function Library.
        // In standard programming terms, Jenkinsfile is the "Main" script, and the Shared Library is an "External Module" or "Library" that we import.
        stage('Publish to Nexus') {
            when {
                anyOf {
                    branch 'master'
                    changeRequest() // This is a Pull Request
                }
            }
            steps {
                echo "Publishing to Nexus..."
                publishNpm(
                    group: 'my-group',
                    credentialsId: 'nexus-server',
                    urlCredsId: 'NEXUS_NPM_URL'
                )
            }
        }

        stage('Build Docker Image') {
            when {
                anyOf {
                    branch 'master'
                    changeRequest()
                }
            }
            steps {
                script {
                    echo "Building Docker image..."
                    // Call the new library function
                    buildImage(
                        imageName: "${APP_NAME}", 
                        imageTag: "${IMAGE_TAG}"
                    )
                }
            }
        }

        stage('Image Analysis') {
            when {
                anyOf {
                    branch 'master'
                    changeRequest()
                }
            }
            steps {
                echo "Scanning image for vulnerabilities..."
                scanImage(
                    severity: 'CRITICAL',
                    imageName: "${APP_NAME}",
                    imageTag: "${IMAGE_TAG}"
                )
            }
        }

        // ========================================
        // MASTER ONLY (Production Deployment)
        // ========================================

        stage('Approval Gate') {
            when { 
                branch 'master' 
            }
            steps {
                script {
                    timeout(time: 1, unit: 'HOURS') {
                        input message: 'Deploy to production EKS cluster?', 
                              ok: 'Deploy'
                    }
                }
            }
        }

        stage('Push to ECR') {
            when { 
                branch 'master' 
            }
            steps {
                script {
                    withCredentials([string(credentialsId: 'ECR_REGISTRY', variable: 'ECR')]) {
                        sh '''
                            # Create temporary docker config directory
                            export DOCKER_CONFIG=$(mktemp -d)
                            trap "rm -rf ${DOCKER_CONFIG}" EXIT
                            
                            echo "Authenticating with ECR..."
                            # Login (credentials stored in temp dir)
                            aws ecr get-login-password --region ${AWS_REGION} | \
                            docker login --username AWS --password-stdin ${ECR}

                            echo "Tagging images..."
                            # Tag
                            docker tag ${APP_NAME}:latest ${ECR}:${IMAGE_TAG}
                            docker tag ${APP_NAME}:latest ${ECR}:latest

                            echo "Pushing to ECR..."
                            # Push
                            docker push ${ECR}:${IMAGE_TAG}
                            docker push ${ECR}:latest
                            
                            echo "Images pushed!"
                            # trap will auto-cleanup on exit
                        '''
                    }
                }
            }
        }

        stage('Deploy to EKS') {
            when { 
                branch 'master' 
            }
            steps {
                script {
                    withCredentials([string(credentialsId: 'ECR_REGISTRY', variable: 'ECR')]) {
                        echo "Deploying to EKS..."
                        
                        // 1. Get EKS credentials (updates ~/.kube/config)
                        sh "aws eks update-kubeconfig --region ${AWS_REGION} --name ${EKS_CLUSTER_NAME}"

                        // 2. Run Helm Upgrade
                        // --set allows us to pass the dynamic IMAGE_TAG we just built
                        sh '''
                            helm upgrade --install my-release kubernetes/node-app \
                            --namespace default \
                            --set image.tag=${IMAGE_TAG} \
                            --set image.repository=${ECR}
                        '''
                        
                        echo "Deployment complete!"
                    }
                }
            }
        }

        
    }

    post {
        always {
             
             script {
    // FIX 1: Only run if this is actually a Pull Request
    if (env.CHANGE_ID == null) {
        echo "Skipping PR comment: This build is not part of a Pull Request (CHANGE_ID is null)."
    } else {
        echo "Posting to PR #${env.CHANGE_ID}..."
        
        // 1. Parse test results
        def testSummary = "No test results"
        if (fileExists('junit.xml')) {
            testSummary = "Tests completed (see report for details)"
        }

        // 2. Check coverage
        def coveragePercent = "N/A"
        if (fileExists('coverage/coverage-summary.json')) {
            try {
                def coverageJson = readJSON file: 'coverage/coverage-summary.json'
                coveragePercent = "${coverageJson.total.lines.pct}%"
            } catch (Exception e) {
                coveragePercent = "See report"
            }
        }

        // 3. Build the comment body
        def commentBody = """### Build #${env.BUILD_NUMBER} - ${currentBuild.currentResult}
        **Branch:** `${env.CHANGE_BRANCH}` → `${env.CHANGE_TARGET}`
        **Commit:** ${env.GIT_COMMIT?.take(7)}

        ---
        #### Quality Gate
        - **Tests:** ${testSummary}
        - **Coverage:** ${coveragePercent}

        #### Docker Image
        - **Image:** `${env.APP_NAME}:${env.IMAGE_TAG}`
        - [View Full Report](${env.BUILD_URL}Code_Coverage_Report/)
        ---
        _Posted by Jenkins CI_"""

                // FUse a file for the payload to avoid shell 'quote' errors
                def jsonPayload = groovy.json.JsonOutput.toJson([body: commentBody])
                writeFile file: 'github_comment.json', text: jsonPayload

                def repoPath = env.GIT_URL
                    .replaceAll(/^https?:\/\/github\.com\//, "")
                    .replaceAll(/\.git$/, "")
                
                // Note: '/issues/' is the correct GitHub API endpoint for PR comments
                def apiUrl = "https://api.github.com/repos/${repoPath}/issues/${env.CHANGE_ID}/comments"

                withCredentials([string(credentialsId: 'github-token', variable: 'TOKEN')]) {
                    def response = sh(
                        script: """
                            curl -s -w '\\n%{http_code}' -X POST \
                            -H 'Authorization: token ${TOKEN}' \
                            -H 'Accept: application/vnd.github.v3+json' \
                            '${apiUrl}' \
                            -d @github_comment.json
                        """,
                        returnStdout: true
                    ).trim()

                    def lines = response.split('\n')
                    def httpCode = lines[-1]
                    if (httpCode == '201') {
                        echo "Comment posted successfully!"
                    } else {
                        echo "Failed to post comment (HTTP ${httpCode}). Response: ${response}"
                    }
                }
            }
        }

        }
        success {
            echo "Pipeline completed successfully!"
        }
        failure {
            echo "Pipeline failed - check logs above"
        }
    }
}