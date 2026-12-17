# PropertyLite disaster recovery runbook

**Week 12, exercise 75**  
**Date:** December 16, 2026  
**ECS service:** `property-api-service` in `training-cluster`, `us-east-1`

## Goal

Verify that PropertyLite stays reachable when one ECS task stops and that ECS restores the service to two running tasks.

## Procedure

1. In ECS, confirm two tasks are running, one in `us-east-1a` and one in `us-east-1b`. Record the listing IDs in the DynamoDB `Properties` table.
2. Start the following health checks in WSL. Use the current ALB hostname if it has changed.

   ```bash
   ALB_HOST='alb-454910724.us-east-1.elb.amazonaws.com'
   while true; do
     printf '%s ' "$(date +%T)"
     curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 \
       "http://$ALB_HOST/health"
     sleep 1
   done
   ```

3. After several `200` responses, stop one task in ECS. Record the stop time and keep the health checks running.
4. Refresh ECS until it shows two running tasks again. Record the replacement task’s start time and Availability Zone. Stop the health checks with `Ctrl+C`.
5. If a check fails, record the first failed check and the next `200`. Review the ECS service events for the cause. After the drill, compare the DynamoDB listings with the list from step 1.

## Results

| Measure | Observed result |
| --- | --- |
| API downtime | **None observed.** All 76 checks returned `200` from 10:26:04 to 10:27:31 p.m. ET. |
| Task replacement | ECS returned to **2 running, 0 pending**. The exact replacement time and the replacement task’s Availability Zone were not recorded. |
| Data loss | **0 of 3 sample listings lost.** `R100234`, `R100235`, and `R100236` were present before the drill and in the post-drill DynamoDB scan at 10:37:45 p.m. ET. |

The 1 minute 27 second window is how long the API was monitored. The data-loss result applies to the three listings checked during this ECS task-loss drill.