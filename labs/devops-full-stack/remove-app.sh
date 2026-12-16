set -eu
lab_id='__LAB_ID__'
lab_dir=/opt/devops-full-lab
lab_conf=/etc/nginx/conf.d/devops-full-lab.conf
lab_unit=/etc/systemd/system/devops-full-lab.service
if [ -e "$lab_dir" ]; then
  test ! -L "$lab_dir"
  test "$(readlink -f "$lab_dir")" = /opt/devops-full-lab
  test "$(cat "$lab_dir/.lab-id")" = "$lab_id"
  if [ -e "$lab_conf" ]; then
    test ! -L "$lab_conf"
    test "$(readlink -f "$lab_conf")" = /etc/nginx/conf.d/devops-full-lab.conf
    test "$(head -n 1 "$lab_conf")" = "# Managed temporary lab: $lab_id"
    rm -- "$lab_conf"
    nginx -t
    systemctl reload nginx
  fi
  if [ -e "$lab_unit" ]; then
    test ! -L "$lab_unit"
    test "$(readlink -f "$lab_unit")" = /etc/systemd/system/devops-full-lab.service
    test "$(head -n 1 "$lab_unit")" = "# Managed temporary lab: $lab_id"
    systemctl disable --now devops-full-lab.service
    rm -- "$lab_unit"
    systemctl daemon-reload
  fi
  if [ -e /var/lib/devops-full-lab ]; then
    test ! -L /var/lib/devops-full-lab
    test "$(readlink -f /var/lib/devops-full-lab)" = /var/lib/devops-full-lab
    rm -r -- /var/lib/devops-full-lab
  fi
  rm -r -- "$lab_dir"
  rm -f -- /var/log/nginx/devops-full-lab.access.log /var/log/nginx/devops-full-lab.error.log
fi
test ! -e /opt/devops-full-lab
test ! -e /var/lib/devops-full-lab
test ! -e /etc/nginx/conf.d/devops-full-lab.conf
test ! -e /etc/systemd/system/devops-full-lab.service
printf 'LAB_APP_REMOVED=YES\n'
systemctl is-active nginx
curl -I http://localhost:8080
