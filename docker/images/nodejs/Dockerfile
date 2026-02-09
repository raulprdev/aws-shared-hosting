# =============================================================================
# Node.js Image
# =============================================================================
# Base image for Node.js sites on AWS shared hosting.
# Includes dumb-init for proper signal handling and debugging tools.
#
# Build:
#   docker build --platform linux/amd64 -t nodejs-custom:20-alpine .
#
# Push to ECR:
#   aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <ECR_URL>
#   docker tag nodejs-custom:20-alpine <ECR_URL>/shared-hosting-nodejs:20-alpine
#   docker push <ECR_URL>/shared-hosting-nodejs:20-alpine
# =============================================================================

FROM node:20-alpine

RUN apk add --no-cache \
    curl \
    dumb-init \
    vim \
    nano \
    htop

WORKDIR /app

EXPOSE 8100

ENTRYPOINT ["dumb-init", "--"]
CMD ["node", "server.js"]
