#!/bin/bash
# scripts/frontend_userdata.sh
# Frontend EC2 initialization script (runs once, as root, at first boot)

# Update system
dnf update -y

# Install nginx
dnf install -y nginx

# Start and enable nginx
systemctl start nginx
systemctl enable nginx

# Create a simple index page
cat > /usr/share/nginx/html/index.html <<HTML
<!DOCTYPE html>
<html>
<head>
    <title>Frontend Server</title>
</head>
<body>
    <h1>Frontend Server Running</h1>
    <p>This is the frontend tier of your 3-tier application</p>
</body>
</html>
HTML
