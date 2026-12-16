set -eu
umask 022
test "$(id -u)" -eq 0
command -v python3
command -v nginx
command -v curl
lab_id='__LAB_ID__'
lab_dir=/opt/devops-full-lab
lab_unit=/etc/systemd/system/devops-full-lab.service
lab_conf=/etc/nginx/conf.d/devops-full-lab.conf
if [ -e "$lab_dir" ]; then
  test ! -L "$lab_dir"
  test -f "$lab_dir/.lab-id"
  test "$(cat "$lab_dir/.lab-id")" = "$lab_id"
else
  test ! -e "$lab_unit"
  test ! -e "$lab_conf"
  test ! -e /var/log/nginx/devops-full-lab.access.log
  test ! -e /var/log/nginx/devops-full-lab.error.log
  python3 - <<'PORT_CHECK'
import socket
for address, port in [('127.0.0.1',9000), ('0.0.0.0',8090)]:
    with socket.socket() as s:
        s.bind((address,port))
PORT_CHECK
  mkdir "$lab_dir"
  printf '%s\n' "$lab_id" > "$lab_dir/.lab-id"
fi
test "$(readlink -f "$lab_dir")" = /opt/devops-full-lab
cat > "$lab_dir/app.py" <<'FULL_LAB_APP'
__APP_SOURCE__
FULL_LAB_APP
chmod 644 "$lab_dir/app.py"
python3 -m py_compile "$lab_dir/app.py"
cat > "$lab_unit" <<LAB_UNIT
# Managed temporary lab: $lab_id
[Unit]
Description=DevOps full lab task application
After=network.target
[Service]
Type=simple
User=www-data
Group=www-data
WorkingDirectory=/opt/devops-full-lab
ExecStart=/usr/bin/python3 /opt/devops-full-lab/app.py
Environment=PYTHONUNBUFFERED=1
Environment=LAB_ID=$lab_id
Environment=LAB_INSTANCE_ID=i-052f9a81e13933d66
Environment=DB_PATH=/var/lib/devops-full-lab/tasks.db
StateDirectory=devops-full-lab
StateDirectoryMode=0750
Restart=on-failure
RestartSec=2
NoNewPrivileges=true
PrivateTmp=true
ProtectHome=true
ProtectSystem=strict
[Install]
WantedBy=multi-user.target
LAB_UNIT
cat > "$lab_conf" <<'LAB_NGINX'
# Managed temporary lab: __LAB_ID__
server {
    listen 8090;
    listen [::]:8090;
    server_name _;
    access_log /var/log/nginx/devops-full-lab.access.log;
    error_log /var/log/nginx/devops-full-lab.error.log;
    location / {
        proxy_pass http://127.0.0.1:9000;
        proxy_set_header Host $host;
        proxy_set_header X-Request-ID $request_id;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_connect_timeout 2s;
        proxy_read_timeout 10s;
        add_header X-Lab-Proxy "nginx:8090" always;
    }
}
LAB_NGINX
nginx -t
systemctl daemon-reload
systemctl enable --now devops-full-lab.service
systemctl restart devops-full-lab.service
for lab_attempt in 1 2 3 4 5 6 7 8 9 10; do
  if curl -fsS http://127.0.0.1:9000/health; then break; fi
  sleep 1
done
curl -fsS http://127.0.0.1:9000/health
systemctl reload nginx
sleep 1
curl -fsS http://127.0.0.1:8090/health
systemctl is-active devops-full-lab.service
printf '\nAPP_DEPLOYED=YES\nBACKEND_PORT=9000\nNGINX_PORT=8090\n'
