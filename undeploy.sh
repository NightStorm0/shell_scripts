#!/bin/bash

# ASCII Art Header
cat << "EOF"
  ____  _____ ____  _     ___   ____ ______   __
 | __ )| ____|  _ \| |   / _ \ / ___|  _ \ \ / /
 |  _ \|  _| | |_) | |  | | | | |   | |_) \ V / 
 | |_) | |___|  __/| |__| |_| | |___|  _ < | |  
 |____/|_____|_|   |_____\___/ \____|_| \_\|_|  
                                                
 BY NIGHT_KING
EOF

# Step 1: List all sites with numbers
echo "Listing all sites in /etc/nginx/sites-available/:"
SITES=$(ls /etc/nginx/sites-available/)
if [ -z "$SITES" ]; then
    echo "Error: No sites found in /etc/nginx/sites-available/."
    exit 1
fi

# Display sites with numbers
INDEX=1
SITE_ARRAY=()
echo "Available sites:"
while read -r SITE; do
    echo "[$INDEX] $SITE"
    SITE_ARRAY+=("$SITE")
    ((INDEX++))
done <<< "$SITES"

# Step 2: Prompt for site selection
echo -n "Enter the number of the site to undeploy (1-$((INDEX-1))): "
read -r SITE_NUMBER

# Validate input
if ! [[ "$SITE_NUMBER" =~ ^[0-9]+$ ]] || [ "$SITE_NUMBER" -lt 1 ] || [ "$SITE_NUMBER" -ge "$INDEX" ]; then
    echo "Error: Invalid selection. Please enter a number between 1 and $((INDEX-1))."
    exit 1
fi

# Get selected domain
DOMAIN=${SITE_ARRAY[$((SITE_NUMBER-1))]}

# Step 3: Confirm undeployment
echo "You selected: $DOMAIN"
echo -n "Are you sure you want to undeploy $DOMAIN? This will remove its Nginx config, move HTML files to /root/legacy_sites, and delete its SSL certificate (y/n): "
read -r CONFIRM
if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    echo "Undeployment cancelled."
    exit 0
fi

# Variables
NGINX_AVAILABLE="/etc/nginx/sites-available/$DOMAIN"
NGINX_ENABLED="/etc/nginx/sites-enabled/$DOMAIN"
SITE_DIR="/var/www/$DOMAIN"
LEGACY_DIR="/root/legacy_sites/$DOMAIN"

# Step 4: Remove symbolic link
if [ -L "$NGINX_ENABLED" ]; then
    echo "Removing symbolic link $NGINX_ENABLED..."
    rm "$NGINX_ENABLED"
    if [ $? -ne 0 ]; then
        echo "Error: Failed to remove symbolic link $NGINX_ENABLED."
        exit 1
    fi
else
    echo "No symbolic link found at $NGINX_ENABLED."
fi

# Step 5: Delete Nginx configuration file
if [ -f "$NGINX_AVAILABLE" ]; then
    echo "Backing up and deleting $NGINX_AVAILABLE..."
    cp "$NGINX_AVAILABLE" "/root/backup_${DOMAIN}_$(date +%F_%H-%M-%S).conf"
    rm "$NGINX_AVAILABLE"
    if [ $? -ne 0 ]; then
        echo "Error: Failed to delete $NGINX_AVAILABLE."
        exit 1
    fi
else
    echo "No configuration file found at $NGINX_AVAILABLE."
fi

# Step 6: Test and reload Nginx
echo "Testing Nginx configuration..."
nginx -t
if [ $? -ne 0 ]; then
    echo "Error: Nginx configuration test failed. Please check /var/log/nginx/error.log."
    exit 1
fi
echo "Reloading Nginx..."
systemctl reload nginx
if [ $? -ne 0 ]; then
    echo "Error: Failed to reload Nginx."
    exit 1
fi

# Step 7: Move HTML files to legacy_sites
if [ -d "$SITE_DIR" ]; then
    echo "Moving $SITE_DIR to $LEGACY_DIR..."
    mkdir -p "/root/legacy_sites"
    mv "$SITE_DIR" "$LEGACY_DIR"
    if [ $? -ne 0 ]; then
        echo "Error: Failed to move $SITE_DIR to $LEGACY_DIR."
        exit 1
    fi
else
    echo "No HTML directory found at $SITE_DIR."
fi

# Step 8: Delete SSL certificate (if exists)
echo "Checking for SSL certificate for $DOMAIN..."
CERT_NAME=$(certbot certificates 2>/dev/null | grep -B1 "$DOMAIN" | grep "Certificate Name" | awk '{print $3}')
if [ -n "$CERT_NAME" ]; then
    echo "Deleting SSL certificate for $DOMAIN (Certificate Name: $CERT_NAME)..."
    certbot delete --cert-name "$CERT_NAME"
    if [ $? -ne 0 ]; then
        echo "Error: Failed to delete SSL certificate for $DOMAIN."
        exit 1
    fi
else
    echo "No SSL certificate found for $DOMAIN."
fi

# Step 9: Verify successful deletion
echo "Verifying undeployment of $DOMAIN..."
# Check Nginx config
if [ -f "$NGINX_AVAILABLE" ] || [ -L "$NGINX_ENABLED" ]; then
    echo "Warning: Nginx configuration for $DOMAIN still exists."
else
    echo "Nginx configuration successfully removed."
fi
# Check HTML directory
if [ -d "$SITE_DIR" ]; then
    echo "Warning: HTML directory $SITE_DIR still exists."
else
    echo "HTML directory successfully moved to $LEGACY_DIR."
fi
# Check SSL certificate
if certbot certificates 2>/dev/null | grep -q "$DOMAIN"; then
    echo "Warning: SSL certificate for $DOMAIN still exists."
else
    echo "SSL certificate successfully deleted."
fi
# Test site accessibility
if curl -s -I "http://$DOMAIN" >/dev/null 2>&1; then
    echo "Warning: Site $DOMAIN is still accessible. Check Nginx configuration or DNS settings."
else
    echo "Site $DOMAIN is no longer accessible."
fi

echo "Undeployment of $DOMAIN complete!"
echo "Check logs if needed: tail -f /var/log/nginx/error.log"
