# Semester Final Project — Highly Available WordPress on AWS

**Student:** Dmitrii Razumenko  
**Course:** AMS Cloud Computing  
**Deployment:** Terraform + AWS CLI  
**Project type:** Extension of completed WordPress, ALB/HA, and RDS assessments

## Project Goal

The project combines the completed assessments into one web service:

```text
Internet browser
       |
       | HTTP :80
       v
Application Load Balancer (public, 2 AZs)
       |
       | HTTP :80, only from ALB security group
       v
Auto Scaling Group (min 2, desired 2, max 4)
  +--------------------+       +--------------------+
  | WordPress EC2      |       | WordPress EC2      |
  | us-east-1a         |       | us-east-1b         |
  +--------------------+       +--------------------+
       \                          /
        \ MySQL :3306, only from /
         v                      v
            Amazon RDS MySQL (private)
```

## New Work Beyond the Assessments

- Launch template and Auto Scaling Group rather than two fixed EC2 targets.
- Two desired WordPress instances across two Availability Zones.
- ALB health check at `/health.html` and `health_check_type = "ELB"` for ASG replacement.
- Target-tracking CPU policy, with maximum capacity of four instances.
- One private RDS MySQL database shared by every WordPress node.
- Shared WordPress authentication salts supplied through an environment variable.
- Repeatable verification of routing, RDS privacy, and web-tier failover.

## Security Design

| Traffic flow | Rule |
| --- | --- |
| Internet → ALB | TCP `80` from `0.0.0.0/0` |
| ALB → WordPress ASG | TCP `80` only from ALB security group |
| WordPress ASG → RDS | TCP `3306` only from WordPress security group |
| Internet → WordPress EC2 | Not permitted |
| Internet → RDS | Not permitted; `publicly_accessible = false` |

## Verified Deployment Result

| Test | Result | Evidence |
| --- | --- | --- |
| Terraform plan | `11 to add, 0 to change, 0 to destroy` | [plan summary](evidence/07-plan-summary-and-outputs.png) |
| Terraform apply | `11 added, 0 changed, 0 destroyed` | [apply](evidence/08-terraform-apply.png) |
| ALB target health | Two initial WordPress targets were healthy | [target health](evidence/10-two-healthy-targets.png) |
| ASG placement | One healthy node in each of `us-east-1a` and `us-east-1b` | [ASG state](evidence/12-asg-two-inservice-instances.png) |
| ALB routing | `/health.html` returned both initial instance IDs | [responses](evidence/15-alb-health-responses.png) |
| Database application check | `/db-health.php` returned `db-ok` | [db check](evidence/13-db-health-ok.png) |
| WordPress application | Dashboard opened through ALB | [dashboard](evidence/14-wordpress-dashboard.png) |
| RDS privacy | RDS was `available` and `Public = False` | [RDS check](evidence/16-rds-private-and-security-boundary.png) |
| MySQL network boundary | TCP `3306` only from WordPress SG, no public CIDR | [security group](evidence/16-rds-private-and-security-boundary.png) |
| Fault tolerance | One ASG instance terminated; ALB kept serving; replacement became healthy | [termination](evidence/17-terminated-asg-instance.png), [service](evidence/18-alb-available-during-failover.png), [replacement](evidence/19-asg-replacement-healthy.png) |

## Command Log

[commands.md](commands.md) contains every command section with **Key output**, **Interpretation**, and evidence links.

## Scope and Honest Limitations

High availability is proved for the **WordPress web tier**. RDS is single-AZ for this short AWS Academy lab, so database failover is not claimed. `wp-content/uploads` is not shared across EC2 instances; a production deployment would use shared/object storage for media.

The instances have public IPv4 addresses for default-VPC bootstrap downloads, but their security group does not allow direct inbound HTTP. Browser traffic goes through the ALB.

## Repository Contents

- Terraform: `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, `user-data.sh`
- Documentation: `README.md`, `commands.md`, `report.md`, `finished.txt`
- Evidence: `evidence/`
- Non-sensitive input template: `terraform.tfvars.example`
- Git ignore rules: `.gitignore`

Do not commit `terraform.tfvars`, `terraform.tfstate*`, `plan.out`, AWS credentials, or passwords.

## Cleanup

After GitHub push and grading:

```powershell
terraform destroy
```
