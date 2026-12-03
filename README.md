# ShopLite

Multi-service online shop split across six Docker containers and three user-defined Docker networks (`edge-net`, `frontend-net`, `backend-net`), built with plain `docker` commands, shell scripts, Amazon ECR, and GitHub Actions.

## Architecture

```
Browser (http://shoplite.test or VM domain on port 80)
   │
   ▼  port 80 (only published port)
┌──────────────────────────────────────┐
│ proxy (nginx, edge-net)              │  Answers only to SERVER_NAME; returns 444 otherwise
└──────────────────────────────────────┘
   │  edge-net
   ▼
┌──────────────────────────────────────┐
│ frontend (React + nginx)             │  edge-net + frontend-net; proxies /api/* to backends
└──────────────────────────────────────┘
   │  frontend-net
   ├────────────────────┬────────────────────┐
   ▼                    ▼                    ▼
┌──────────────┐ ┌──────────────┐ ┌──────────────┐
│   catalog    │ │  inventory   │ │    orders    │
│ Node.js 26   │ │   Go 1.26    │ │   Java 21    │
│  port 3000   │ │  port 8081   │ │  port 8082   │
│  (products)  │ │   (stock)    │ │   (orders)   │
└──────────────┘ └──────────────┘ └──────────────┘
   │                    │                    │
   └────────────────────┴────────────────────┘
                        │  backend-net (--internal, no internet)
                        ▼
               ┌─────────────────┐
               │    postgres     │
               │   17-alpine     │
               │ volume: pgdata  │
               └─────────────────┘
```

## Phase 1: Run Locally

### 1. Configure `.env` and hosts

```bash
cp .env.example .env
```

Add `127.0.0.1 shoplite.test` to `/etc/hosts` (or `C:\Windows\System32\drivers\etc\hosts` on Windows).

### 2. Build all five service images

```bash
docker build -t shop-proxy:1.0.0 ./proxy
docker build -t shop-frontend:1.0.0 ./frontend
docker build -t shop-catalog:1.0.0 ./catalog-service
docker build -t shop-inventory:1.0.0 ./inventory-service
docker build -t shop-orders:1.0.0 ./order-service
```

### 3. Start and stop the stack

```bash
chmod +x scripts/*.sh
TAG=1.0.0 ./scripts/up.sh
```

Open `http://shoplite.test`.

To stop and remove containers and networks (preserving `pgdata`):

```bash
./scripts/down.sh
```

To also delete the database volume:

```bash
./scripts/down.sh --purge
```

## Phase 2: AWS ECR, EC2 VM, and GitHub Actions

### 1. Create ECR repositories (`ap-south-1`)

```bash
REGION=ap-south-1

for repo in shoplite/proxy shoplite/frontend shoplite/catalog shoplite/inventory shoplite/orders; do
  aws ecr create-repository \
    --region "$REGION" \
    --repository-name "$repo" \
    --image-scanning-configuration scanOnPush=true \
    --image-tag-mutability IMMUTABLE

  aws ecr put-lifecycle-policy \
    --region "$REGION" \
    --repository-name "$repo" \
    --lifecycle-policy-text '{
      "rules": [{
        "rulePriority": 1,
        "description": "Keep only the last 10 images",
        "selection": {
          "tagStatus": "any",
          "countType": "imageCountMoreThan",
          "countNumber": 10
        },
        "action": { "type": "expire" }
      }]
    }'
done
```

### 2. Push manually to ECR

```bash
./scripts/push.sh
```

Check scan findings (example for catalog):

```bash
TAG=$(git rev-parse HEAD)
aws ecr describe-image-scan-findings \
  --region ap-south-1 \
  --repository-name shoplite/catalog \
  --image-id imageTag="$TAG"
```

### 3. Prepare the EC2 VM

- Launch Ubuntu 24.04 LTS (`t3.medium`), attach an Elastic IP, point your DNS `A` record to it.
- Security group: allow TCP `80` from anywhere, TCP `22` (keys only, `PasswordAuthentication no`).
- Attach an IAM instance role with `AmazonEC2ContainerRegistryPullOnly`.
- Install Docker Engine and AWS CLI v2, and add your user to the `docker` group.
- Create `/opt/shoplite/db` and place `/opt/shoplite/.env` (`chmod 600`) with real passwords and `SERVER_NAME=<your-domain>`.

### 4. GitHub Actions Configuration

- Create an IAM OIDC provider for `token.actions.githubusercontent.com` (`sts.amazonaws.com`) and an IAM role trusting `repo:ORG/shoplite:ref:refs/heads/main` with ECR push permissions on `shoplite/*`.
- Repository variables: `AWS_ROLE_ARN`, `APP_DOMAIN`.
- Environment `production` secrets: `VM_HOST`, `VM_USER`, `VM_SSH_KEY`.

### 5. Deploy and Roll Back

Merges to `main` automatically run `.github/workflows/deploy.yml`. To deploy or roll back manually on the VM to any previous commit SHA:

```bash
IMAGE_TAG=<commit-sha> /opt/shoplite/deploy.sh
```

## Ignored Hadolint Rules

- **`DL3018` (`proxy/Dockerfile`, `frontend/Dockerfile`, `catalog-service/Dockerfile`)**: Alpine `apk add --no-cache` packages (`libcap`, `gettext-envsubst`, `binutils`, `libatomic`, `libstdc++`, `libgcc`) are left unpinned on purpose so builds stay reproducible across Alpine security patch updates without failing when older patch versions are pruned from Alpine mirrors.
