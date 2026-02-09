server {
    listen 80;
    server_name ${domains};
    root /var/www/html;
    index index.php;

    client_max_body_size 64M;

    # Docker DNS resolver - resolves service names at request time
    resolver 127.0.0.11 valid=10s ipv6=off;

    # Health check endpoint
    location /health {
        return 200 'healthy';
        add_header Content-Type text/plain;
    }

%{ if type == "wordpress" ~}
    # WordPress routing
    location / {
        try_files $uri $uri/ /index.php?$args;
    }
%{ else ~}
    # Laravel routing
    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }
%{ endif ~}

    # PHP-FPM handling
    location ~ \.php$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)$;
        # Use variable to delay DNS resolution to request time
        set $upstream shared-hosting_${name}:9000;
        fastcgi_pass $upstream;
        fastcgi_index index.php;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        include fastcgi_params;
        fastcgi_param PATH_INFO $fastcgi_path_info;
        fastcgi_read_timeout 300;
    }

    # Static file caching
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2|ttf|eot)$ {
        expires 1y;
        add_header Cache-Control "public, immutable";
    }

    # Deny access to sensitive files
    location ~ /\. {
        deny all;
    }
}
