#!/bin/bash
set -euo pipefail

exec > >(tee /var/log/wordpress-user-data.log | logger -t wordpress-user-data -s 2>/dev/console) 2>&1

NAME_PREFIX="${name_prefix}"
DB_NAME="${db_name}"
DB_USER="${db_username}"
DB_PASSWORD="${db_password}"
DB_HOST="${db_host}"
DB_PORT="${db_port}"
TABLE_PREFIX="${wordpress_table_prefix}"
WORDPRESS_AUTH_SALT="${wordpress_auth_salt}"

PACKAGES=(
  wget
  httpd
  php-fpm
  php
  php-devel
  php-json
  php-mysqli
  php-mysqlnd
  php-gd
  php-intl
  php-mbstring
  php-xml
  php-zip
  gzip
  openssl
  tar
  mariadb105
)

dnf install -y "$${PACKAGES[@]}"

systemctl enable --now httpd
systemctl enable --now php-fpm
systemctl is-active --quiet httpd
systemctl is-active --quiet php-fpm

METADATA_TOKEN=$(curl -fsS -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

metadata() {
  local path="$1"
  curl -fsS -H "X-aws-ec2-metadata-token: $${METADATA_TOKEN}" \
    "http://169.254.169.254/latest/meta-data/$${path}"
}

INSTANCE_ID=$(metadata "instance-id")
AVAILABILITY_ZONE=$(metadata "placement/availability-zone")

# RDS is created before the ASG, but the loop also protects replacement
# instances from short database-network or service readiness delays.
for attempt in $(seq 1 60); do
  if mysql -h "$${DB_HOST}" -P "$${DB_PORT}" -u "$${DB_USER}" -p"$${DB_PASSWORD}" "$${DB_NAME}" \
    -e "SELECT 1;" >/dev/null 2>&1; then
    echo "RDS connection check passed"
    break
  fi

  if [ "$${attempt}" -eq 60 ]; then
    echo "RDS connection check failed after $${attempt} attempts"
    exit 1
  fi

  sleep 10
done

wget -q https://wordpress.org/latest.tar.gz -O /tmp/latest.tar.gz
tar -xzf /tmp/latest.tar.gz -C /tmp

rm -rf /var/www/html/*
cp -r /tmp/wordpress/. /var/www/html/
cp /var/www/html/wp-config-sample.php /var/www/html/wp-config.php

replace_placeholder() {
  local key="$1"
  local value="$2"
  local escaped
  escaped=$(printf '%s' "$${value}" | sed -e 's/[\\/&]/\\&/g')
  sed -i "s|$${key}|$${escaped}|g" /var/www/html/wp-config.php
}

replace_placeholder "database_name_here" "$${DB_NAME}"
replace_placeholder "username_here" "$${DB_USER}"
replace_placeholder "password_here" "$${DB_PASSWORD}"
replace_placeholder "localhost" "$${DB_HOST}:$${DB_PORT}"
sed -i "s/^\$table_prefix = 'wp_';/\$table_prefix = '$${TABLE_PREFIX}';/" /var/www/html/wp-config.php

# The seed is shared by every replacement instance. Each key remains different,
# but the generated set is identical across the ASG so ALB routing does not
# invalidate WordPress authentication cookies.
for key in AUTH_KEY SECURE_AUTH_KEY LOGGED_IN_KEY NONCE_KEY AUTH_SALT SECURE_AUTH_SALT LOGGED_IN_SALT NONCE_SALT; do
  value=$(printf '%s' "$${WORDPRESS_AUTH_SALT}:$${key}" | sha256sum | awk '{print $1}')
  sed -i "0,/put your unique phrase here/s//$${value}/" /var/www/html/wp-config.php
done

cat > /var/www/html/health.html <<EOF_HEALTH
ok
project=wordpress-alb-asg-rds
name_prefix=$${NAME_PREFIX}
instance_id=$${INSTANCE_ID}
availability_zone=$${AVAILABILITY_ZONE}
database_host=$${DB_HOST}
database_name=$${DB_NAME}
EOF_HEALTH

cat > /var/www/html/db-health.php <<PHP
<?php
\$mysqli = mysqli_init();
if (!\$mysqli) {
    http_response_code(500);
    echo "db-error: mysqli_init failed\\n";
    exit;
}

if (!@\$mysqli->real_connect('$${DB_HOST}', '$${DB_USER}', '$${DB_PASSWORD}', '$${DB_NAME}', (int) '$${DB_PORT}')) {
    http_response_code(500);
    echo "db-error: " . mysqli_connect_error() . "\\n";
    exit;
}

\$result = \$mysqli->query('SELECT 1 AS ok');
if (!\$result) {
    http_response_code(500);
    echo "db-error: query failed\\n";
    exit;
}

echo "db-ok\\n";
PHP

# Enable WordPress .htaccess support, then apply conservative file permissions.
sed -i '/<Directory "\/var\/www\/html">/,/<\/Directory>/ s/AllowOverride None/AllowOverride All/' /etc/httpd/conf/httpd.conf
chown -R apache:apache /var/www/html
find /var/www/html -type d -exec chmod 755 {} \;
find /var/www/html -type f -exec chmod 644 {} \;
chmod 640 /var/www/html/wp-config.php
restorecon -R /var/www/html || true

systemctl restart php-fpm
systemctl restart httpd
systemctl is-active --quiet httpd
