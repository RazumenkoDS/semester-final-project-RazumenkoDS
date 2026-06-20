output "wordpress_url" {
  description = "Public URL of the WordPress site through the Application Load Balancer"
  value       = "http://${aws_lb.wordpress.dns_name}/"
}

output "health_check_url" {
  description = "ALB-routed endpoint that identifies the responding WordPress instance"
  value       = "http://${aws_lb.wordpress.dns_name}/health.html"
}

output "db_check_url" {
  description = "ALB-routed PHP endpoint that verifies WordPress instances can query RDS"
  value       = "http://${aws_lb.wordpress.dns_name}/db-health.php"
}

output "alb_name" {
  description = "ALB name for AWS CLI verification"
  value       = aws_lb.wordpress.name
}

output "alb_dns_name" {
  description = "Public DNS name of the Application Load Balancer"
  value       = aws_lb.wordpress.dns_name
}

output "target_group_arn" {
  description = "Target group ARN for target-health verification"
  value       = aws_lb_target_group.wordpress.arn
}

output "autoscaling_group_name" {
  description = "Auto Scaling Group name for CLI verification and failover testing"
  value       = aws_autoscaling_group.wordpress.name
}

output "rds_instance_id" {
  description = "RDS identifier for AWS CLI verification"
  value       = aws_db_instance.wordpress.identifier
}

output "rds_endpoint" {
  description = "Private RDS endpoint used by all WordPress instances"
  value       = aws_db_instance.wordpress.address
}

output "rds_port" {
  description = "RDS MySQL port"
  value       = aws_db_instance.wordpress.port
}

output "selected_availability_zones" {
  description = "Two Availability Zones used by the ALB, ASG, and DB subnet group"
  value       = local.selected_azs
}

output "selected_subnet_ids" {
  description = "Default-VPC subnets selected in two Availability Zones"
  value       = local.selected_subnet_ids
}

output "security_group_ids" {
  description = "Security-group IDs for verifying the ALB -> WordPress -> RDS boundary"
  value = {
    alb       = aws_security_group.alb.id
    wordpress = aws_security_group.wordpress.id
    rds       = aws_security_group.rds.id
  }
}
