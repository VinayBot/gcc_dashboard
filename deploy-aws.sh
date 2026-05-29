#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  GCC Dashboard — AWS deployment script
#  Deploys to AWS App Runner via Amazon ECR (Elastic Container Registry)
#
#  Prerequisites:
#    1. AWS CLI installed and configured  →  aws configure
#    2. Docker Desktop running
#    3. backend/.env file filled in with Snowflake credentials
#
#  Usage:
#    chmod +x deploy-aws.sh
#    ./deploy-aws.sh
#
#  What this script does:
#    1. Creates an ECR private registry (if not exists)
#    2. Builds the Docker image for Linux x86-64
#    3. Pushes the image to ECR
#    4. Creates an IAM role so App Runner can pull from ECR
#    5. Creates / updates an App Runner service
#    6. Prints your public HTTPS URL
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# ── Config ────────────────────────────────────────────────────────────────────
APP_NAME="gcc-dashboard"
PORT="4000"
REGION="${AWS_REGION:-us-east-1}"
ENV_FILE="backend/.env"

# ── Colour helpers ────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info()    { echo -e "${CYAN}==> $*${NC}"; }
success() { echo -e "${GREEN}✓  $*${NC}"; }
warn()    { echo -e "${YELLOW}⚠  $*${NC}"; }
die()     { echo -e "${RED}✗  ERROR: $*${NC}"; exit 1; }

# ── 1. Check prerequisites ────────────────────────────────────────────────────
info "Checking prerequisites..."
command -v aws    >/dev/null 2>&1 || die "AWS CLI not found. Install: https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
command -v docker >/dev/null 2>&1 || die "Docker not found. Install: https://docs.docker.com/get-docker/"
command -v python3 >/dev/null 2>&1 || die "python3 not found (needed for JSON building)."
[ -f "$ENV_FILE" ] || die "$ENV_FILE not found. Copy backend/.env.example and fill in your Snowflake credentials."
docker info >/dev/null 2>&1 || die "Docker daemon is not running. Start Docker Desktop first."
success "All prerequisites met."

# ── 2. Get AWS identity ───────────────────────────────────────────────────────
info "Verifying AWS credentials..."
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text 2>/dev/null) \
  || die "AWS credentials not configured. Run: aws configure"
success "AWS Account: $ACCOUNT_ID | Region: $REGION"

ECR_URI="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$APP_NAME"

# ── 3. Create ECR repository ──────────────────────────────────────────────────
info "Setting up ECR repository..."
if ! aws ecr describe-repositories --repository-names "$APP_NAME" --region "$REGION" >/dev/null 2>&1; then
  aws ecr create-repository \
    --repository-name "$APP_NAME" \
    --region "$REGION" \
    --image-scanning-configuration scanOnPush=true >/dev/null
  success "ECR repository created: $APP_NAME"
else
  success "ECR repository already exists: $APP_NAME"
fi

# ── 4. Build Docker image ─────────────────────────────────────────────────────
IMAGE_TAG=$(date +%Y%m%d%H%M%S)
info "Building Docker image (tag: $IMAGE_TAG) for linux/amd64..."
docker build --platform linux/amd64 -t "$APP_NAME:$IMAGE_TAG" . \
  || die "Docker build failed."
docker tag "$APP_NAME:$IMAGE_TAG" "$ECR_URI:$IMAGE_TAG"
docker tag "$APP_NAME:$IMAGE_TAG" "$ECR_URI:latest"
success "Image built successfully."

# ── 5. Push to ECR ────────────────────────────────────────────────────────────
info "Logging in to ECR and pushing image..."
aws ecr get-login-password --region "$REGION" | \
  docker login --username AWS --password-stdin "$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
docker push "$ECR_URI:$IMAGE_TAG"
docker push "$ECR_URI:latest"
success "Image pushed to ECR."

# ── 6. Build App Runner environment variables from backend/.env ───────────────
info "Reading environment variables from $ENV_FILE..."
ENV_JSON=$(python3 - "$ENV_FILE" "$PORT" <<'PYEOF'
import sys, json, re

env_file = sys.argv[1]
port     = sys.argv[2]
result   = []
skip     = {'NODE_ENV', 'PORT'}

with open(env_file) as f:
    for line in f:
        line = line.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        key, _, value = line.partition('=')
        key   = key.strip()
        value = re.sub(r'\s+#.*$', '', value).strip()
        if (value.startswith('"') and value.endswith('"')) or \
           (value.startswith("'") and value.endswith("'")):
            value = value[1:-1]
        if key and key not in skip:
            result.append({'Name': key, 'Value': value})

result.append({'Name': 'NODE_ENV', 'Value': 'production'})
result.append({'Name': 'PORT',     'Value': port})
print(json.dumps(result))
PYEOF
)
success "Environment variables loaded ($(echo "$ENV_JSON" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))') vars)."

