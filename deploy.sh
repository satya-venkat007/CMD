#!/bin/bash
set -e

ECR_REGISTRY="200222959965.dkr.ecr.us-east-1.amazonaws.com"
ECR_REPO="CKDwebsite"
TAG="prod-v7"                         # ← production tag
INSTANCE_ID="i-074e509f8c55e5567"    # ← update if different prod instance
ECR_REGION="us-east-1"
SSM_REGION="ap-south-2"

echo "==> Logging into ECR..."
aws ecr get-login-password --region $ECR_REGION | \
  docker login --username AWS --password-stdin $ECR_REGISTRY

echo "==> Building image..."
docker compose build nextjs

echo "==> Pushing to ECR with tag $TAG..."
docker push $ECR_REGISTRY/$ECR_REPO:$TAG

echo "==> Deploying to production server via SSM..."
COMMAND_ID=$(aws ssm send-command \
  --region $SSM_REGION \
  --instance-ids "$INSTANCE_ID" \
  --document-name "AWS-RunShellScript" \
  --parameters "commands=[
    \"aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin 200222959965.dkr.ecr.us-east-1.amazonaws.com\",
    \"docker pull 200222959965.dkr.ecr.us-east-1.amazonaws.com/CKDwebsite:$TAG\",
    \"cd /home/ubuntu/app && docker compose down && docker compose up -d\",
    \"docker compose -f /home/ubuntu/app/docker-compose.yml exec nginx nginx -s reload || true\"
  ]" \
  --query "Command.CommandId" \
  --output text)

echo "==> Waiting for deployment to complete..."
aws ssm wait command-executed \
  --region $SSM_REGION \
  --command-id "$COMMAND_ID" \
  --instance-id "$INSTANCE_ID"

echo "==> Deployment output:"
aws ssm get-command-invocation \
  --region $SSM_REGION \
  --command-id "$COMMAND_ID" \
  --instance-id "$INSTANCE_ID" \
  --query "StandardOutputContent" \
  --output text

echo "==> Done! Site is live at https://CKD.com"