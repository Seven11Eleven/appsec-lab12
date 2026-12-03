#!/bin/bash
# Hardening Ubuntu/Debian-сервера (слайды 7-8). Запускать от root на ВАШЕЙ ВМ/сервере.
# ВНИМАНИЕ: сначала добавьте свой SSH-ключ, иначе после отключения паролей потеряете доступ!
set -euo pipefail
[ "$EUID" -eq 0 ] || { echo "run as root"; exit 1; }

# 1. Регулярные обновления
apt-get update && apt-get -y upgrade
apt-get -y install unattended-upgrades ufw fail2ban auditd aide
dpkg-reconfigure -f noninteractive unattended-upgrades

# 2. Отключить лишние сервисы
for s in cups avahi-daemon bluetooth rpcbind; do systemctl disable --now "$s" 2>/dev/null || true; done

# 3. SSH
cat > /etc/ssh/sshd_config.d/99-hardening.conf <<'CFG'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
MaxAuthTries 3
LoginGraceTime 20
X11Forwarding no
AllowAgentForwarding no
CFG
sshd -t && systemctl reload ssh

# 4. Firewall: всё запрещено по умолчанию (Zero Trust)
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

# 5. Fail2ban, sysctl, парольная политика
systemctl enable --now fail2ban
cat > /etc/sysctl.d/99-hardening.conf <<'CFG'
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.tcp_syncookies = 1
kernel.kptr_restrict = 2
kernel.dmesg_restrict = 1
fs.suid_dumpable = 0
CFG
sysctl --system >/dev/null
sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS 90/;s/^PASS_MIN_LEN.*/PASS_MIN_LEN 12/' /etc/login.defs

# 6. Аудит событий + контроль целостности файлов (FIM)
cat > /etc/audit/rules.d/hardening.rules <<'CFG'
-w /etc/passwd -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/sudoers -p wa -k sudoers
-w /etc/ssh/sshd_config -p wa -k sshd
CFG
augenrules --load || true
systemctl enable --now auditd
aideinit -y -f || true

# 7. Docker daemon
mkdir -p /etc/docker
cat > /etc/docker/daemon.json <<'CFG'
{"no-new-privileges": true, "live-restore": true,
 "log-driver": "json-file", "log-opts": {"max-size": "10m", "max-file": "3"}}
CFG
systemctl restart docker 2>/dev/null || true
echo "Host hardened."
