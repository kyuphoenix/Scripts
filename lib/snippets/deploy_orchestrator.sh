# ---------- 自动化多协议节点部署向导编排器 ----------
ui_banner "sing-box 自动化多协议节点部署向导"

# 自动嗅探系统已有历史配置与证书
detect_existing

printf "${C_BOLD}📝 请选择部署协议与配置参数：${C_RESET}\n\n"

# 1. 协议选择
printf " ${C_BOLD}请选择要部署的节点协议：${C_RESET}\n"
printf "  ${C_CYAN}1)${C_RESET} Hysteria 2         ${C_GRAY}(推荐，超高速 UDP 代理)${C_RESET}\n"
printf "  ${C_CYAN}2)${C_RESET} TUIC v5            ${C_GRAY}(基于 QUIC 协议的高性能代理)${C_RESET}\n"
printf "  ${C_CYAN}3)${C_RESET} AnyTLS             ${C_GRAY}(抗 TLS-in-TLS 审查的高性能 TCP 代理)${C_RESET}\n"
printf "  ${C_CYAN}4)${C_RESET} VLESS Reality      ${C_GRAY}(偷自己证书 + Nginx 静态网页回落伪装)${C_RESET}\n"
printf "  ${C_CYAN}5)${C_RESET} Cloudflare Tunnel  ${C_GRAY}(VLESS+WS 临时/固定隧道，免域名证书)${C_RESET}\n"
printf "  ${C_CYAN}6)${C_RESET} 完全卸载与清除环境 ${C_GRAY}(停止并删除服务、配置、证书、卸载Nginx)${C_RESET}\n"
printf "  ${C_CYAN}0)${C_RESET} ⬅️  返回主菜单     ${C_GRAY}(返回最初的主引导面板)${C_RESET}\n"
SKIP_ACME=0
CF_TUNNEL_MODE=""
CF_TUNNEL_TOKEN=""
WS_PATH=""
while true; do
    printf " ${C_CYAN}?${C_RESET} 请输入选项 [0-6] ${C_GRAY}[默认: 1]${C_RESET}: "
    ui_read PROTO_CHOICE
    PROTO_CHOICE=$(echo "$PROTO_CHOICE" | tr -d '[:space:]')
    PROTO_CHOICE="${PROTO_CHOICE:-1}"
    if [ "$PROTO_CHOICE" = "1" ]; then
        PROTO_NAME="hy2"
        PROTO_TITLE="Hysteria 2"
        break
    elif [ "$PROTO_CHOICE" = "2" ]; then
        PROTO_NAME="tuic"
        PROTO_TITLE="TUIC v5"
        break
    elif [ "$PROTO_CHOICE" = "3" ]; then
        PROTO_NAME="anytls"
        PROTO_TITLE="AnyTLS"
        break
    elif [ "$PROTO_CHOICE" = "4" ]; then
        PROTO_NAME="vless_reality"
        PROTO_TITLE="VLESS + Reality"
        break
    elif [ "$PROTO_CHOICE" = "5" ]; then
        printf "\n ${C_BOLD}请选择 Cloudflare Tunnel 代理协议：${C_RESET}\n"
        printf "  ${C_CYAN}1)${C_RESET} VLESS + WS         ${C_GRAY}(基于 WebSocket 穿透，免公网端口与证书)${C_RESET}\n"
        while true; do
            printf " ${C_CYAN}?${C_RESET} 请输入选项 [1] ${C_GRAY}[默认: 1]${C_RESET}: "
            ui_read CF_PROTO_CHOICE
            CF_PROTO_CHOICE=$(echo "$CF_PROTO_CHOICE" | tr -d '[:space:]')
            CF_PROTO_CHOICE="${CF_PROTO_CHOICE:-1}"
            if [ "$CF_PROTO_CHOICE" = "1" ]; then
                PROTO_NAME="cf_tunnel_vless_ws"
                PROTO_TITLE="Cloudflare Tunnel (VLESS+WS)"
                SKIP_ACME=1
                break
            fi
            ui_warn "选项无效，请输入 1！"
        done

        printf "\n ${C_BOLD}请选择 Cloudflare Tunnel 隧道模式：${C_RESET}\n"
        printf "  ${C_CYAN}1)${C_RESET} 临时隧道 (Quick Tunnel)  ${C_GRAY}(免域名免Token，自动获取 trycloudflare 临时域名)${C_RESET}\n"
        printf "  ${C_CYAN}2)${C_RESET} 固定隧道 (Named Tunnel)  ${C_GRAY}(使用自有域名 + Cloudflare 启动 Token)${C_RESET}\n"
        while true; do
            printf " ${C_CYAN}?${C_RESET} 请输入选项 [1-2] ${C_GRAY}[默认: 1]${C_RESET}: "
            ui_read CF_MODE_CHOICE
            CF_MODE_CHOICE=$(echo "$CF_MODE_CHOICE" | tr -d '[:space:]')
            CF_MODE_CHOICE="${CF_MODE_CHOICE:-1}"
            if [ "$CF_MODE_CHOICE" = "1" ]; then
                CF_TUNNEL_MODE="quick"
                break
            elif [ "$CF_MODE_CHOICE" = "2" ]; then
                CF_TUNNEL_MODE="named"
                break
            fi
            ui_warn "选项无效，请输入 1 或 2！"
        done
        break
    elif [ "$PROTO_CHOICE" = "6" ]; then
        do_uninstall
        if [ -n "$SERVER_URL" ]; then
            printf "\n${C_CYAN}?${C_RESET} 按回车键返回主菜单，或输入 q 退出 [默认: 回车]: "
            ui_read RET_MENU
            RET_MENU=$(echo "$RET_MENU" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
            if [ "$RET_MENU" != "q" ]; then
                if [ "$ROOT_MENU_ACTIVE" = "1" ]; then
                    exit 0
                fi
                clear 2>/dev/null || true
                curl -fsSL "${SERVER_URL}/" | sh
                exit 0
            fi
        fi
        exit 0
    elif [ "$PROTO_CHOICE" = "0" ]; then
        if [ "$ROOT_MENU_ACTIVE" = "1" ]; then
            exit 0
        fi
        if [ -n "$SERVER_URL" ]; then
            ui_info "正在返回主引导菜单..."
            clear 2>/dev/null || true
            curl -fsSL "${SERVER_URL}/" | sh
        fi
        exit 0
    fi
    ui_warn "选项无效，请输入 0-6！"
done

# 2. 域名输入与已有证书复用判断
SKIP_CF_INPUT=0
USER_DOMAIN=""
if [ "$PROTO_NAME" = "cf_tunnel_vless_ws" ]; then
    SKIP_CF_INPUT=1
    SKIP_ACME=1
    if [ "$CF_TUNNEL_MODE" = "named" ]; then
        while true; do
            printf "\n ${C_CYAN}?${C_RESET} 请输入你在 Cloudflare 隧道中绑定的域名 ${C_GRAY}(例如: tunnel.example.com)${C_RESET}: "
            ui_read USER_DOMAIN
            USER_DOMAIN=$(echo "$USER_DOMAIN" | tr -d '[:space:]')
            if [ -n "$USER_DOMAIN" ]; then
                break
            fi
            ui_warn "域名不能为空，请重新输入！"
        done
        while true; do
            printf " ${C_CYAN}?${C_RESET} 请输入 cloudflared 启动 Token 或直接粘贴 CF 给出的完整安装命令:\n"
            printf "   ${C_GRAY}(例如: sudo cloudflared service install eyJ... 或仅 Token)${C_RESET}: "
            ui_read RAW_TOKEN_INPUT
            CF_TUNNEL_TOKEN=""

            # 1) 匹配 --token <token> 或 --token=<token>
            CF_TUNNEL_TOKEN=$(printf '%s' "$RAW_TOKEN_INPUT" | grep -oE '\-\-token[=[:space:]]+["'\'']?[A-Za-z0-9_+/=-]+' | head -n 1 | sed -E 's/^--token[=[:space:]]+["'\'']?//' || true)

            # 2) 匹配 service install <token>
            if [ -z "$CF_TUNNEL_TOKEN" ]; then
                CF_TUNNEL_TOKEN=$(printf '%s' "$RAW_TOKEN_INPUT" | grep -oE 'service[[:space:]]+install[[:space:]]+["'\'']?[A-Za-z0-9_+/=-]+' | head -n 1 | sed -E 's/^service[[:space:]]+install[[:space:]]+["'\'']?//' || true)
            fi

            # 3) 匹配 Cloudflare JWT/Base64 形态 Token (ey...)
            if [ -z "$CF_TUNNEL_TOKEN" ]; then
                CF_TUNNEL_TOKEN=$(printf '%s' "$RAW_TOKEN_INPUT" | grep -oE 'ey[A-Za-z0-9_+/=-]{20,}' | head -n 1 || true)
            fi

            # 4) 兜底：若用户直接输入了纯 Token（去除首尾空白与引号）
            if [ -z "$CF_TUNNEL_TOKEN" ]; then
                CLEANED=$(printf '%s' "$RAW_TOKEN_INPUT" | tr -d '[:space:]"'\''')
                case "$CLEANED" in
                    *[^A-Za-z0-9_+/=-]*) ;;
                    *) CF_TUNNEL_TOKEN="$CLEANED" ;;
                esac
            fi

            if [ -n "$CF_TUNNEL_TOKEN" ]; then
                TOK_LEN=$(printf '%s' "$CF_TUNNEL_TOKEN" | wc -c | tr -d '[:space:]')
                if [ "$TOK_LEN" -ge 16 ]; then
                    TOK_HEAD=$(printf '%s' "$CF_TUNNEL_TOKEN" | cut -c1-8)
                    TOK_TAIL=$(printf '%s' "$CF_TUNNEL_TOKEN" | awk '{print substr($0, length($0)-5)}')
                    ui_success "已成功解析 Token: ${TOK_HEAD}...${TOK_TAIL} (长度: ${TOK_LEN})"
                else
                    ui_success "已解析 Token (长度: ${TOK_LEN})"
                fi
                break
            fi
            ui_warn "未能解析出有效 Token，请重新粘贴 CF 启动命令或纯 Token！"
        done
    else
        USER_DOMAIN="trycloudflare (启动后自动获取)"
        ui_success "已选定临时隧道模式，将自动跳过域名与证书配置！"
    fi
elif [ "$HAS_VALID_CERT" -eq 1 ] && [ -n "$EXIST_DOMAIN" ]; then
    ui_success "检测到系统已存在有效域名证书: ${EXIST_DOMAIN} (有效期正常)"
    printf " ${C_CYAN}?${C_RESET} 是否直接复用该域名与证书？[Y/n] ${C_GRAY}[默认: Y]${C_RESET}: "
    ui_read REUSE_CERT
    REUSE_CERT=$(echo "$REUSE_CERT" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')
    if [ "$REUSE_CERT" != "n" ]; then
        USER_DOMAIN="$EXIST_DOMAIN"
        SKIP_CF_INPUT=1
        ui_success "已选定复用域名: ${USER_DOMAIN}，将自动跳过 Cloudflare 凭证配置！"
    fi
fi

if [ -z "$USER_DOMAIN" ]; then
    while true; do
        if [ -n "$EXIST_DOMAIN" ]; then
            printf "\n ${C_CYAN}?${C_RESET} 请输入你要绑定的域名 ${C_GRAY}[回车使用已有: %s]${C_RESET}: " "$EXIST_DOMAIN"
            ui_read USER_DOMAIN
            USER_DOMAIN=$(echo "$USER_DOMAIN" | tr -d '[:space:]')
            USER_DOMAIN="${USER_DOMAIN:-$EXIST_DOMAIN}"
        else
            printf "\n ${C_CYAN}?${C_RESET} 请输入你要绑定的域名 ${C_GRAY}(例如: node.example.com)${C_RESET}: "
            ui_read USER_DOMAIN
            USER_DOMAIN=$(echo "$USER_DOMAIN" | tr -d '[:space:]')
        fi
        if [ -n "$USER_DOMAIN" ]; then
            break
        fi
        ui_warn "域名不能为空，请重新输入！"
    done
fi

# 3. Cloudflare API 认证方式选择与输入 (若已复用有效证书则完全跳过此步骤)
if [ "$SKIP_CF_INPUT" -ne 1 ]; then
    printf "\n ${C_BOLD}请选择 Cloudflare API 认证方式：${C_RESET}\n"
    printf "  ${C_CYAN}1)${C_RESET} API Token ${C_GRAY}(推荐，仅需 DNS:Edit 权限)${C_RESET}\n"
    printf "  ${C_CYAN}2)${C_RESET} Global API Key ${C_GRAY}(全局 API 密钥，需配合 CF 账号邮箱)${C_RESET}\n"
    while true; do
        printf " ${C_CYAN}?${C_RESET} 请输入选项 [1-2] ${C_GRAY}[默认: 1]${C_RESET}: "
        ui_read CF_AUTH_TYPE
        CF_AUTH_TYPE=$(echo "$CF_AUTH_TYPE" | tr -d '[:space:]')
        CF_AUTH_TYPE="${CF_AUTH_TYPE:-1}"
        if [ "$CF_AUTH_TYPE" = "1" ] || [ "$CF_AUTH_TYPE" = "2" ]; then
            break
        fi
        ui_warn "选项无效，请输入 1 或 2！"
    done

    if [ "$CF_AUTH_TYPE" = "2" ]; then
        while true; do
            if [ -n "$SAVED_CF_EMAIL" ]; then
                printf " ${C_CYAN}?${C_RESET} 请输入 Cloudflare 账号邮箱 ${C_GRAY}[回车使用已保存: %s]${C_RESET}: " "$SAVED_CF_EMAIL"
                ui_read CF_Email
                CF_Email=$(echo "$CF_Email" | tr -d '[:space:]')
                CF_Email="${CF_Email:-$SAVED_CF_EMAIL}"
            else
                printf " ${C_CYAN}?${C_RESET} 请输入 Cloudflare 账号邮箱 (CF_Email): "
                ui_read CF_Email
                CF_Email=$(echo "$CF_Email" | tr -d '[:space:]')
            fi
            if [ -n "$CF_Email" ]; then
                break
            fi
            ui_warn "邮箱不能为空，请重新输入！"
        done

        while true; do
            if [ -n "$SAVED_CF_KEY" ]; then
                printf " ${C_CYAN}?${C_RESET} 请输入 Cloudflare Global API Key ${C_GRAY}[回车使用已保存凭证]${C_RESET}: "
                ui_read CF_Key
                CF_Key=$(echo "$CF_Key" | tr -d '[:space:]')
                CF_Key="${CF_Key:-$SAVED_CF_KEY}"
            else
                printf " ${C_CYAN}?${C_RESET} 请输入 Cloudflare Global API Key: "
                ui_read CF_Key
                CF_Key=$(echo "$CF_Key" | tr -d '[:space:]')
            fi
            if [ -n "$CF_Key" ]; then
                break
            fi
            ui_warn "Global API Key 不能为空，请重新输入！"
        done
        export CF_Email="$CF_Email"
        export CF_Key="$CF_Key"
    else
        while true; do
            if [ -n "$SAVED_CF_TOKEN" ]; then
                printf " ${C_CYAN}?${C_RESET} 请输入 Cloudflare API Token ${C_GRAY}[回车使用已保存凭证]${C_RESET}: "
                ui_read CF_Token
                CF_Token=$(echo "$CF_Token" | tr -d '[:space:]')
                CF_Token="${CF_Token:-$SAVED_CF_TOKEN}"
            else
                printf " ${C_CYAN}?${C_RESET} 请输入 Cloudflare API Token (CF_Token): "
                ui_read CF_Token
                CF_Token=$(echo "$CF_Token" | tr -d '[:space:]')
            fi
            if [ -n "$CF_Token" ]; then
                break
            fi
            ui_warn "API Token 不能为空，请重新输入！"
        done
        export CF_Token="$CF_Token"
    fi
fi

# 4. 端口输入与校验 (Cloudflare Tunnel 随机分配本地监听端口，其余允许手动指定)
if [ "$PROTO_NAME" = "cf_tunnel_vless_ws" ]; then
    RAND_NUM=$(od -An -N2 -tu2 /dev/urandom 2>/dev/null | tr -d '[:space:]' || true)
    if [ -n "$RAND_NUM" ]; then
        PORT=$(( (RAND_NUM % 40000) + 15000 ))
    else
        PORT=$(( ($(date +%s) % 40000) + 15000 ))
    fi
    WS_RAND=$(tr -dc 'a-z0-9' < /dev/urandom 2>/dev/null | head -c 8 || date +%s)
    WS_PATH="/ws-${WS_RAND}"
    ui_success "已自动分配本地随机监听端口: 127.0.0.1:${PORT} (WS 路径: ${WS_PATH})"
else
    if [ "$PROTO_NAME" = "anytls" ] || [ "$PROTO_NAME" = "vless_reality" ]; then
        DEF_PORT="${EXIST_PORT:-443}"
    else
        DEF_PORT="${EXIST_PORT:-20000}"
    fi

    while true; do
        printf " ${C_CYAN}?${C_RESET} 请输入监听端口 ${C_GRAY}[默认: %s]${C_RESET}: " "$DEF_PORT"
        ui_read INPUT_PORT
        INPUT_PORT=$(echo "$INPUT_PORT" | tr -d '[:space:]')
        PORT="${INPUT_PORT:-$DEF_PORT}"
        case "$PORT" in
            ''|*[!0-9]*)
                ui_warn "端口必须为纯数字，请重新输入！"
                continue
                ;;
            *)
                if [ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ]; then
                    break
                else
                    ui_warn "端口超出合法范围 (1-65535)，请重新输入！"
                    continue
                fi
                ;;
        esac
    done
fi

# 5. TUIC / VLESS 协议 UUID (优先复用已有 UUID)
if [ "$PROTO_NAME" = "tuic" ] || [ "$PROTO_NAME" = "vless_reality" ] || [ "$PROTO_NAME" = "cf_tunnel_vless_ws" ]; then
    if [ -n "$EXIST_UUID" ]; then
        GEN_UUID="$EXIST_UUID"
    else
        if [ -r /proc/sys/kernel/random/uuid ]; then
            GEN_UUID=$(cat /proc/sys/kernel/random/uuid 2>/dev/null)
        fi
        if [ -z "$GEN_UUID" ] && command -v uuidgen >/dev/null 2>&1; then
            GEN_UUID=$(uuidgen | tr 'A-Z' 'a-z')
        fi
        if [ -z "$GEN_UUID" ]; then
            GEN_UUID=$(od -x /dev/urandom 2>/dev/null | head -1 | awk '{OFS="-"; print $2$3,$4,$5,$6,$7$8$9}')
        fi
        if [ -z "$GEN_UUID" ]; then
            GEN_UUID="12345678-1234-1234-1234-123456789abc"
        fi
    fi

    printf " ${C_CYAN}?${C_RESET} 请输入用户 UUID ${C_GRAY}[回车使用: %s]${C_RESET}: " "$GEN_UUID"
    ui_read INPUT_UUID
    INPUT_UUID=$(echo "$INPUT_UUID" | tr -d '[:space:]')
    USER_UUID="${INPUT_UUID:-$GEN_UUID}"
fi

# 6. 连接密码输入 (仅 hy2, tuic, anytls 需要密码)
if [ "$PROTO_NAME" != "vless_reality" ] && [ "$PROTO_NAME" != "cf_tunnel_vless_ws" ]; then
    if [ -n "$EXIST_PASS" ]; then
        GEN_PASS="$EXIST_PASS"
    else
        GEN_PASS=$(tr -dc 'a-zA-Z0-9' < /dev/urandom 2>/dev/null | head -c 16 || echo "Pass$(date +%s)")
    fi
    printf " ${C_CYAN}?${C_RESET} 请输入连接密码 ${C_GRAY}[回车使用: %s]${C_RESET}: " "$GEN_PASS"
    ui_read INPUT_PASS
    INPUT_PASS=$(echo "$INPUT_PASS" | tr -d '[:space:]')
    PASSWORD="${INPUT_PASS:-$GEN_PASS}"
fi

# 7. 架构与操作系统检测
ARCH=$(uname -m)
case "$ARCH" in
    x86_64|amd64)   SB_ARCH="amd64" ;;
    aarch64|arm64)  SB_ARCH="arm64" ;;
    armv7l|armhf)   SB_ARCH="armv7" ;;
    *) ui_error "不支持的 CPU 架构: $ARCH"; exit 1 ;;
esac

if [ -f /etc/alpine-release ] || command -v apk >/dev/null 2>&1; then
    OS_TYPE="alpine"
    OS_DESC="Alpine Linux (musl + OpenRC)"
    SB_TARGET="musl"
    RELOAD_CMD="rc-service sing-box restart 2>/dev/null; rc-service nginx reload 2>/dev/null || true"
elif [ -f /etc/debian_version ] || grep -qi "debian\|ubuntu" /etc/os-release 2>/dev/null || command -v apt-get >/dev/null 2>&1; then
    OS_TYPE="debian"
    OS_DESC="Debian / Ubuntu (glibc + Systemd)"
    SB_TARGET="glibc"
    RELOAD_CMD="systemctl restart sing-box 2>/dev/null; systemctl reload nginx 2>/dev/null || true"
else
    ui_error "未能识别的 Linux 发行版，当前脚本仅支持 Alpine 和 Debian/Ubuntu 系统！"
    exit 1
fi

# 8. 确认面板展示
printf "\n${C_BOLD}${C_CYAN}------------------- 配置信息确认 -------------------${C_RESET}\n"
printf "  ${C_BOLD}节 点 协 议${C_RESET} : ${C_GREEN}%s${C_RESET}\n" "$PROTO_TITLE"
printf "  ${C_BOLD}检 测 系 统${C_RESET} : ${C_GREEN}%s${C_RESET}\n" "$OS_DESC"
printf "  ${C_BOLD}硬 件 架 构${C_RESET} : ${C_GREEN}%s (%s)${C_RESET}\n" "$ARCH" "$SB_ARCH"
printf "  ${C_BOLD}绑 定 域 名${C_RESET} : ${C_GREEN}%s${C_RESET}\n" "$USER_DOMAIN"
if [ "$PROTO_NAME" = "cf_tunnel_vless_ws" ]; then
    if [ "$CF_TUNNEL_MODE" = "named" ]; then
        printf "  ${C_BOLD}隧 道 模 式${C_RESET} : ${C_GREEN}固定隧道 (Named Tunnel, 使用 Token)${C_RESET}\n"
    else
        printf "  ${C_BOLD}隧 道 模 式${C_RESET} : ${C_GREEN}临时隧道 (Quick Tunnel, trycloudflare.com)${C_RESET}\n"
    fi
    printf "  ${C_BOLD}监 听 地 址${C_RESET} : ${C_GREEN}127.0.0.1:%s (随机本地端口)${C_RESET}\n" "$PORT"
    printf "  ${C_BOLD}WS 传输路径${C_RESET} : ${C_GREEN}%s${C_RESET}\n" "$WS_PATH"
    printf "  ${C_BOLD}用 户 UUID${C_RESET}  : ${C_GREEN}%s${C_RESET}\n" "$USER_UUID"
    printf "  ${C_BOLD}保 活 巡 检${C_RESET} : ${C_GREEN}crontab 每分钟检查 cloudflared 状态并自动拉起${C_RESET}\n"
else
    if [ "$SKIP_CF_INPUT" -eq 1 ]; then
        printf "  ${C_BOLD}CF 认证凭证${C_RESET} : ${C_GREEN}自动复用本地已有有效证书 (跳过 DNS 验证)${C_RESET}\n"
    elif [ "$CF_AUTH_TYPE" = "2" ]; then
        printf "  ${C_BOLD}CF 认证方式${C_RESET} : ${C_GREEN}Global API Key (${CF_Email})${C_RESET}\n"
    else
        printf "  ${C_BOLD}CF 认证方式${C_RESET} : ${C_GREEN}API Token${C_RESET}\n"
    fi
    printf "  ${C_BOLD}监 听 端 口${C_RESET} : ${C_GREEN}%s${C_RESET}\n" "$PORT"
    if [ "$PROTO_NAME" = "tuic" ] || [ "$PROTO_NAME" = "vless_reality" ]; then
        printf "  ${C_BOLD}用 户 UUID${C_RESET}  : ${C_GREEN}%s${C_RESET}\n" "$USER_UUID"
    fi
    if [ "$PROTO_NAME" != "vless_reality" ]; then
        printf "  ${C_BOLD}认 证 密 码${C_RESET} : ${C_GREEN}%s${C_RESET}\n" "$PASSWORD"
    else
        printf "  ${C_BOLD}回 落 伪 装${C_RESET} : ${C_GREEN}Nginx 本地挂载 margin 静态网站 (127.0.0.1:8443)${C_RESET}\n"
        printf "  ${C_BOLD}Reality 密钥${C_RESET}: ${C_GREEN}sing-box 自动生成/复用已持久化密钥对${C_RESET}\n"
    fi
fi
printf "${C_BOLD}${C_CYAN}----------------------------------------------------${C_RESET}\n"
printf "按 ${C_BOLD}[Enter]${C_RESET} 开始自动化部署，或按 ${C_BOLD}[Ctrl+C]${C_RESET} 取消退出..."
ui_read CONFIRM_CONTINUE || true

# 9. 执行系统依赖与服务环境准备
if [ "$OS_TYPE" = "alpine" ]; then
    ui_step "1/6" "安装最小核心系统依赖 (Alpine)..."
    apk update
    apk add --no-cache curl openssl ca-certificates cronie openrc
    [ -d /run/openrc ] || mkdir -p /run/openrc
    touch /run/openrc/softlevel 2>/dev/null || true
    CRON_SVC="cronie"
    if [ ! -f /etc/init.d/cronie ] && [ -f /etc/init.d/crond ]; then
        CRON_SVC="crond"
    fi
    rc-update add "$CRON_SVC" default 2>/dev/null || true
    rc-service "$CRON_SVC" restart 2>/dev/null || rc-service "$CRON_SVC" start 2>/dev/null || true
    ui_success "Alpine 核心系统依赖与定时服务就绪"
else
    ui_step "1/6" "安装最小核心系统依赖 (Debian / Ubuntu)..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y --no-install-recommends curl openssl ca-certificates cron systemd tar procps
    systemctl enable cron 2>/dev/null || systemctl enable crond 2>/dev/null || true
    systemctl restart cron 2>/dev/null || systemctl restart crond 2>/dev/null || systemctl start cron 2>/dev/null || true
    ui_success "Debian/Ubuntu 核心系统依赖与定时服务就绪"
fi
