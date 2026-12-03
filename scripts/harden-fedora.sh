#!/bin/bash
# Hardening Fedora-хоста (слайды 7-8) + установка Docker. Запуск от root ВНУТРИ VM.
set -uo pipefail
[ "$EUID" -eq 0 ] || { echo "run as root"; exit 1; }
step() { echo; echo "=== $* ==="; }

step "1. Обновления + пакеты"
dnf -y upgrade || echo "WARN: upgrade не прошёл (возможно, бокс с EOL-версией Fedora) — продолжаю"
dnf -y install firewalld fail2ban audit aide policycoreutils rsync || echo "WARN: часть пакетов не поставилась"
if dnf --version 2>/dev/null | grep -qi dnf5; then
  dnf -y install dnf5-plugin-automatic; TIMER=dnf5-automatic.timer
else
  dnf -y install dnf-automatic; TIMER=dnf-automatic.timer
fi
mkdir -p /etc/dnf
printf '[commands]\nupgrade_type = security\napply_updates = yes\n' > /etc/dnf/automatic.conf
systemctl enable --now "$TIMER" || true

step "2. Отключение лишних сервисов"
for s in cups avahi-daemon bluetooth rpcbind nfs-server cockpit.socket; do
  systemctl disable --now "$s" 2>/dev/null && echo "disabled $s" || true
done

step "3. SSH (drop-in 00- выигрывает: первое значение директивы побеждает)"
cat > /etc/ssh/sshd_config.d/00-hardening.conf <<'CFG'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
MaxAuthTries 3
LoginGraceTime 20
X11Forwarding no
AllowAgentForwarding no
CFG
if sshd -t; then systemctl reload sshd; else echo "ERROR: sshd config invalid"; rm -f /etc/ssh/sshd_config.d/00-hardening.conf; fi

step "4. Firewalld: только ssh/http/https"
systemctl enable --now firewalld
for s in $(firewall-cmd --permanent --list-services); do
  case "$s" in ssh|http|https) ;; *) firewall-cmd --permanent --remove-service="$s" ;; esac
done
firewall-cmd --permanent --add-service=ssh --add-service=http --add-service=https
firewall-cmd --reload

step "5. SELinux enforcing"
setenforce 1 2>/dev/null || true
sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config

step "6. Fail2ban (SSH)"
cat > /etc/fail2ban/jail.d/sshd.local <<'CFG'
[sshd]
enabled = true
backend = systemd
maxretry = 4
bantime = 1h
findtime = 10m
CFG
systemctl enable --now fail2ban

step "7. sysctl, core dumps, парольная политика"
cat > /etc/sysctl.d/99-hardening.conf <<'CFG'
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.tcp_syncookies = 1
kernel.kptr_restrict = 2
kernel.dmesg_restrict = 1
fs.suid_dumpable = 0
CFG
sysctl --system >/dev/null
echo '* hard core 0' > /etc/security/limits.d/10-no-core.conf
sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS 90/;s/^PASS_MIN_LEN.*/PASS_MIN_LEN 12/' /etc/login.defs
printf 'minlen = 12\nminclass = 3\nretry = 3\n' >> /etc/security/pwquality.conf

step "8. auditd + AIDE (мониторинг и контроль целостности)"
cat > /etc/audit/rules.d/99-hardening.rules <<'CFG'
-w /etc/passwd -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/sudoers -p wa -k sudoers
-w /etc/ssh/sshd_config.d/ -p wa -k sshd
-w /var/run/docker.sock -p rw -k docker
CFG
augenrules --load || true
systemctl enable auditd 2>/dev/null; service auditd restart 2>/dev/null || systemctl restart auditd 2>/dev/null || true
if [ ! -f /var/lib/aide/aide.db.gz ]; then aide --init >/dev/null 2>&1 && mv -f /var/lib/aide/aide.db.new.gz /var/lib/aide/aide.db.gz; fi

step "9. Docker (+ hardened daemon.json)"
curl -fsSL https://download.docker.com/linux/fedora/docker-ce.repo -o /etc/yum.repos.d/docker-ce.repo
dnf -y install docker-ce docker-ce-cli containerd.io docker-compose-plugin
mkdir -p /etc/docker
cat > /etc/docker/daemon.json <<'CFG'
{"no-new-privileges": true, "live-restore": true,
 "log-driver": "json-file", "log-opts": {"max-size": "10m", "max-file": "3"}}
CFG
systemctl enable --now docker

echo; echo "Host hardened. Дальше: sudo ./host-audit.sh after"
