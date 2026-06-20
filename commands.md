# Commands Log — Semester Final Project

**Project:** Highly Available WordPress on AWS with ALB, Auto Scaling Group, and private RDS MySQL  
**Student:** Dmitrii Razumenko  
**Region:** `us-east-1`  
**Environment:** Windows PowerShell  
**Deployment date:** 20 June 2026

Run commands from the repository root. Do **not** commit AWS credentials, RDS passwords, WordPress administrator passwords, `terraform.tfvars`, Terraform state, or `plan.out`.


## 1. Prepare the Repository and Secrets

```powershell
cd C:\Dankook\AWS\semester-final-project-RazumenkoDS
Copy-Item terraform.tfvars.example terraform.tfvars

aws sts get-caller-identity
aws configure get region
terraform version

$env:TF_VAR_db_master_password = 'Use-A-Unique-Lab-Password-Here'
$env:TF_VAR_wordpress_auth_salt = 'Use-At-Least-32-Allowed-Characters-For-Shared-WordPress-Salts'

if ($env:TF_VAR_db_master_password) { 'TF_VAR_db_master_password is set' }
if ($env:TF_VAR_wordpress_auth_salt) { 'TF_VAR_wordpress_auth_salt is set' }
```

### Key output

```text
aws configure get region
us-east-1

terraform version
Terraform v1.15.6
on windows_amd64

TF_VAR_db_master_password is set
TF_VAR_wordpress_auth_salt is set
```

`aws sts get-caller-identity` was included as a preflight command, but its output was not saved in the terminal log. The later Terraform deployment and AWS CLI calls succeeded, confirming that the AWS Academy credentials were usable.

### Interpretation

Terraform was run in `us-east-1`. Both sensitive Terraform variables were supplied through the PowerShell environment; no secret values were printed or stored in Terraform variable files.

**Evidence:** ![secret variables confirmed](evidence/01-secrets-confirmed.png)


## 2. Initialize, Format, and Validate Terraform

```powershell
terraform init
terraform fmt
terraform validate
```

### Key output

```text
Terraform has been successfully initialized!

terraform fmt
main.tf
terraform.tfvars

Success! The configuration is valid.
```

Terraform installed `hashicorp/aws v5.100.0` and created `.terraform.lock.hcl`.

### Interpretation

The AWS provider was initialized, the configuration was normalized with `terraform fmt`, and `terraform validate` confirmed that the Terraform configuration was valid before creating AWS resources.

**Evidence:** ![Terraform init, fmt, and validate](evidence/02-init-validate.png)

## 3. Create and Review the Terraform Plan

```powershell
terraform plan -out plan.out
terraform show plan.out
```

### Key output

```text
Plan: 11 to add, 0 to change, 0 to destroy.
Saved the plan to: plan.out
```

The plan included:

```text
- public Application Load Balancer and HTTP listener
- ALB target group with /health.html health check
- launch template and Auto Scaling Group for WordPress EC2
- target-tracking CPU scaling policy
- private RDS MySQL and DB subnet group
- ALB, WordPress, and RDS security groups
```

Important planned settings:

```text
ASG: min 2, desired 2, max 4
ASG health-check type: ELB
Target-group health check: HTTP /health.html, matcher 200
RDS: mysql, db.t3.micro, port 3306, publicly_accessible = false
Selected Availability Zones: us-east-1a and us-east-1b
```

### Interpretation

Terraform planned a WordPress **web tier** across two Availability Zones. The plan separates network access correctly: the Internet reaches the ALB, the ALB reaches WordPress, and only WordPress reaches RDS MySQL on port `3306`.

**Evidence:** ![target-group plan](evidence/03-plan-target-group-health-check.png) ![ALB security group](evidence/04-plan-alb-security-group.png) ![WordPress security group](evidence/05-plan-wordpress-security-group.png) ![RDS security group](evidence/06-plan-rds-security-group.png) ![plan summary](evidence/07-plan-summary-and-outputs.png)

