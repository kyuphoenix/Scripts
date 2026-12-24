# ---------- 6. 配置 OpenRC 服务托管并启动 (Alpine) ----------
ui_step "5/6" "注册 OpenRC 服务托管并启动..."
cat << 'SVC_EOF' > /etc/init.d/sing-box
#!/sbin/openrc-run

name="sing-box"
description="sing-box Service"
command="/usr/local/bin/sing-box"
command_args="run -c /etc/sing-box/config.json"
supervisor="supervise-daemon"
respawn_delay=5
respawn_max=0
pidfile="/run/${RC_SVCNAME}.pid"
output_log="/var/log/sing-box.log"
error_log="/var/log/sing-box.err"

depend() {
    need net
    after firewall
}
SVC_EOF

chmod +x /etc/init.d/sing-box
rm -f /etc/sing-box/.singbox_paused 2>/dev/null || true
rc-update add sing-box default 2>/dev/null || true
rc-service sing-box restart 2>/dev/null || rc-service sing-box start 2>/dev/null || true

# 配置 sing-box 每分钟兜底保活巡检 (cron)
cat << 'WD_EOF' > /etc/sing-box/sb_watchdog.sh
#!/bin/sh
if [ -f /etc/sing-box/.singbox_paused ]; then
    exit 0
fi
if ! pgrep -x sing-box >/dev/null 2>&1; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') [watchdog] sing-box 未运行，正在尝试自动拉起..." >> /var/log/sb_watchdog.log
    if command -v systemctl >/dev/null 2>&1 && [ -f /etc/systemd/system/sing-box.service ]; then
        systemctl restart sing-box 2>/dev/null || systemctl start sing-box 2>/dev/null || true
    elif command -v rc-service >/dev/null 2>&1 && [ -f /etc/init.d/sing-box ]; then
        rc-service sing-box restart 2>/dev/null || rc-service sing-box start 2>/dev/null || true
    fi
fi
WD_EOF
chmod +x /etc/sing-box/sb_watchdog.sh
if command -v crontab >/dev/null 2>&1; then
    (crontab -l 2>/dev/null | grep -v "sb_watchdog.sh" || true; echo "* * * * * /etc/sing-box/sb_watchdog.sh >/dev/null 2>&1") | crontab - 2>/dev/null || true
fi

ui_success "sing-box OpenRC 服务与双层保活已注册并启动"
