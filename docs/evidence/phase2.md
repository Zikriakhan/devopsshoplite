# Phase 2 Verification Evidence

> **Status: PENDING EXTERNAL EXECUTION** — Requires an active AWS account (`ap-south-1`), EC2 VM (`t3.medium`, Ubuntu 24.04), DNS `A` record, and GitHub repository variables/secrets.

## Checklist of Required Evidence

- [ ] **ECR Repositories & Scan Findings**
  - Screenshot or CLI output showing `shoplite/proxy`, `shoplite/frontend`, `shoplite/catalog`, `shoplite/inventory`, and `shoplite/orders` with commit SHA tags, immutable tags enabled, scan-on-push enabled, and 0 critical findings:
    ```bash
    TAG=$(git rev-parse HEAD)
    for repo in proxy frontend catalog inventory orders; do
      aws ecr describe-image-scan-findings \
        --region ap-south-1 \
        --repository-name "shoplite/$repo" \
        --image-id imageTag="$TAG"
    done
    ```

- [ ] **GitHub Actions CI (`ci.yml`) & Deploy (`deploy.yml`)**
  - Link/screenshot of green `ci.yml` run on a Pull Request (`hadolint` + matrix build + size budgets).
  - Link/screenshot of green `deploy.yml` run on `main` (OIDC auth + ECR push + SSH deploy + smoke test).

- [ ] **VM Verification (`YOUR_DOMAIN` and `ELASTIC_IP`)**
  - On the VM, rerun Phase 1 tests 2–8 and 11 with `YOUR_DOMAIN` in place of `shoplite.test`.
  - On the VM, verify only ports `22` and `80` are listening:
    ```bash
    sudo ss -tlnp
    ```
  - From laptop:
    - `http://YOUR_DOMAIN` opens the ShopLite UI in browser
    - `curl -v http://ELASTIC_IP` -> empty reply (`444`)
    - `curl -v --max-time 5 http://ELASTIC_IP:3000` -> times out (security group & not published)

- [ ] **Live Rollback Check**
  - Output of rolling back on the VM:
    ```bash
    IMAGE_TAG=<previous-commit-sha> /opt/shoplite/deploy.sh
    ```

- [ ] **EC2 Cleanup**
  - Screenshot/output showing the EC2 instance stopped/terminated after grading.
