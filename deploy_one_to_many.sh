#!/bin/bash
set -e

# ==========================
# ASCII Art Header
# ==========================
cat << "EOF"
  ____  _____ ____  _     ___   ____ ______   __
 | __ )| ____|  _ \| |   / _ \ / ___|  _ \ \ / /
 |  _ \|  _| | |_) | |  | | | | |   | |_) \ V / 
 | |_) | |___|  __/| |__| |_| | |___|  _ < | |  
 |____/|_____|_|   |_____\___/ \____|_| \_\|_|  

 BY NIGHT_KING
EOF

# ==========================
# Find ZIP files
# ==========================
ZIP_FILES=$(find /root -maxdepth 1 -type f -name "*.zip")
[ -z "$ZIP_FILES" ] && echo "No zip files found in /root" && exit 1

echo "Found ZIP files:"
for z in $ZIP_FILES; do basename "$z"; done

# ==========================
# Process each ZIP
# ==========================
for ZIP_PATH in $ZIP_FILES; do
    ZIPFILE=$(basename "$ZIP_PATH")

    echo -e "\nEnter domain for $ZIPFILE (example.com or sub.example.com):"
    read -r DOMAIN
    [ -z "$DOMAIN" ] && echo "Domain empty, skipping" && continue

    # ==========================
    # Detect root vs subdomain
    # ==========================
    DOTS=$(echo "$DOMAIN" | awk -F'.' '{print NF-1}')

    if [ "$DOTS" -eq 1 ]; then
        SERVER_NAMES="$DOMAIN www.$DOMAIN"
        CERT_DOMAINS="-d $DOMAIN -d www.$DOMAIN"
    else
        SERVER_NAMES="$DOMAIN"
        CERT_DOMAINS="-d $DOMAIN"
    fi

    # ==========================
    # Paths
    # ==========================
    SITE_DIR="/var/www/$DOMAIN/html"
    NGINX_AVAILABLE="/etc/nginx/sites-available/$DOMAIN"
    NGINX_ENABLED="/etc/nginx/sites-enabled/$DOMAIN"

    echo "Deploying to $SITE_DIR"

    mkdir -p "$SITE_DIR"
    rm -rf "$SITE_DIR"/*
    cp "$ZIP_PATH" "$SITE_DIR/"
    cd "$SITE_DIR"
    unzip "$ZIPFILE"
    rm "$ZIPFILE"

    [ ! -f index.html ] && echo "index.html missing, skipping $DOMAIN" && continue

    chown -R www-data:www-data "$SITE_DIR"
    find "$SITE_DIR" -type d -exec chmod 755 {} \;
    find "$SITE_DIR" -type f -exec chmod 644 {} \;

    # ==========================
    # Create Nginx config (HTTP)
    # ==========================
    cat > "$NGINX_AVAILABLE" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name $SERVER_NAMES;

    root $SITE_DIR;
    index index.html;

    location / {
        try_files \$uri \$uri/ /index.html;
    }
}
EOF

    ln -sf "$NGINX_AVAILABLE" "$NGINX_ENABLED"

    nginx -t
    systemctl reload nginx

    # ==========================
    # SSL
    # ==========================
    echo "Install SSL for $DOMAIN? (y/n)"
    read -r SSL

    if [[ "$SSL" =~ ^[Yy]$ ]]; then
        if ! command -v certbot &>/dev/null; then
            apt update
            apt install -y certbot python3-certbot-nginx
        fi

        echo "Requesting certificate for: $CERT_DOMAINS"
        certbot --nginx $CERT_DOMAINS \
            --non-interactive \
            --agree-tos \
            --email layer2zksync@gmail.com \
            --redirect
    fi

    echo "✅ DONE: https://$DOMAIN"
done

echo "🚀 All deployments completed"