## 4. Apply the Reviewed Plan and Inspect Outputs

```powershell
terraform apply plan.out
terraform output
```

### Key output

```text
Apply complete! Resources: 11 added, 0 changed, 0 destroyed.
```

Selected Terraform outputs:

```text
alb_dns_name           = dima-final-wp-alb-1484199346.us-east-1.elb.amazonaws.com
alb_name               = dima-final-wp-alb
autoscaling_group_name = dima-final-wp-asg
rds_instance_id        = dima-final-wp-mysql
rds_port               = 3306
selected_availability_zones = us-east-1a, us-east-1b
wordpress_url          = http://dima-final-wp-alb-1484199346.us-east-1.elb.amazonaws.com/
```

### Interpretation

All 11 planned resources were created successfully. The WordPress public entry point is the ALB DNS name; no direct EC2 public IP is used for browser access.

**Evidence:** 
![Terraform apply](evidence/08-terraform-apply.png) ![Terraform outputs](evidence/09-terraform-output.png)
## 5. Verify Two Healthy ALB Targets and the Auto Scaling Group

```powershell
$albDns = terraform output -raw alb_dns_name
$targetGroupArn = terraform output -raw target_group_arn
$asgName = terraform output -raw autoscaling_group_name

aws elbv2 describe-target-health `
  --target-group-arn $targetGroupArn `
  --query 'TargetHealthDescriptions[].{InstanceId:Target.Id,Port:Target.Port,State:TargetHealth.State,Reason:TargetHealth.Reason}' `
  --output table

aws autoscaling describe-auto-scaling-groups `
  --auto-scaling-group-names $asgName `
  --query 'AutoScalingGroups[0].Instances[].{InstanceId:InstanceId,AZ:AvailabilityZone,Lifecycle:LifecycleState,Health:HealthStatus}' `
  --output table
```
### Key output

Initial target health:

```text
InstanceId                 Port  Reason  State
i-0e4d3dbef4dbf021e        80    None    healthy
i-05ca6b991253a475f        80    None    healthy
```

Initial Auto Scaling Group status:

```text
AZ          Health   InstanceId               Lifecycle
us-east-1a  Healthy  i-05ca6b991253a475f      InService
us-east-1b  Healthy  i-0e4d3dbef4dbf021e      InService
```

### Interpretation

Before testing failure recovery, the ALB target group had two healthy WordPress instances. The ASG placed one healthy `InService` instance in each selected Availability Zone.

**Evidence:** 
![two healthy ALB targets](evidence/10-two-healthy-targets.png)![two ASG instances in service](evidence/12-asg-two-inservice-instances.png)

## 6. Verify ALB Routing to Both WordPress Instances

```powershell
1..10 | ForEach-Object {
  curl.exe -s "http://$albDns/health.html"
  ''
  Start-Sleep -Seconds 1
}
```

### Key output

The ALB returned health responses from both backend instances:

```text
instance_id=i-05ca6b991253a475f
availability_zone=us-east-1a

instance_id=i-0e4d3dbef4dbf021e
availability_zone=us-east-1b
```

Each response also showed the same RDS endpoint and `database_name=wordpressdb`.

### Interpretation

Repeated requests through the ALB were served by both WordPress nodes across two Availability Zones. Both nodes used the same RDS database configuration.

**Evidence:** 
![responses from both WordPress instances](evidence/11-alb-routes-to-two-instances.png), ![repeated ALB-routed health checks](evidence/15-alb-health-responses.png)

## 7. Verify PHP-to-RDS Connectivity and WordPress

```powershell
curl.exe -s "http://$albDns/db-health.php"
Start-Process "http://$albDns/"
```

### Key output

```text
db-ok
```

The WordPress setup page opened through the ALB, and the WordPress Dashboard opened after browser-based installation.

### Interpretation

