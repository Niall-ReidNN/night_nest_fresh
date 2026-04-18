#!/bin/bash

# ========================================
# Night Nest Automated Deployment Script
# ========================================
# For security, store FTP credentials in ~/.night_nest_deploy
# Create this file with these lines:
#   FTP_HOST=ftp.thenightnest.co.uk
#   FTP_USER=your_ftp_username
#   FTP_PASS=your_ftp_password
#   FTP_PATH=/
#
# Then: chmod 600 ~/.night_nest_deploy

CREDS_FILE="$HOME/.night_nest_deploy"

if [ ! -f "$CREDS_FILE" ]; then
    echo "❌ Credentials file not found: $CREDS_FILE"
    echo ""
    echo "Create it with your FTP details:"
    echo "  nano ~/.night_nest_deploy"
    echo ""
    echo "Add these lines:"
    echo "  FTP_HOST=ftp.thenightnest.co.uk"
    echo "  FTP_USER=your_ionos_ftp_username"
    echo "  FTP_PASS=your_ionos_ftp_password"
    echo "  FTP_PATH=/"
    echo ""
    echo "Then run: chmod 600 ~/.night_nest_deploy"
    exit 1
fi

source "$CREDS_FILE"

# ========================================

set -e  # Exit on error

echo "🔨 Building Flutter web app..."
cd "$(dirname "$0")"
flutter build web

echo ""
echo "📤 Uploading files to $FTP_HOST..."

# Install sshpass if not available
if ! command -v sshpass &> /dev/null; then
  echo "Installing sshpass for SSH authentication..."
  brew install sshpass
fi

# Create SSH config to avoid host key verification prompts
mkdir -p ~/.ssh
cat >> ~/.ssh/config << EOF 2>/dev/null
Host $FTP_HOST
  StrictHostKeyChecking no
  UserKnownHostsFile=/dev/null
  LogLevel=ERROR
EOF

# Use rsync over SSH with sshpass for password authentication
sshpass -p "$FTP_PASS" rsync -avz --delete \
  -e "ssh -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR" \
  build/web/ \
  $FTP_USER@$FTP_HOST:$FTP_PATH

if [ $? -eq 0 ]; then
  echo ""
  echo "✅ Deployment complete!"
  echo "🌐 Your app should be live at: https://thenightnest.co.uk"
else
  echo ""
  echo "❌ Upload failed! Check your credentials and try again."
  exit 1
fi

echo ""
echo "✅ Deployment complete!"
echo "🌐 Your app should be live at: https://thenightnest.co.uk"
