#!/bin/bash

################################################################################
#                                                                              #
#                   🎬 RTMP HLS Streaming Server Auto Installer                #
#                                                                              #
#  Description: Automated installation script for Nginx RTMP HLS streaming    #
#  Author: Your Name                                                           #
#  Version: 1.0                                                                #
#  GitHub: https://github.com/yourusername/rtmp-hls-server                     #
#                                                                              #
################################################################################

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

# Function to print banner
print_banner() {
    clear
    echo -e "${BLUE}"
    echo "═══════════════════════════════════════════════════════════════"
    echo "          🎬 RTMP HLS Streaming Server Installer"
    echo "═══════════════════════════════════════════════════════════════"
    echo -e "${NC}"
}

# Check if running as root
check_root() {
    if [[ $EUID -ne 0 ]]; then
        print_error "This script must be run as root"
        exit 1
    fi
}

# Detect system
detect_system() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$NAME
        VER=$VERSION_ID
    else
        print_error "Cannot detect operating system"
        exit 1
    fi
    
    print_info "Detected OS: $OS $VER"
}

# Update system
update_system() {
    print_info "Updating system packages..."
    apt update -qq && apt upgrade -y -qq
    print_success "System updated"
}

# Install dependencies
install_dependencies() {
    print_info "Installing Nginx with RTMP module..."
    apt install -y nginx libnginx-mod-rtmp ffmpeg > /dev/null 2>&1
    if [ $? -eq 0 ]; then
        print_success "Dependencies installed"
    else
        print_error "Failed to install dependencies"
        exit 1
    fi
}

# Create directories
create_directories() {
    print_info "Creating stream directories..."
    mkdir -p /var/www/html/stream
    chmod 777 /var/www/html/stream
    chown -R www-data:www-data /var/www/html/stream
    print_success "Directories created"
}

