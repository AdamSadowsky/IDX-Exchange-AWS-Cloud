# PropertyLite Week 12 Architecture

PropertyLite runs on **Amazon ECS Fargate** in `us-east-1`. A public Application Load Balancer (ALB) accepts HTTP requests on port `80` and forwards them to Flask on port `8080`. The ECS service keeps two tasks running in private subnets across `us-east-1a` and `us-east-1b`. The ECS security group allows inbound traffic on `8080` from the ALB security group.

## What Week 12 keeps and replaces

| Weeks | Earlier labs | Week 12 decision |
|---|---|---|
| 1–2 | IAM, MFA, AWS Budgets, IAM Access Analyzer, S3 | Keep account access and budget controls. Use separate IAM roles for ECS, the app, and deployments. The training S3 bucket stays separate. |
| 3–4 | EC2, EBS snapshots, S3, RDS MySQL, DynamoDB | Replace the EC2 app host with Fargate. Use the DynamoDB `Properties` table in place of the CSV. RDS, S3, and EBS snapshots remain separate labs. |
| 5–6 | VPC, subnets, route tables, internet gateway, NAT gateway, security groups, EC2 bastion, ALB, launch template, EC2 Auto Scaling Group | Reuse the VPC and ALB design. Put the ALB in public subnets and Fargate in private subnets. The ECS service takes over from the EC2 Auto Scaling Group and launch template. |
| 7 | API Gateway, Lambda, DynamoDB, SQS and dead-letter queue | Keep the DynamoDB table. The public API now runs through ALB and ECS. API Gateway, Lambda, and the queues remain separate labs. |
| 8–9 | Terraform VPC module, Docker, ECR, ECS Fargate, task definitions | Bring the network and ECS configuration into Week 12 Terraform. Reuse the Docker build and ECR repository. |
| 10–11 | GitHub Actions, IAM OIDC and AWS STS, CloudWatch, SNS, Cost Explorer | Keep push-to-`main` deployments. Use ECS blue/green and define the dashboard and CPU alarm in Terraform. Reuse the `training-alerts` SNS topic and review costs in Cost Explorer. |

## Final-state diagram

```mermaid
flowchart TB
    Clients["API clients"]
    CI["GitHub Actions using OIDC and AWS STS"]
    ECR["ECR PropertyLite image"]
    DDB["DynamoDB Properties table"]
    CW["CloudWatch CPU dashboard and alarm"]
    SNS["SNS training-alerts"]

    subgraph VPC["VPC 10.1.0.0/16 across two Availability Zones"]
        ALB["Public ALB with blue and green target groups"]
        ECS["Two private ECS Fargate tasks"]
        NAT["Public NAT gateway and internet gateway"]
        ALB -->|"HTTP port 8080"| ECS
        ECS -->|"Outbound AWS API traffic"| NAT
    end

    Clients -->|"HTTP port 80"| ALB
    CI -->|"Push Docker image"| ECR
    CI -->|"Trigger ECS deployment"| ECS
    NAT -->|"Pull image"| ECR
    NAT -->|"Read listings using ECS task role"| DDB
    ECS -->|"Publish service CPU metric"| CW
    CW -->|"Send alarm notification"| SNS
```

During a release, ECS starts the new tasks in the alternate target group and waits for health checks before shifting production traffic. The previous tasks stay running for five minutes after the switch to allow rollback.