# ── 7. Create IAM role for App Runner to pull from ECR ────────────────────────
ROLE_NAME="AppRunnerECRAccessRole-$APP_NAME"
info "Setting up IAM role for App Runner..."

ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" \
  --query 'Role.Arn' --output text 2>/dev/null || true)

if [ -z "$ROLE_ARN" ] || [ "$ROLE_ARN" = "None" ]; then
  aws iam create-role \
    --role-name "$ROLE_NAME" \
    --assume-role-policy-document '{
      "Version": "2012-10-17",
      "Statement": [{
        "Effect": "Allow",
        "Principal": { "Service": "build.apprunner.amazonaws.com" },
        "Action": "sts:AssumeRole"
      }]
    }' >/dev/null
  aws iam attach-role-policy \
    --role-name "$ROLE_NAME" \
    --policy-arn "arn:aws:iam::aws:policy/service-role/AWSAppRunnerServicePolicyForECRAccess"
  ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query 'Role.Arn' --output text)
  info "Waiting 15s for IAM role to propagate..."
  sleep 15
  success "IAM role created: $ROLE_NAME"
else
  success "IAM role already exists: $ROLE_NAME"
fi

# ── 8. Build source configuration JSON ────────────────────────────────────────
SOURCE_CONFIG=$(python3 - "$ECR_URI" "$PORT" "$ROLE_ARN" "$ENV_JSON" <<'PYEOF'
import sys, json

ecr_uri    = sys.argv[1]
port       = sys.argv[2]
role_arn   = sys.argv[3]
env_list   = json.loads(sys.argv[4])

config = {
    "ImageRepository": {
        "ImageIdentifier": f"{ecr_uri}:latest",
        "ImageConfiguration": {
            "Port": port,
            "RuntimeEnvironmentVariables": {e['Name']: e['Value'] for e in env_list}
        },
        "ImageRepositoryType": "ECR"
    },
    "AuthenticationConfiguration": {
        "AccessRoleArn": role_arn
    },
    "AutoDeploymentsEnabled": False
}
print(json.dumps(config))
PYEOF
)

# ── 9. Create or update App Runner service ────────────────────────────────────
info "Deploying to App Runner (region: $REGION)..."

EXISTING_ARN=$(aws apprunner list-services \
  --region "$REGION" \
  --query "ServiceSummaryList[?ServiceName=='$APP_NAME'].ServiceArn | [0]" \
  --output text 2>/dev/null || true)

if [ -z "$EXISTING_ARN" ] || [ "$EXISTING_ARN" = "None" ]; then
  info "Creating new App Runner service '$APP_NAME'..."
  SERVICE_URL=$(aws apprunner create-service \
    --region "$REGION" \
    --service-name "$APP_NAME" \
    --source-configuration "$SOURCE_CONFIG" \
    --instance-configuration '{"Cpu":"0.25 vCPU","Memory":"0.5 GB"}' \
    --health-check-configuration '{
      "Protocol":"HTTP","Path":"/api/health",
      "Interval":20,"Timeout":5,
      "HealthyThreshold":1,"UnhealthyThreshold":5
    }' \
    --query 'Service.ServiceUrl' \
    --output text)
else
  info "Updating existing App Runner service..."
  SERVICE_URL=$(aws apprunner update-service \
    --region "$REGION" \
    --service-arn "$EXISTING_ARN" \
    --source-configuration "$SOURCE_CONFIG" \
    --query 'Service.ServiceUrl' \
    --output text)
fi

# ── Done ──────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  DEPLOYMENT SUBMITTED SUCCESSFULLY!${NC}"
echo ""
echo -e "  Your dashboard URL (available in ~3-5 min):"
echo -e "  ${CYAN}https://$SERVICE_URL${NC}"
echo ""
echo -e "  Check deployment status:"
echo -e "  ${YELLOW}aws apprunner list-services --region $REGION${NC}"
echo ""
echo -e "  To update later, just run this script again."
echo -e "${GREEN}════════════════════════════════════════════════════════════${NC}"
