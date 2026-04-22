user www-data;
worker_processes auto;
pid /run/nginx.pid;
include /etc/nginx/modules-enabled/*.conf;

# RTMP configuration
rtmp {
    server {
        listen 1935;
        chunk_size 4096;
        application live {
            live on;
            hls on;
            hls_path /var/www/html/hls;
            hls_fragment 1;
            hls_playlist_length 6;
            hls_continuous on;
            hls_cleanup on;
            hls_nested on;
            deny play all;
        }
    }
}

events {
    worker_connections 768;
}

http {
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    keepalive_timeout 65;
    types_hash_max_size 2048;

    # Gzip compression
    gzip on;
    gzip_types text/html text/plain application/vnd.apple.mpegurl;

    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    # Logging
    access_log /var/log/nginx/access.log;
    error_log /var/log/nginx/error.log;

    # Captive Portal Server
    server {
        listen 80 default_server;
        server_name _;

        # Redirect root to stream page
        location = / {
            return 301 /stream;
        }

        # Main streaming page
        location /stream {
            root /var/www/html;
            index stream.html;
            try_files $uri $uri/ =404;
            add_header Cache-Control public,max-age=300;
        }

        # HLS streaming files
        location /hls {
            types {
                application/vnd.apple.mpegurl m3u8;
                video/mp2t ts;
            }
            root /var/www/html;
            add_header Access-Control-Allow-Origin *;
            add_header Access-Control-Allow-Methods 'GET, POST, OPTIONS';
            add_header Access-Control-Allow-Headers 'DNT,User-Agent,X-Requested-With,If-Modified-Since,Cache-Control,Content-Type,Range';

            # Differentiated cache headers for m3u8 vs ts files
            if ($request_filename ~* \.m3u8$) {
                add_header Cache-Control public,max-age=2;
            }
            if ($request_filename ~* \.ts$) {
                add_header Cache-Control public,max-age=10;
            }
        }

        # Captive portal detection endpoints
        location /generate_204 { return 204; }
        location /gen_204 { return 204; }
        location /hotspot-detect.html { return 301 /stream; }
        location /connectivity-check.html { return 301 /stream; }
        location /check_network_status.txt { return 301 /stream; }
        location /ncsi.txt { return 301 /stream; }

        # Catch all other requests and redirect to stream
        location / {
            return 301 /stream;
        }
    }
}
