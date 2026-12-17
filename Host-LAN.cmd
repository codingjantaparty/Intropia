@echo off
cd /d "%~dp0"
set HOST=0.0.0.0
set PORT=3078
echo LAN game for trusted networks only. Close this window to stop.
node -e "for(const list of Object.values(require('os').networkInterfaces()))for(const a of list)if(a.family==='IPv4'&&!a.internal)console.log('Join at http://'+a.address+':3078')"
node server.js
pause
