# RetireWell: Discovery Notes (DevOps)

What the discovery meeting decided, and what DevOps builds from it.

## The application

- **Purpose:** let customers open retirement accounts, contribute money, choose funds, and see a projected balance at retirement.
- **Services:** 4 back-end microservices + 1 front end.

| Service | Job | Talks to |
|---|---|---|
| web | serves the page, routes `/api/*` to the services | all four |
| accounts | stores retirement accounts | database |
| contributions | records money going in, employer match | database, accounts |
| portfolio | fund catalog, fund choices per account | database |
| projections | estimates the balance at retirement | accounts, contributions, portfolio |

## Technology decisions

| Item | Decision |
|---|---|
| Language | Python 3.12 (FastAPI); web on nginx |
| Database | PostgreSQL 16 |
| Source control | Git, hosted on GitHub |
| Cloud | AWS, region eu-west-2 (London): the TLS certificate is in ACM there |
| Containers run on | ECS with Fargate |
| Image registry | ECR |
| Infrastructure as Code | Terraform |
| CI/CD | GitHub Actions first, then Jenkins |
| Environments | dev, prod |

## Data and security

- Stores **PII**: names, emails, salaries. Encrypt at rest and in transit.
- Secrets (DB password) live in **AWS Secrets Manager**, never in code or images.
- Only **web** is reachable from the internet. Services and the database stay private.

## Developer contract

To go through the pipeline, every service repo must have:

1. A `requirements.txt` with pinned versions (`==`)
2. Tests that run with `pytest` (where tests exist)
3. A `/health` endpoint returning 200
4. The app listening on port 8000 (web: 8080)
5. All configuration read from environment variables

## Timeline

Pipeline and infrastructure ready in **1 month**, in parallel with development.