`db-ok` confirms that PHP on the WordPress web tier connected successfully to the private RDS MySQL database. The Dashboard confirms that WordPress was operational through the ALB.

**Evidence:** 
![PHP-to-RDS check](evidence/13-db-health-ok.png)
![WordPress Dashboard](evidence/14-wordpress-dashboard.png)

---

## 8. Verify Private RDS and the MySQL Security Boundary

```powershell
$rdsId = terraform output -raw rds_instance_id
$securityGroups = terraform output -json security_group_ids | ConvertFrom-Json

aws rds describe-db-instances `
  --db-instance-identifier $rdsId `
  --query 'DBInstances[0].{Status:DBInstanceStatus,Endpoint:Endpoint.Address,Port:Endpoint.Port,Public:PubliclyAccessible,MultiAZ:MultiAZ,Engine:Engine}' `
  --output table

aws ec2 describe-security-groups `
  --group-ids $securityGroups.rds `
  --query 'SecurityGroups[0].IpPermissions' `
  --output json
```

### Key output

RDS state:

```text
Endpoint  dima-final-wp-mysql.c3guiw6medzd.us-east-1.rds.amazonaws.com
Engine    mysql
MultiAZ   False
Port      3306
Public    False
Status    available
```

RDS ingress:

```json
{
  "IpProtocol": "tcp",
  "FromPort": 3306,
  "ToPort": 3306,
  "UserIdGroupPairs": [
    {
      "Description": "MySQL only from WordPress ASG",
      "GroupId": "sg-0eb91e531de0a36c2"
    }
  ],
  "IpRanges": [],
  "Ipv6Ranges": []
}
```

### Interpretation

The RDS database was available but not publicly accessible. Port `3306` had no public IPv4/IPv6 CIDR rules and allowed MySQL only from the WordPress application security group.

**Evidence:** 
![private RDS and restricted MySQL rule](evidence/16-rds-private-and-security-boundary.png)

---

## 9. Fault-Tolerance Test: Terminate One ASG Instance

```powershell
$instanceIdsText = aws autoscaling describe-auto-scaling-groups `
  --auto-scaling-group-names $asgName `
  --query 'AutoScalingGroups[0].Instances[?LifecycleState==`InService`].InstanceId' `
  --output text

$instanceIds = $instanceIdsText -split '\s+'
$victimInstanceId = $instanceIds[0]
"Terminating ASG instance: $victimInstanceId"

aws ec2 terminate-instances --instance-ids $victimInstanceId

# The ALB must keep serving the remaining healthy instance.
1..10 | ForEach-Object {
  curl.exe -s "http://$albDns/health.html"
  ''
  Start-Sleep -Seconds 2
}

# Wait until two target-group members are healthy again.
do {
  Start-Sleep -Seconds 20
  aws elbv2 describe-target-health `
    --target-group-arn $targetGroupArn `
    --query 'TargetHealthDescriptions[].{InstanceId:Target.Id,State:TargetHealth.State}' `
    --output table
} while ((aws elbv2 describe-target-health `
  --target-group-arn $targetGroupArn `
  --query 'length(TargetHealthDescriptions[?TargetHealth.State==`healthy`])' `
  --output text) -lt 2)

aws autoscaling describe-auto-scaling-groups `
  --auto-scaling-group-names $asgName `
  --query 'AutoScalingGroups[0].Instances[].{InstanceId:InstanceId,AZ:AvailabilityZone,Lifecycle:LifecycleState,Health:HealthStatus}' `
  --output table
```

### Key output

The terminated instance was:

```text
Terminating ASG instance: i-05ca6b991253a475f
CurrentState: shutting-down
PreviousState: running
```

During replacement, every ALB health response came from the surviving instance:

```text
instance_id=i-0e4d3dbef4dbf021e
availability_zone=us-east-1b
```

Replacement target health changed from:

