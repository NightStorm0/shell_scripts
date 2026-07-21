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

# Step 1: Scan for ZIP files in /root/
ZIP_FILES=$(find /root/ -maxdepth 1 -type f -name "*.zip")
if [ -z "$ZIP_FILES" ]; then
    echo "Error: No .zip files found in /root/."
    exit 1
fi

# Count and list ZIP files
ZIP_COUNT=$(echo "$ZIP_FILES" | wc -l)
echo "Found $ZIP_COUNT zip(s):"
ZIP_ARRAY=($ZIP_FILES)
for i in "${!ZIP_ARRAY[@]}"; do
    echo "[$i] $(basename "${ZIP_ARRAY[$i]}")"
done

# Step 2: Prompt user to select a ZIP file
echo -e "\nEnter the number of the ZIP file to use:"
read -r ZIP_INDEX

# Validate selection
if ! [[ "$ZIP_INDEX" =~ ^[0-9]+$ ]] || [ "$ZIP_INDEX" -ge "$ZIP_COUNT" ] || [ "$ZIP_INDEX" -lt 0 ]; then
    echo "Error: Invalid selection. Please enter a number between 0 and $((ZIP_COUNT-1))."
    exit 1
fi

SELECTED_ZIP=${ZIP_ARRAY[$ZIP_INDEX]}
ZIPFILE=$(basename "$SELECTED_ZIP")
echo "Selected ZIP: $ZIPFILE"

# Step 3: Loop to process domains
while true; do
    echo -e "\nEnter the domain name (e.g., example.com) or type 'stop' to exit:"
    read -r DOMAIN

    # Check if user wants to stop
    if [ "$DOMAIN" = "stop" ]; then
        echo "Stopping deployment."
        break
    fi

    # Validate domain input
    if [ -z "$DOMAIN" ]; then
        echo "Error: Domain name cannot be empty. Try again."
        continue
    fi

    # Variables
    SITE_DIR="/var/www/$DOMAIN/html"
    NGINX_AVAILABLE="/etc/nginx/sites-available/$DOMAIN"
    NGINX_ENABLED="/etc/nginx/sites-enabled/$DOMAIN"

    # Step 4: Check if zip file exists
    if [ ! -f "$SELECTED_ZIP" ]; then
        echo "Error: Zip file $SELECTED_ZIP not found. Exiting."
        exit 1
    fi

    # Step 5: Create site directory and clear existing content
    echo "Creating directory $SITE_DIR..."
    mkdir -p "$SITE_DIR"
    if [ -d "$SITE_DIR" ]; then
        echo "Clearing existing content in $SITE_DIR..."
        rm -rf "$SITE_DIR"/*
    fi

    # Step 6: Copy and extract zip file
    echo "Copying and extracting $ZIPFILE to $SITE_DIR..."
    cp "$SELECTED_ZIP" "$SITE_DIR/"
    cd "$SITE_DIR"
    unzip "$ZIPFILE"
    if [ $? -ne 0 ]; then
        echo "Error: Failed to extract $ZIPFILE."
        continue
    fi
    rm "$ZIPFILE"

    # Step 7: Validate index.html
    if [ ! -f "index.html" ]; then
        echo "Error: index.html not found in $SITE_DIR."
        continue
    fi    

    # Step 8: Set permissions
    echo "Setting permissions for $SITE_DIR..."
    chown -R www-data:www-data "$SITE_DIR"
    find "$SITE_DIR" -type d -exec chmod 755 {} \;
    find "$SITE_DIR" -type f -exec chmod 644 {} \;

    # Step 9: Check for conflicting server names
    echo "Checking for conflicting server names..."
    CONFLICTS=$(grep -r "server_name.*$DOMAIN" /etc/nginx/ | grep -v "$NGINX_AVAILABLE" | wc -l)
    if [ "$CONFLICTS" -gt 0 ]; then
        echo "Error: Found conflicting server_name entries for $DOMAIN. Please remove them:"
        grep -r "server_name.*$DOMAIN" /etc/nginx/ | grep -v "$NGINX_AVAILABLE"
        continue
    fi

    # Step 10: Create Nginx server block
    echo "Creating Nginx configuration for $DOMAIN..."
    cat > "$NGINX_AVAILABLE" << EOL
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN www.$DOMAIN;
    root $SITE_DIR;
    index index.html index.htm;

    location / {
        try_files \$uri \$uri/ /index.html;
    }

    location /branch/ {
        add_header 'Access-Control-Allow-Origin' '*' always;
        add_header 'Access-Control-Allow-Methods' 'GET, OPTIONS' always;
        if (\$request_method = 'OPTIONS') {
            add_header 'Access-Control-Allow-Origin' '*' always;
            add_header 'Access-Control-Allow-Methods' 'GET, OPTIONS' always;
            add_header 'Content-Type' 'text/plain; charset=utf-8';
            add_header 'Content-Length' 0;
            return 204;
        }
        try_files \$uri \$uri/ /index.html;
    }
}
EOL

    # Step 11: Enable the site
    echo "Enabling site by creating symlink..."
    rm -f "$NGINX_ENABLED"
    ln -s "$NGINX_AVAILABLE" "$NGINX_ENABLED"

    # Step 12: Test Nginx configuration
    echo "Testing Nginx configuration..."
    nginx -t
    if [ $? -ne 0 ]; then
        echo "Error: Nginx configuration test failed. Please check $NGINX_AVAILABLE."
        continue
    fi

    # Step 13: Reload Nginx
    echo "Reloading Nginx..."
    systemctl reload nginx

    # Step 14: Install SSL with Certbot
    echo "Installing SSL with Certbot for $DOMAIN..."
    ufw allow 443/tcp
    if ! command -v certbot &> /dev/null; then
        echo "Installing Certbot..."
        apt install -y certbot python3-certbot-nginx
    else
        echo "Certbot already installed, skipping installation."
    fi
    certbot --nginx -d "$DOMAIN" -d "www.$DOMAIN" --non-interactive --agree-tos --email layer2zksync@gmail.com --redirect
    if [ $? -ne 0 ]; then
        echo "Error: Certbot SSL setup failed. Please run manually: certbot --nginx -d $DOMAIN -d www.$DOMAIN"
        continue
    fi

    # Step 15: Test the site
    echo "Testing site with curl..."
    curl "https://$DOMAIN"
    echo "Site setup complete for $DOMAIN! Check https://$DOMAIN in your browser."
    echo "Verify files: ls -l $SITE_DIR"
    echo "Check logs if needed: tail -f /var/log/nginx/error.log"
done

echo "All deployments complete!"
