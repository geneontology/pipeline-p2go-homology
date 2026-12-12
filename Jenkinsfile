pipeline {
    agent any
    triggers {
        // Thursdays at 08:00, machine local time (Pacific).
        cron('0 8 * * 4')
    }
    parameters {
        // Scheduled runs use the default value.
        booleanParam(name: 'PUBLISH', defaultValue: false, description: 'Upload the result to s3://go-mirror/, which EBI GOA reads.')
    }
    environment {
        // The branch of geneontology/gopreprocess to run.
        TARGET_GO_PREPROCESS_BRANCH = 'main'
        // Who hears about failures and status changes.
        TARGET_ADMIN_EMAILS = 'sjcarbon@lbl.gov'
        // The image gopreprocess runs in.
        GENERATOR_IMAGE = 'geneontology/dev-base:ea32b54c822f7a3d9bf20c78208aca452af7ee80_2023-08-28T125255'
        // The published product, which each new result is checked against.
        PUBLISHED_URL = 'https://mirror.geneontology.io/mgi-p2go-homology.gaf.gz'
        // The run fails when the new result has lost more than this
        // fraction of the published file's annotations.
        SANITY_MAX_DROP = '0.10'
    }
    options {
        timestamps()
        buildDiscarder(logRotator(numToKeepStr: '14'))
        disableConcurrentBuilds()
        skipDefaultCheckout()
        timeout(time: 6, unit: 'HOURS')
    }
    stages {
        stage('Ready and clean') {
            steps {
                cleanWs deleteDirs: true, disableDeferredWipeout: true
                checkout scm
            }
        }
        stage('Generate') {
            steps {
                script {
                    // The container writes only to its own filesystem; the
                    // results are copied out afterwards, as the jenkins user.
                    def container = "p2go-${env.BUILD_TAG}"
                    try {
                        sh """
                            docker run --init --name ${container} \\
                              -v "\$WORKSPACE/scripts":/scripts:ro \\
                              -e TARGET_GO_PREPROCESS_BRANCH \\
                              "\$GENERATOR_IMAGE" \\
                              bash /scripts/generate-p2go-homology.sh
                        """
                    } finally {
                        sh "docker cp ${container}:/out ./out || true"
                        sh "docker rm -f ${container} || true"
                    }
                }
            }
        }
        stage('Check') {
            steps {
                sh 'curl -fsSL --retry 3 -o published.gaf.gz "$PUBLISHED_URL"'
                sh 'python3 ./scripts/check-output.py --max-drop "$SANITY_MAX_DROP" --published published.gaf.gz --new out/mgi-p2go-homology.gaf.gz --report out/check.txt'
            }
        }
        stage('Publish') {
            when {
                allOf {
                    branch 'main'
                    expression { return params.PUBLISH == true }
                }
            }
            steps {
                withCredentials([file(credentialsId: 's3cmd_go_push_configuration', variable: 'S3CMD_JSON')]) {
                    // The dated copy goes first: the stable key is
                    // overwritten in place and the bucket is not versioned.
                    // Both use the same mime-type, so a restore is a
                    // metadata-preserving copy back over the stable key.
                    sh 's3cmd -c $S3CMD_JSON --mime-type=text/html put out/mgi-p2go-homology.gaf.gz s3://go-mirror/p2go-homology-archive/mgi-p2go-homology-$(date -u +%Y%m%d).gaf.gz'
                    sh 's3cmd -c $S3CMD_JSON --mime-type=text/html --cf-invalidate put out/mgi-p2go-homology.gaf.gz s3://go-mirror/mgi-p2go-homology.gaf.gz'
                }
            }
        }
    }
    post {
        // Keep what the run produced, pass or fail, where it can be read.
        always {
            script {
                if (fileExists('out')) {
                    catchError(buildResult: 'UNSTABLE', stageResult: 'FAILURE') {
                        withCredentials([file(credentialsId: 'skyhook-private-key', variable: 'SKYHOOK_IDENTITY'), string(credentialsId: 'skyhook-machine-private', variable: 'SKYHOOK_MACHINE')]) {
                            sh 'ssh -o StrictHostKeyChecking=no -o IdentitiesOnly=true -o IdentityFile=$SKYHOOK_IDENTITY skyhook@$SKYHOOK_MACHINE "mkdir -p /home/skyhook/pipeline-p2go-homology/$BRANCH_NAME"'
                            sh 'rsync -avz --delete -e "ssh -o StrictHostKeyChecking=no -o IdentitiesOnly=true -o IdentityFile=$SKYHOOK_IDENTITY" ./out/ skyhook@$SKYHOOK_MACHINE:/home/skyhook/pipeline-p2go-homology/$BRANCH_NAME/'
                        }
                    }
                }
            }
        }
        changed {
            emailext to: "${TARGET_ADMIN_EMAILS}",
                subject: "p2go-homology pipeline change for ${env.BRANCH_NAME}",
                body: "There has been a pipeline status change in ${env.BRANCH_NAME}. Please see: ${env.BUILD_URL}"
        }
        failure {
            emailext to: "${TARGET_ADMIN_EMAILS}",
                subject: "p2go-homology pipeline FAIL for ${env.BRANCH_NAME}",
                body: "There has been a pipeline failure in ${env.BRANCH_NAME}. Please see: ${env.BUILD_URL}"
        }
    }
}
