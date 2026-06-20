variable "aws_region" {
  description = "AWS region used by the AWS Academy lab"
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = "Short lowercase prefix used in AWS resource names"
  type        = string
  default     = "dima-final-wp"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,16}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 3-18 characters, start with a lowercase letter, end with a letter or number, and use only lowercase letters, numbers, and hyphens."
  }
}

variable "instance_type" {
  description = "EC2 instance type used by the WordPress Auto Scaling Group"
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  description = "Minimum number of WordPress instances. Keep at least 2 for web-tier high availability."
  type        = number
  default     = 2
}

variable "asg_desired_capacity" {
  description = "Desired number of WordPress instances after terraform apply"
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum number of WordPress instances allowed by target-tracking scaling"
  type        = number
  default     = 4
}

variable "asg_health_check_grace_period" {
  description = "Seconds the ASG waits before evaluating ELB health checks for a new instance"
  type        = number
  default     = 600
}

variable "cpu_target_utilization" {
  description = "Target average ASG CPU percentage for the target-tracking scaling policy"
  type        = number
  default     = 60

  validation {
    condition     = var.cpu_target_utilization > 0 && var.cpu_target_utilization < 100
    error_message = "cpu_target_utilization must be between 0 and 100."
  }
}

variable "db_instance_class" {
  description = "RDS instance class for the WordPress MySQL database"
  type        = string
  default     = "db.t3.micro"
}

variable "db_allocated_storage" {
  description = "Allocated RDS storage in GiB"
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Initial MySQL database name used by WordPress"
  type        = string
  default     = "wordpressdb"

  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9_]{0,63}$", var.db_name))
    error_message = "db_name must start with a letter and contain only letters, numbers, and underscores."
  }
}

variable "db_master_username" {
  description = "RDS master username used by the WordPress application"
  type        = string
  default     = "wpadmin"

  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9_]{0,15}$", var.db_master_username))
    error_message = "db_master_username must start with a letter and contain up to 16 letters, numbers, or underscores."
  }
}

variable "db_master_password" {
  description = "RDS master password. Set it through TF_VAR_db_master_password, never terraform.tfvars."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.db_master_password) >= 8 && length(var.db_master_password) <= 41
    error_message = "db_master_password must contain 8-41 characters."
  }

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=,.!-]+$", var.db_master_password))
    error_message = "For this lab, db_master_password may use only letters, numbers, and _+=,.!- characters."
  }
}

variable "db_multi_az" {
  description = "Enable RDS Multi-AZ standby. Default false keeps AWS Academy cost lower; the project HA proof focuses on the web tier."
  type        = bool
  default     = false
}

variable "db_backup_retention_days" {
  description = "Number of automated RDS backup days. Default 0 is a temporary lab setting."
  type        = number
  default     = 0
}

variable "wordpress_table_prefix" {
  description = "WordPress database table prefix"
  type        = string
  default     = "wp_"

  validation {
    condition     = can(regex("^[A-Za-z0-9_]+$", var.wordpress_table_prefix))
    error_message = "wordpress_table_prefix may contain only letters, numbers, and underscores."
  }
}

variable "wordpress_auth_salt" {
  description = "Shared seed used to generate identical WordPress auth salts on every ASG instance. Set with TF_VAR_wordpress_auth_salt."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=,.!@#%.-]{32,128}$", var.wordpress_auth_salt))
    error_message = "wordpress_auth_salt must be 32-128 characters and use only letters, numbers, and _+=,.!@#%.- characters."
  }
}
