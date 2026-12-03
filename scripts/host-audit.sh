#!/bin/bash
# Снимок состояния хоста. Запуск: sudo ./host-audit.sh before|after  ->  /var/tmp/audit-<метка>.txt
set -u
L="${1:?usage: host-audit.sh before|after}"; OUT="/var/tmp/audit-$L.txt"
command -v lynis >/dev/null || dnf -y install lynis >/dev/null 2>&1 || true
{
echo "### $(date -Is)  host=$(hostname)  $(grep PRETTY_NAME /etc/os-release)"
echo "## SELinux:           $(getenforce 2>&1)"
echo "## SSH (effective):"; sshd -T 2>/dev/null | grep -E '^(permitrootlogin|passwordauthentication|maxauthtries|x11forwarding|logingracetime|allowagentforwarding) ' | sed 's/^/   /'
echo "## Firewall:          $(systemctl is-active firewalld 2>&1)"
firewall-cmd --list-all 2>/dev/null | grep -E '^\s+(services|ports):' | sed 's/^ */   /'
echo "## Listening ports:"; ss -tulpnH 2>/dev/null | awk '{print "   "$1, $5}' | sort
echo "## fail2ban:          $(systemctl is-active fail2ban 2>&1)"
echo "## auditd:            $(systemctl is-active auditd 2>&1), rules loaded: $(auditctl -l 2>/dev/null | grep -vc 'No rules')"
echo "## auto-updates:      $(systemctl is-enabled dnf-automatic.timer 2>/dev/null || systemctl is-enabled dnf5-automatic.timer 2>/dev/null || echo disabled)"
echo "## AIDE database:     $( [ -f /var/lib/aide/aide.db.gz ] && echo present || echo absent )"
echo "## Running services:  $(systemctl list-units --type=service --state=running --no-legend | wc -l)"
echo "## sysctl:"; for k in net.ipv4.conf.all.rp_filter net.ipv4.conf.all.accept_redirects net.ipv4.tcp_syncookies kernel.kptr_restrict kernel.dmesg_restrict fs.suid_dumpable; do echo "   $k = $(sysctl -n $k 2>&1)"; done
echo "## pwquality minlen:  $(grep -E '^\s*minlen' /etc/security/pwquality.conf 2>/dev/null || echo default)"
echo "## Lynis:"; if command -v lynis >/dev/null; then lynis audit system --quick --no-colors 2>/dev/null | grep -E 'Hardening index' | sed 's/^ */   /'; else echo "   lynis not installed"; fi
} > "$OUT" 2>&1
cat "$OUT"
echo; echo "Сохранено: $OUT"
