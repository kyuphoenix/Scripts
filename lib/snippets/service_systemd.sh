# ---------- 6. 配置 Systemd 服务托管并启动 (Debian / Ubuntu) ----------
ui_step "5/6" "注册 Systemd 服务托管并启动..."
cat << 'SVC_EOF' > /etc/systemd/system/sing-box.service
[Unit]
Description=sing-box service
Documentation=https://sing-box.sagernet.org
After=network.target nss-lookup.target
StartLimitIntervalSec=0

[Service]
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW
ExecStart=/usr/local/bin/sing-box run -c /etc/sing-box/config.json
Restart=always
RestartSec=5s
LimitNOFILE=infinity

[Install]
WantedBy=multi-user.target
SVC_EOF

rm -f /etc/sing-box/.singbox_paused 2>/dev/null || true
systemctl daemon-reload
systemctl enable sing-box 2>/dev/null || true
systemctl restart sing-box 2>/dev/null || systemctl start sing-box 2>/dev/null || true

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
ui_success "sing-box Systemd 服务与双层保活已注册并启动"