```text
i-0ad411663c4e749d6  unhealthy
i-0e4d3dbef4dbf021e  healthy
```

to:

```text
i-0ad411663c4e749d6  healthy
i-0e4d3dbef4dbf021e  healthy
```

### Interpretation

One WordPress EC2 instance was intentionally terminated. The site remained reachable through the ALB because the surviving healthy node continued to serve requests. The ASG started a replacement; after bootstrap and ALB health checks completed, the target group again had two healthy members. This proves fault tolerance for the **web tier**.

**Evidence:** 
![instance termination](evidence/17-terminated-asg-instance.png) ![ALB remained available during failover](evidence/18-alb-available-during-failover.png) ![replacement target became healthy](evidence/19-asg-replacement-healthy.png)

## 10. Terraform Drift Check

```powershell
terraform plan
```

### Key output

This optional post-failover command was **not captured** in the terminal log, so this document does not claim a real result.

Expected output after ASG recovery:

```text
No changes. Your infrastructure matches the configuration.
```

### Interpretation

The EC2 nodes are owned by the Auto Scaling Group, not by standalone Terraform EC2 resources. The ASG can replace a failed instance without Terraform manually creating the replacement.


## 11. Git and Submission

```powershell
git add README.md commands.md report.md finished.txt evidence `
  main.tf variables.tf outputs.tf versions.tf user-data.sh `
  terraform.tfvars.example .gitignore .terraform.lock.hcl

git status
git commit -m "Complete HA WordPress final project with ALB ASG and RDS"

git remote add origin https://github.com/mobile-os-dku-cis-mse/semester-final-project-RazumenkoDS.git
git push -u origin main
```

### Key output

GitHub submission output was not part of the AWS terminal log. Before committing, make sure `git status` does **not** stage:

```text
terraform.tfvars
terraform.tfstate
terraform.tfstate.backup
plan.out
.terraform/
AWS credentials
```

### Interpretation

Only source code, documentation, and evidence must be committed. Local state and all secrets stay outside Git.

---

## 12. Cleanup

```powershell
terraform destroy
```

### Key output

Cleanup was not executed during evidence collection. No destruction result is claimed.

### Interpretation

Run cleanup only after GitHub submission and sufficient time for instructor review. RDS deletion may take several minutes.

---

## Evidence Index

| # | File | Proof |
| --- | --- | --- |
| 1 | [01-secrets-confirmed.png](evidence/01-secrets-confirmed.png) | Secrets existed as environment variables without revealing values |
| 2 | [02-init-validate.png](evidence/02-init-validate.png) | Terraform initialized and validated |
| 3–7 | [plan screenshots](evidence/03-plan-target-group-health-check.png) | Target group, three security groups, and plan summary |
| 8 | [08-terraform-apply.png](evidence/08-terraform-apply.png) | Successful apply |
| 9 | [09-terraform-output.png](evidence/09-terraform-output.png) | ALB, ASG, RDS, and subnet outputs |
| 10 | [10-two-healthy-targets.png](evidence/10-two-healthy-targets.png) | Two initially healthy targets |
| 11 / 15 | [ALB routed health checks](evidence/15-alb-health-responses.png) | Both backend instances served requests |
| 12 | [12-asg-two-inservice-instances.png](evidence/12-asg-two-inservice-instances.png) | ASG had two healthy InService nodes in two AZs |
| 13 | [13-db-health-ok.png](evidence/13-db-health-ok.png) | PHP-to-RDS connection succeeded |
| 14 | [14-wordpress-dashboard.png](evidence/14-wordpress-dashboard.png) | WordPress dashboard opened through ALB |
| 16 | [16-rds-private-and-security-boundary.png](evidence/16-rds-private-and-security-boundary.png) | RDS private status and MySQL SG boundary |
| 17–19 | [failover evidence](evidence/17-terminated-asg-instance.png) | Instance termination, continued ALB service, replacement healthy |
