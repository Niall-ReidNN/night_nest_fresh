# Night Nest - Automated Deployment Guide

## Quick Setup (5 minutes)

### Step 1: Get Your FTP Credentials
Contact your hosting provider or check your account:
- **FTP Host**: Usually `ftp.thenightnest.co.uk` or just `thenightnest.co.uk`
- **FTP Username**: Your hosting account username
- **FTP Password**: Your hosting account password
- **Remote Path**: Usually `/public_html` or `/` (ask your host if unsure)

### Step 2: Update the Deploy Script
Edit `deploy.sh` and fill in your credentials:

```bash
FTP_HOST="ftp.thenightnest.co.uk"
FTP_USER="your_username"
FTP_PASS="your_password"
FTP_PATH="/public_html"
```

### Step 3: Make Script Executable
```bash
chmod +x deploy.sh
```

### Step 4: Deploy
```bash
./deploy.sh
```

The script will:
1. Build the Flutter web app
2. Upload all files to your server
3. Delete old files not in the new build

---

## Troubleshooting

### "lftp: command not found"
Install lftp:
```bash
brew install lftp
```

### "Permission denied" on FTP
- Verify username and password are correct
- Check that FTP path exists on your server
- Some hosts require SFTP instead (ask your provider)

### Files not uploading
- Make sure you have FTP access enabled on your hosting account
- Check file permissions on the remote server
- Try uploading via FileZilla first to test the connection

---

## One-Time Setup for Automatic Deployments (Optional)

### Daily Auto-Deploy with Cron
Add to your crontab to deploy every day at 2 AM:

```bash
crontab -e
```

Add this line:
```
0 2 * * * cd /Users/niall/night_nest_fresh && ./deploy.sh >> deploy.log 2>&1
```

Save and close the editor.

---

## Firebase Hosting Alternative

If you prefer cloud hosting (recommended):
- Your app is already deployed to: https://night-nest-new.web.app
- To use your custom domain, update DNS settings in Firebase Console
- This requires no manual FTP uploads

---

## Manual FTP Upload (FileZilla)

If you prefer manual uploads:
1. Open FileZilla
2. Connect with your FTP credentials
3. Navigate to `/Users/niall/night_nest_fresh/build/web` on your Mac
4. Drag all files to the remote server
5. Overwrite existing files when prompted
