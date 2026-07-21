#!/bin/bash

set -e

# ---------- Helpers ----------
STEP=0
total_steps=6

next_step() {
  STEP=$((STEP+1))
  echo
  echo "=============================="
  echo " Step $STEP of $total_steps: $1"
  echo "=============================="
}

confirm_install() {
  read -rp "Install $1? [y/N]: " choice
  case "$choice" in
    y|Y ) return 0 ;;
    * ) return 1 ;;
  esac
}

# ---------- Step 1: Update System ----------
next_step "Updating system"
apt update && apt upgrade -y

# ---------- Step 2: Base Packages ----------
next_step "Installing base packages (auto)"

apt install -y \
  openjdk-17-jdk \
  python3 \
  python3-pip \
  nginx \
  certbot \
  python3-certbot-nginx \
  unzip \
  zip \
  screen \
  micro \
  glances \
  python3.12-venv \
  fail2ban \
  dnsutils

# ---------- Step 3: Optional Packages ----------
next_step "Optional package installation"

if confirm_install "mysql-server"; then
  echo "Installing mysql-server..."
  apt install -y mysql-server
  systemctl enable mysql
  systemctl start mysql
else
  echo "Skipping mysql-server"
fi

# ---------- Step 4: Enable Services ----------
next_step "Enabling & starting services"

systemctl enable nginx
systemctl start nginx

systemctl enable fail2ban
systemctl start fail2ban

# ---------- Step 5: Status Checks ----------
next_step "Service status checks"

systemctl status nginx --no-pager || true
systemctl status fail2ban --no-pager || true

# ---------- Step 6: Completion ----------
next_step "Setup complete"

echo "✔ System updated"
echo "✔ Core packages installed"
echo "✔ Optional packages handled"
echo "✔ Services enabled"
echo
echo "Reboot recommended."

