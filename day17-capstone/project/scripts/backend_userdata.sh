#!/bin/bash
# scripts/backend_userdata.sh
# Backend EC2 initialization script (runs once, as root, at first boot)

# Update system
dnf update -y

# MySQL command-line client, to test the database connection
# (package name from the AWS RDS docs for Amazon Linux 2023)
dnf install -y mariadb105

# Git, for deploying your application code later
dnf install -y git

# A simple health check script
mkdir -p /opt/backend
cat > /opt/backend/health.sh <<'SCRIPT'
#!/bin/bash
echo "Backend server is healthy"
SCRIPT
chmod +x /opt/backend/health.sh

echo "Backend server initialization complete"
