# Semester Final Project Report

## Title

**Highly Available WordPress Web Tier on AWS: ALB, Auto Scaling Group, and Private RDS MySQL, deployed with Terraform**

## Objective

This project combines the course topics into one reproducible WordPress web service. It extends the earlier ALB/HA and EC2/RDS assessments by placing WordPress behind an Application Load Balancer, maintaining the web tier with an Auto Scaling Group, and connecting every node to private RDS MySQL.

## Implemented Architecture

```text
Browser -> public ALB :80 -> WordPress ASG EC2 :80 -> private RDS MySQL :3306
```

The ALB and ASG used default-VPC subnets in `us-east-1a` and `us-east-1b`. RDS remained private; its MySQL rule accepted only the WordPress application security group.

## Resources Created

Terraform applied **11 resources** successfully:

- public Application Load Balancer;
- target group with `/health.html` health check;
- HTTP listener;
- WordPress launch template;
- Auto Scaling Group;
- CPU target-tracking policy;
- private RDS MySQL instance;
- DB subnet group;
- ALB, WordPress, and RDS security groups.

## Validation Results

| Validation item | Result |
| --- | --- |
| Terraform validation | Successful |
| Terraform plan | `11 to add, 0 to change, 0 to destroy` |
| Terraform apply | `11 added, 0 changed, 0 destroyed` |
| Initial ALB health | Two healthy targets on port `80` |
| Initial ASG state | Two healthy `InService` instances, one in each AZ |
| ALB routing | Repeated `/health.html` requests reached both initial instance IDs |
| PHP-to-RDS connectivity | `/db-health.php` returned `db-ok` |
| WordPress | Dashboard opened through the ALB |
| RDS privacy | MySQL database was `available` and `Public = False` |
| RDS security rule | TCP `3306` only from WordPress SG; no public IPv4/IPv6 CIDR |
| Fault tolerance | Termination did not stop ALB service; replacement became healthy |

## Fault-Tolerance Test

The test terminated ASG instance `i-05ca6b991253a475f`. During replacement, the ALB continued returning health responses from survivor `i-0e4d3dbef4dbf021e` in `us-east-1b`.

AWS created replacement instance `i-0ad411663c4e749d6`. It first appeared as `unhealthy` during bootstrap, then passed the ALB health check and became `healthy`. The target group returned to two healthy instances.

This proves web-tier fault tolerance: one failed WordPress node did not make the site unavailable, and the ASG restored the desired capacity.

**Evidence:** ![instance termination](evidence/17-terminated-asg-instance.png) ![ALB service during failover](evidence/18-alb-available-during-failover.png) ![replacement healthy](evidence/19-asg-replacement-healthy.png).

## Security Result

RDS verification showed:

```text
Engine:  mysql
Port:    3306
Public:  False
Status:  available
```

The single RDS ingress rule allowed MySQL TCP `3306` from the WordPress application security group. `IpRanges` and `Ipv6Ranges` were empty.

**Evidence:** 
![private RDS and security boundary](evidence/16-rds-private-and-security-boundary.png)

## Scope and Limitations

The project validates high availability for the **web tier**, not RDS. RDS is intentionally single-AZ for the AWS Academy lab, and shared media storage for multi-instance WordPress is not implemented.

## Cleanup

After grading:

```powershell
terraform destroy
```
