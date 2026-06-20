# Final Project: Highly Available WordPress Web Tier on AWS
# Reuses the AWS Academy default VPC so the project can focus on ALB, ASG,
# RDS, security boundaries, and Terraform-based repeatability.

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default_vpc" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

data "aws_subnet" "default_vpc" {
  for_each = toset(data.aws_subnets.default_vpc.ids)
  id       = each.value
}

# Amazon Linux 2023 AMI supplied by AWS through the public SSM parameter path.
data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  subnets_by_az = {
    for _, subnet in data.aws_subnet.default_vpc :
    subnet.availability_zone => subnet.id...
  }

  # The ALB and RDS DB subnet group require at least two Availability Zones.
  selected_azs = slice(sort(keys(local.subnets_by_az)), 0, 2)
  selected_subnet_ids = [
    for az in local.selected_azs : sort(local.subnets_by_az[az])[0]
  ]

  alb_name          = "${var.name_prefix}-alb"
  target_group_name = "${var.name_prefix}-tg"
  asg_name          = "${var.name_prefix}-asg"
  db_identifier     = "${var.name_prefix}-mysql"

  common_tags = {
    Course    = "AMS Cloud Computing"
    Project   = "semester-final"
    ManagedBy = "Terraform"
    Owner     = "RazumenkoDS"
  }
}

# Public entry point: browser traffic reaches only the Application Load Balancer.
resource "aws_security_group" "alb" {
  name        = "${var.name_prefix}-alb-sg"
  description = "Allow public HTTP to the Application Load Balancer"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "Public HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Forward traffic to WordPress targets"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}-alb-sg"
  })
}

# WordPress instances accept HTTP only from the ALB security group.
resource "aws_security_group" "wordpress" {
  name        = "${var.name_prefix}-wordpress-sg"
  description = "Allow HTTP from the ALB and outbound access for bootstrap and RDS"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description     = "HTTP only from ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    description = "Package downloads, WordPress download, and RDS connection"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}-wordpress-sg"
  })
}

# RDS is never public. MySQL can be reached only by instances with the WordPress SG.
resource "aws_security_group" "rds" {
  name        = "${var.name_prefix}-rds-sg"
  description = "Allow MySQL only from the WordPress application security group"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description     = "MySQL only from WordPress ASG"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.wordpress.id]
  }

  egress {
    description = "Allow RDS service responses"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}-rds-sg"
  })
}

resource "aws_db_subnet_group" "wordpress" {
  name        = "${var.name_prefix}-db-subnets"
  description = "Two-AZ DB subnet group for the final-project WordPress database"
  subnet_ids  = local.selected_subnet_ids

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}-db-subnets"
  })
}

resource "aws_db_instance" "wordpress" {
  identifier = local.db_identifier

  engine            = "mysql"
  instance_class    = var.db_instance_class
  allocated_storage = var.db_allocated_storage
  storage_type      = "gp3"

  db_name  = var.db_name
  username = var.db_master_username
  password = var.db_master_password
  port     = 3306

  db_subnet_group_name   = aws_db_subnet_group.wordpress.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false
  multi_az               = var.db_multi_az

  # Lab settings: make the environment removable after grading.
  backup_retention_period = var.db_backup_retention_days
  deletion_protection     = false
  skip_final_snapshot     = true
  apply_immediately       = true

  tags = merge(local.common_tags, {
    Name = local.db_identifier
  })
}

resource "aws_lb_target_group" "wordpress" {
  name        = local.target_group_name
  port        = 80
  protocol    = "HTTP"
  target_type = "instance"
  vpc_id      = data.aws_vpc.default.id

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 2
    interval            = 15
    timeout             = 5
    protocol            = "HTTP"
    path                = "/health.html"
    matcher             = "200"
    port                = "traffic-port"
  }

  tags = merge(local.common_tags, {
    Name = local.target_group_name
  })
}

resource "aws_lb" "wordpress" {
  name                             = local.alb_name
  internal                         = false
  load_balancer_type               = "application"
  security_groups                  = [aws_security_group.alb.id]
  subnets                          = local.selected_subnet_ids
  enable_cross_zone_load_balancing = true

  tags = merge(local.common_tags, {
    Name = local.alb_name
  })
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.wordpress.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.wordpress.arn
  }
}

# Each replacement instance receives the same RDS endpoint and the same shared
# WordPress authentication seed. This avoids breaking WordPress cookies when
# the ALB sends a later request to another healthy instance.
resource "aws_launch_template" "wordpress" {
  name_prefix            = "${var.name_prefix}-wordpress-"
  image_id               = data.aws_ssm_parameter.al2023_ami.value
  instance_type          = var.instance_type
  update_default_version = true

  network_interfaces {
    associate_public_ip_address = true
    delete_on_termination       = true
    device_index                = 0
    security_groups             = [aws_security_group.wordpress.id]
  }

  user_data = base64encode(templatefile("${path.module}/user-data.sh", {
    name_prefix            = var.name_prefix
    db_name                = var.db_name
    db_username            = var.db_master_username
    db_password            = var.db_master_password
    db_host                = aws_db_instance.wordpress.address
    db_port                = aws_db_instance.wordpress.port
    wordpress_table_prefix = var.wordpress_table_prefix
    wordpress_auth_salt    = var.wordpress_auth_salt
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tag_specifications {
    resource_type = "instance"

    tags = merge(local.common_tags, {
      Name = "${var.name_prefix}-wordpress-asg"
      Role = "wordpress-web"
    })
  }

  tag_specifications {
    resource_type = "volume"

    tags = merge(local.common_tags, {
      Name = "${var.name_prefix}-wordpress-volume"
    })
  }

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}-wordpress-launch-template"
  })
}

resource "aws_autoscaling_group" "wordpress" {
  name                      = local.asg_name
  min_size                  = var.asg_min_size
  desired_capacity          = var.asg_desired_capacity
  max_size                  = var.asg_max_size
  vpc_zone_identifier       = local.selected_subnet_ids
  target_group_arns         = [aws_lb_target_group.wordpress.arn]
  health_check_type         = "ELB"
  health_check_grace_period = var.asg_health_check_grace_period
  wait_for_capacity_timeout = "20m"
  wait_for_elb_capacity     = var.asg_desired_capacity
  force_delete              = true

  launch_template {
    id      = aws_launch_template.wordpress.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${var.name_prefix}-wordpress-asg"
    propagate_at_launch = true
  }

  tag {
    key                 = "Role"
    value               = "wordpress-web"
    propagate_at_launch = true
  }

  lifecycle {
    precondition {
      condition = (
        var.asg_min_size >= 2 &&
        var.asg_desired_capacity >= var.asg_min_size &&
        var.asg_max_size >= var.asg_desired_capacity
      )
      error_message = "For this HA project, use at least two desired WordPress instances and set max_size >= desired_capacity >= min_size."
    }
  }

  depends_on = [
    aws_lb_listener.http,
    aws_db_instance.wordpress
  ]
}

# Target tracking is the final-project scalability extension.
resource "aws_autoscaling_policy" "cpu_target" {
  name                   = "${var.name_prefix}-cpu-target"
  autoscaling_group_name = aws_autoscaling_group.wordpress.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = var.cpu_target_utilization
  }
}
