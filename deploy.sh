#!/bin/bash
# ============================================================
#  Auction System — Ubuntu/Debian VPS Initial Setup Script
#  Run this ONCE on a fresh server as root:
#    bash deploy.sh
# ============================================================

set -e

APP_DIR="/opt/auction-system"
LOG_DIR="/var/log/auction-system"
NGINX_CONF="/etc/nginx/sites-available/auction-system"

echo ""
echo "======================================"
echo "  Auction System — Server Setup"
echo "======================================"
echo ""

# ── 1. System update ─────────────────────────────────────────
echo "[1/8] Updating system packages..."
apt-get update -qq && apt-get upgrade -y -qq

# ── 2. Install Node.js 20 LTS ────────────────────────────────
echo "[2/8] Installing Node.js 20..."
curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
apt-get install -y -qq nodejs

echo "  Node: $(node -v)  |  npm: $(npm -v)"

# ── 3. Install PM2 & Nginx ───────────────────────────────────
echo "[3/8] Installing PM2 and Nginx..."
npm install -g pm2 --quiet
apt-get install -y -qq nginx

# ── 4. Install build tools (needed for better-sqlite3) ───────
echo "[4/8] Installing build tools..."
apt-get install -y -qq build-essential python3

# ── 5. Create app directory & log directory ──────────────────
echo "[5/8] Creating directories..."
mkdir -p "$APP_DIR"
mkdir -p "$LOG_DIR"
mkdir -p "$APP_DIR/server/uploads/images"
mkdir -p "$APP_DIR/server/uploads/imports"

# ── 6. Install Node dependencies on server ───────────────────
echo "[6/8] Installing Node.js dependencies..."
cd "$APP_DIR/server"
npm install --omit=dev

# ── 7. Configure Nginx ───────────────────────────────────────
echo "[7/8] Configuring Nginx..."

# Prompt for domain/IP
read -p "  Enter your domain name or server IP (e.g. auction.company.com or 123.45.67.89): " SERVER_NAME
SERVER_NAME=${SERVER_NAME:-localhost}

cat > "$NGINX_CONF" <<EOF
server {
    listen 80;
    server_name $SERVER_NAME;

    # Max upload size (for images)
    client_max_body_size 50M;

    location / {
        proxy_pass http://127.0.0.1:3001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_cache_bypass \$http_upgrade;
        proxy_read_timeout 300s;
    }
}
EOF

ln -sf "$NGINX_CONF" /etc/nginx/sites-enabled/auction-system
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl reload nginx

# ── 8. Start app with PM2 ────────────────────────────────────
echo "[8/8] Starting app with PM2..."
cd "$APP_DIR/server"
pm2 start ecosystem.config.js
pm2 save
pm2 startup systemd -u root --hp /root | tail -1 | bash

echo ""
echo "======================================"
echo "  Setup Complete!"
echo "======================================"
echo ""
echo "  App URL : http://$SERVER_NAME"
echo "  PM2 logs: pm2 logs auction-system"
echo "  PM2 status: pm2 status"
echo ""
echo "  Optional: Add SSL with Let's Encrypt:"
echo "  apt-get install -y certbot python3-certbot-nginx"
echo "  certbot --nginx -d $SERVER_NAME"
echo ""
