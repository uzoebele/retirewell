// CD for the dev environment. GitHub Actions does CI (test, scan, build, push
// images to ECR); Jenkins deploys them.
//
// Deploying = merging a PR that changes image_tag in infra/envs/dev/terraform.tfvars.
// Jenkins is private (no inbound), so GitHub can't call it: it checks GitHub
// every 5 minutes instead. Then: plan -> human OK -> apply -> watch ECS:
//   web      -> canary: 10% of users for 8 min, then 100%, old copy kept 8 min
//   backends -> rolling, auto-rollback if the new tasks never get healthy
pipeline {
  agent { label 'Agent-1' }

  triggers { pollSCM('H/5 * * * *') }

  options {
    disableConcurrentBuilds()                // never two applies at once
    timeout(time: 90, unit: 'MINUTES')       // approval + canary + bake, with room
    buildDiscarder(logRotator(numToKeepStr: '30'))
  }

  environment {
    AWS_DEFAULT_REGION = 'eu-west-2'
    TF_IN_AUTOMATION   = '1'
    // One shared copy of the ~700 MB AWS provider instead of a download per build.
    TF_PLUGIN_CACHE_DIR = '/home/jenkins/.terraform.d/plugin-cache'
    DEV_DIR            = 'infra/envs/dev'
    CLUSTER            = 'retirewell-dev'
    SERVICES           = 'web accounts contributions portfolio projections'
    SITE               = 'https://retirewell-dev.migrationent-lab.click'
  }

  stages {
    stage('Images exist in ECR') {
      steps {
        script {
          env.IMAGE_TAG = sh(returnStdout: true,
            script: '''awk -F'"' '/^image_tag/ {print $2}' "$DEV_DIR/terraform.tfvars"''').trim()
        }
        echo "Deploying image tag ${env.IMAGE_TAG}"
        sh '''
          for s in $SERVICES; do
            aws ecr describe-images --repository-name "retirewell/$s" --image-ids imageTag="$IMAGE_TAG" >/dev/null \
              || { echo "MISSING: retirewell/$s:$IMAGE_TAG is not in ECR. Did CI push it?"; exit 1; }
          done
        '''
      }
    }

    stage('Plan') {
      steps {
        dir(env.DEV_DIR) {
          sh 'mkdir -p "$TF_PLUGIN_CACHE_DIR" && terraform init -input=false'
          script {
            // 0 = nothing to change, 2 = changes, anything else = error
            def rc = sh(returnStatus: true, script: 'terraform plan -input=false -out=tfplan -detailed-exitcode')
            if (rc != 0 && rc != 2) { error('terraform plan failed') }
            env.HAS_CHANGES = (rc == 2) ? 'true' : 'false'
          }
        }
      }
    }

    stage('Approve') {
      when { environment name: 'HAS_CHANGES', value: 'true' }
      steps {
        timeout(time: 30, unit: 'MINUTES') {
          input message: "Apply this plan to dev (image ${env.IMAGE_TAG})?", ok: 'Deploy'
        }
      }
    }

    stage('Apply') {
      when { environment name: 'HAS_CHANGES', value: 'true' }
      steps {
        script { env.APPLY_START = sh(returnStdout: true, script: 'date -u +%Y-%m-%dT%H:%M:%SZ').trim() }
        dir(env.DEV_DIR) { sh 'terraform apply -input=false tfplan' }
      }
    }

    stage('Watch rollout') {
      when { environment name: 'HAS_CHANGES', value: 'true' }
      steps {
        // Only deployments started by this apply count. ECS rolls back by
        // itself on failure; we just report it and fail the build.
        sh '''
          sleep 30
          deadline=$(( $(date +%s) + 45*60 ))
          for s in $SERVICES; do
            while true; do
              st=$(aws ecs list-service-deployments --cluster "$CLUSTER" --service "$s" \
                     --created-at after="$APPLY_START" \
                     --query 'sort_by(serviceDeployments, &createdAt)[-1].status' --output text)
              case "$st" in
                None)       echo "$s: no new deployment"; break ;;
                SUCCESSFUL) echo "$s: SUCCESSFUL"; break ;;
                ROLLBACK_*|STOP*) echo "$s: $st - ECS rolled back"; exit 1 ;;
                *)          echo "$s: $st, waiting..."
                            [ "$(date +%s)" -lt "$deadline" ] || { echo "$s: timed out"; exit 1; }
                            sleep 30 ;;
              esac
            done
          done
        '''
      }
    }

    stage('Smoke test') {
      steps {
        sh 'curl -fsS --retry 5 --retry-delay 10 --retry-all-errors "$SITE/healthz"'
      }
    }
  }

  post {
    // The plan file holds secret values (e.g. the Redis password): never keep it.
    always { sh 'rm -f "$DEV_DIR/tfplan"' }
  }
}
