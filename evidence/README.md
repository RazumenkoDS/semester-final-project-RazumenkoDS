# Evidence Index

All screenshots were collected during the actual deployment in `us-east-1`.

1. `01-secrets-confirmed.png` — secret environment variables set without values.
2. `02-init-validate.png` — Terraform initialization, formatting, validation.
3. `03-plan-target-group-health-check.png` — target group health check plan.
4. `04-plan-alb-security-group.png` — public ALB HTTP rule.
5. `05-plan-wordpress-security-group.png` — WordPress HTTP only from ALB SG.
6. `06-plan-rds-security-group.png` — MySQL only from WordPress SG.
7. `07-plan-summary-and-outputs.png` — plan summary and outputs.
8. `08-terraform-apply.png` — apply completed.
9. `09-terraform-output.png` — deployment outputs.
10. `10-two-healthy-targets.png` — two ALB targets healthy.
11. `11-alb-routes-to-two-instances.png` — both initial backend nodes served ALB requests.
12. `12-asg-two-inservice-instances.png` — two ASG instances in two AZs.
13. `13-db-health-ok.png` — PHP-to-RDS check.
14. `14-wordpress-dashboard.png` — WordPress Dashboard through ALB.
15. `15-alb-health-responses.png` — repeated ALB health responses.
16. `16-rds-private-and-security-boundary.png` — private RDS and restricted MySQL ingress.
17. `17-terminated-asg-instance.png` — intentional EC2 termination.
18. `18-alb-available-during-failover.png` — ALB service during replacement.
19. `19-asg-replacement-healthy.png` — replacement target became healthy.
20. `terminal-session.log` — text PowerShell session log.

No screenshot containing the initial WordPress setup password is included.