# Configure Nginx
configure_nginx() {
    print_info "Configuring Nginx..."
    
    cat > /etc/nginx/nginx.conf << 'NGINXCONF'
user www-data;
worker_processes auto;
pid /run/nginx.pid;
include /etc/nginx/modules-enabled/*.conf;

events {
    worker_connections 1024;
}

rtmp {
    server {
        listen 1935;
        chunk_size 4096;
        allow publish all;

        application live {
            live on;
            record off;
            
            exec ffmpeg -i rtmp://localhost/live/$name -async 1 -vsync -1
                -c:v libx264 -c:a aac -b:v 768k -b:a 96k -vf "scale=720:trunc(ow/a/2)*2" -tune zerolatency -preset veryfast -crf 23 -f flv rtmp://localhost/hls/${name}_720
                -c:v libx264 -c:a aac -b:v 1024k -b:a 128k -vf "scale=480:trunc(ow/a/2)*2" -tune zerolatency -preset veryfast -crf 23 -f flv rtmp://localhost/hls/${name}_480
                -c copy -f flv rtmp://localhost/hls/${name}_src;
        }

        application hls {
            live on;
            hls on;
            hls_path /var/www/html/stream;
            hls_fragment 3;
            hls_playlist_length 60;
            hls_cleanup on;
            hls_continuous on;
            
            hls_variant _720 BANDWIDTH=768000;
            hls_variant _480 BANDWIDTH=1024000;
            hls_variant _src BANDWIDTH=4000000;
        }
    }
}

http {
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    keepalive_timeout 65;
    types_hash_max_size 2048;

    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    access_log /var/log/nginx/access.log;
    error_log /var/log/nginx/error.log;

    gzip on;

    server {
        listen 80;
        server_name _;

        root /var/www/html;
        index index.html;

        location /stream {
            types {
                application/vnd.apple.mpegurl m3u8;
                video/mp2t ts;
            }
            
            add_header Cache-Control no-cache always;
            add_header Access-Control-Allow-Origin * always;
        }

        location / {
            add_header Access-Control-Allow-Origin * always;
        }

        location /stat {
            rtmp_stat all;
            rtmp_stat_stylesheet stat.xsl;
        }
    }
}
NGINXCONF

    print_success "Nginx configured"
}

# Create HTML player
create_player() {
    print_info "Creating video player..."
    
    # Get server IP
    SERVER_IP=$(hostname -I | awk '{print $1}')
    
    cat > /var/www/html/index.html << HTMLEOF
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>البث المباشر - Live Streaming</title>
<link href="https://vjs.zencdn.net/8.10.0/video-js.css" rel="stylesheet">
<style>
*{margin:0;padding:0;box-sizing:border-box}
body{font-family:'Segoe UI',sans-serif;background:linear-gradient(135deg,#667eea 0%,#764ba2 100%);min-height:100vh;padding:20px}
.container{max-width:1400px;margin:0 auto;background:white;border-radius:20px;overflow:hidden;box-shadow:0 20px 60px rgba(0,0,0,0.3)}
.header{background:linear-gradient(135deg,#667eea 0%,#764ba2 100%);padding:30px;text-align:center;color:white}
.header h1{font-size:2.5em;margin-bottom:10px}
.live-badge{display:inline-flex;align-items:center;background:#ff4444;padding:10px 20px;border-radius:25px;margin-top:15px;font-weight:bold;animation:pulse 2s infinite}
@keyframes pulse{0%,100%{box-shadow:0 0 0 0 rgba(255,68,68,0.7)}50%{box-shadow:0 0 0 10px rgba(255,68,68,0)}}
.video-section{padding:30px;background:#000}
.video-wrapper{border-radius:15px;overflow:hidden}
video{width:100%;height:auto;display:block}
.info{padding:30px;background:#f8f9fa}
.info h2{color:#667eea;margin-bottom:20px;text-align:center}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:20px}
.stat-card{background:white;padding:25px;border-radius:15px;text-align:center;box-shadow:0 5px 15px rgba(0,0,0,0.1);border-top:4px solid #667eea}
.stat-value{font-size:2em;color:#667eea;font-weight:bold;margin:10px 0}
.stat-label{color:#666;font-size:1.1em}
footer{padding:20px;text-align:center;background:#667eea;color:white}
</style>
</head>
<body>
<div class="container">
<div class="header">
<h1>🎬 البث المباشر</h1>
<p>مشغل احترافي بتقنية HLS</p>
<div class="live-badge">● مباشر الآن</div>
</div>
<div class="video-section">
<div class="video-wrapper">
<video id="player" class="video-js vjs-default-skin" controls></video>
</div>
</div>
<div class="info">
<h2>📊 معلومات البث</h2>
<div class="stats">
<div class="stat-card">
<div class="stat-value" id="status">🟢</div>
<div class="stat-label">الحالة</div>
</div>
<div class="stat-card">
<div class="stat-value" id="quality">Auto</div>
<div class="stat-label">الجودة</div>
</div>
<div class="stat-card">
<div class="stat-value">3</div>
<div class="stat-label">جودات متاحة</div>
</div>
</div>
</div>
<footer>
🚀 <strong>سيرفر RTMP/HLS</strong> • Nginx + FFmpeg • جودات متعددة
</footer>
</div>
<script src="https://vjs.zencdn.net/8.10.0/video.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/videojs-contrib-quality-levels@2/dist/videojs-contrib-quality-levels.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/videojs-hls-quality-selector@1/dist/videojs-hls-quality-selector.min.js"></script>
<script>
var player=videojs('player',{fluid:true,aspectRatio:'16:9',autoplay:true,controls:true,liveui:true});
player.src({src:'http://${SERVER_IP}/stream/test.m3u8',type:'application/x-mpegURL'});
player.qualityLevels();
player.hlsQualitySelector({displayCurrentQuality:true});
player.on('loadedmetadata',function(){document.getElementById('status').textContent='🟢'});
player.on('error',function(){document.getElementById('status').textContent='🔴'});
player.play();
</script>
</body>
</html>
HTMLEOF

    print_success "Video player created"
}

# Test and restart Nginx
restart_nginx() {
    print_info "Testing Nginx configuration..."
    nginx -t > /dev/null 2>&1
    if [ $? -eq 0 ]; then
        print_success "Nginx configuration is valid"
        systemctl restart nginx
        systemctl enable nginx > /dev/null 2>&1
        print_success "Nginx restarted and enabled"
    else
        print_error "Nginx configuration test failed"
        nginx -t
        exit 1
    fi
}

# Configure firewall
configure_firewall() {
    print_info "Configuring firewall..."
    if command -v ufw &> /dev/null; then
        ufw allow 80/tcp > /dev/null 2>&1
        ufw allow 1935/tcp > /dev/null 2>&1
        print_success "Firewall configured"
    else
        print_warning "UFW not found, skipping firewall configuration"
    fi
}

# Print completion message
print_completion() {
    SERVER_IP=$(hostname -I | awk '{print $1}')
    
    echo ""
    echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}              ✓ Installation Complete! ✓${NC}"
    echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
    echo ""
    echo -e "${BLUE}📡 RTMP Server:${NC}"
    echo -e "   rtmp://${SERVER_IP}/live"
    echo ""
    echo -e "${BLUE}🌐 Web Player:${NC}"
    echo -e "   http://${SERVER_IP}/index.html"
    echo ""
    echo -e "${BLUE}📊 Statistics:${NC}"
    echo -e "   http://${SERVER_IP}/stat"
    echo ""
    echo -e "${BLUE}🎥 OBS Settings:${NC}"
    echo -e "   Server: rtmp://${SERVER_IP}/live"
    echo -e "   Stream Key: test"
    echo ""
    echo -e "${BLUE}📺 Stream URL:${NC}"
    echo -e "   http://${SERVER_IP}/stream/test.m3u8"
    echo ""
    echo -e "${YELLOW}⚡ Available Qualities:${NC}"
    echo -e "   • Auto (Adaptive)"
    echo -e "   • 720p (HD)"
    echo -e "   • 480p (SD)"
    echo -e "   • Source (Original)"
    echo ""
    echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
    echo ""
}

# Main installation function
main() {
    print_banner
    
    check_root
    detect_system
    
    echo ""
    print_info "Starting installation..."
    echo ""
    
    update_system
    install_dependencies
    create_directories
    configure_nginx
    create_player
    restart_nginx
    configure_firewall
    
    echo ""
    print_completion
}

# Run main function
main
