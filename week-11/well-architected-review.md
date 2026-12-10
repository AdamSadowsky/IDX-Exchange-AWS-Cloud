# Week 11 Well-Architected Review — PropertyLite

I deployed PropertyLite to ECS Fargate with Terraform, automated releases with GitHub Actions and ECR, and added CloudWatch monitoring with SNS alerts. Earlier in the capstone, I configured EC2 Auto Scaling and built a serverless property lookup.

| Pillar | Score | Gap | Fix |
| --- | --- | --- | --- |
| Operational Excellence | 4/5 | Releases are automated, but rollback is manual. | Document how to redeploy the last working release. |
| Security | 3/5 | ECS tasks are directly reachable from the internet. | Place the tasks in private subnets behind an HTTPS load balancer. |
| Reliability | 3/5 | ECS replaces failed tasks, but the service normally runs one task. | Run two tasks across separate Availability Zones. |
| Performance Efficiency | 3/5 | Autoscaling was implemented for the EC2 deployment. The Fargate service has a fixed task count. | Add CPU-based ECS Service Auto Scaling. |
| Cost Optimization | 3/5 | Cost Explorer shows spend by service, with room for project-level tracking. | Use a PropertyLite cost allocation tag to group project expenses. |
| Sustainability | 3/5 | The Fargate training service runs between lab sessions. | Schedule it to scale to zero outside lab hours. |