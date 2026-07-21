#!/bin/bash

# Paths
SCRIPT_DIR="$(dirname "$(realpath "$0")")"
DUMMY_TEMPLATE="$SCRIPT_DIR/dummy.html"
CONFIG_FILE="$SCRIPT_DIR/site.config"
LOG_FILE="/var/log/site-toggle.log"

# Ensure dummy.html exists
if [ ! -f "$DUMMY_TEMPLATE" ]; then
    echo "$(date): Error: $DUMMY_TEMPLATE missing, creating it" >> "$LOG_FILE"
    cat > "$DUMMY_TEMPLATE" << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="robots" content="noindex">
    <title>Site Temporarily Unavailable</title>
    <style> body { font-family: Arial; text-align: center; margin-top: 50px; } </style>
</head>
<body>
    <h1>Site is currently offline.</h1>
    <p>This site is under maintenance. Please check back later.</p>
</body>
</html>
EOF
    chmod 644 "$DUMMY_TEMPLATE" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chmod $DUMMY_TEMPLATE" >> "$LOG_FILE"
    chown root:www-data "$DUMMY_TEMPLATE" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chown $DUMMY_TEMPLATE" >> "$LOG_FILE"
fi

# Ensure site.config exists
if [ ! -f "$CONFIG_FILE" ]; then
    echo "$(date): Creating empty $CONFIG_FILE" >> "$LOG_FILE"
    touch "$CONFIG_FILE"
    chmod 600 "$CONFIG_FILE" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chmod $CONFIG_FILE" >> "$LOG_FILE"
    chown root:root "$CONFIG_FILE" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chown $CONFIG_FILE" >> "$LOG_FILE"
fi

# Function to turn site OFF
turn_site_off() {
    local site_dir="$1"
    local index_path="$site_dir/index.html"
    local off_path="$site_dir/site_off.html"
    local dummy_copy="$site_dir/dummy.html"

    echo "$(date): Checking OFF for $site_dir" >> "$LOG_FILE"
    if [ ! -f "$index_path" ]; then
        echo "$(date): Error: $index_path missing, cannot turn off" >> "$LOG_FILE"
        return 1
    fi
    # Check if index.html is already the dummy
    if [ -f "$index_path" ] && cmp -s "$index_path" "$DUMMY_TEMPLATE"; then
        echo "$(date): Skipped OFF for $site_dir: $index_path is already dummy" >> "$LOG_FILE"
        return 0
    fi
    # Backup index.html if not already backed up
    if [ ! -f "$off_path" ]; then
        if ! mv "$index_path" "$off_path" 2>>"$LOG_FILE"; then
            echo "$(date): Error: Failed to backup $index_path to $off_path" >> "$LOG_FILE"
            return 1
        fi
        echo "$(date): Backed up $index_path to $off_path" >> "$LOG_FILE"
    fi
    # Copy dummy page
    if ! cp "$DUMMY_TEMPLATE" "$index_path" 2>>"$LOG_FILE"; then
        echo "$(date): Error: Failed to copy $DUMMY_TEMPLATE to $index_path" >> "$LOG_FILE"
        return 1
    fi
    chmod 644 "$index_path" "$off_path" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chmod $index_path or $off_path" >> "$LOG_FILE"
    chown root:www-data "$index_path" "$off_path" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chown $index_path or $off_path" >> "$LOG_FILE"
    echo "$(date): Turned OFF $site_dir" >> "$LOG_FILE"
}

# Function to turn site ON
turn_site_on() {
    local site_dir="$1"
    local index_path="$site_dir/index.html"
    local off_path="$site_dir/site_off.html"
    local dummy_copy="$site_dir/dummy.html"

    echo "$(date): Checking ON for $site_dir" >> "$LOG_FILE"
    if [ ! -f "$off_path" ]; then
        echo "$(date): Skipped ON for $site_dir: $off_path missing" >> "$LOG_FILE"
        return 0
    fi
    # Move current index.html to dummy.html (preserve dummy if needed)
    if [ -f "$index_path" ] && ! cmp -s "$index_path" "$DUMMY_TEMPLATE"; then
        if ! mv "$index_path" "$dummy_copy" 2>>"$LOG_FILE"; then
            echo "$(date): Error: Failed to move $index_path to $dummy_copy" >> "$LOG_FILE"
            return 1
        fi
        echo "$(date): Moved $index_path to $dummy_copy" >> "$LOG_FILE"
    fi
    # Restore original index.html
    if ! mv "$off_path" "$index_path" 2>>"$LOG_FILE"; then
        echo "$(date): Error: Failed to restore $off_path to $index_path" >> "$LOG_FILE"
        return 1
    fi
    chmod 644 "$index_path" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chmod $index_path" >> "$LOG_FILE"
    chown root:www-data "$index_path" 2>>"$LOG_FILE" || echo "$(date): Error: Failed to chown $index_path" >> "$LOG_FILE"
    echo "$(date): Turned ON $site_dir" >> "$LOG_FILE"
}

# Read site.config and process sites
echo "$(date): Scanning /var/www/*/html" >> "$LOG_FILE"
for site_dir in /var/www/*/html; do
    if [ -d "$site_dir" ]; then
        domain=$(basename "$(dirname "$site_dir")")
        echo "$(date): Processing domain $domain" >> "$LOG_FILE"

        # Read status from site.config (default to 'on' if not found)
        status=$(grep "^$domain[[:space:]]*=[[:space:]]*\(on\|off\)$" "$CONFIG_FILE" | sed 's/.*=[[:space:]]*\(.*\)/\1/' || echo "on")
        echo "$(date): Status for $domain: $status" >> "$LOG_FILE"

        # Process based on status
        if [ "$status" = "off" ]; then
            turn_site_off "$site_dir"
        else
            turn_site_on "$site_dir"
        fi
    else
        echo "$(date): No site dirs found in /var/www/*/html" >> "$LOG_FILE"
    fi
done

echo "$(date): Toggle script completed" >> "$LOG_FILE"
