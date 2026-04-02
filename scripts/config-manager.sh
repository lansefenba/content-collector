#!/bin/bash
# 配置管理器 - Content Collector
# 复用 source-curator 的配置管理逻辑

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_NAME="content-collector"
LOCAL_CONFIG_DIR="${HOME}/.config/content-collector"
LOCAL_CONFIG_FILE="${LOCAL_CONFIG_DIR}/config.yml"
CACHE_TTL_DAYS=7

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 获取配置
cmd_get() {
    if [ -f "$LOCAL_CONFIG_FILE" ]; then
        # 检查缓存年龄
        if [ "$(uname)" = "Darwin" ]; then
            file_mtime=$(stat -f %m "$LOCAL_CONFIG_FILE")
        else
            file_mtime=$(stat -c %Y "$LOCAL_CONFIG_FILE")
        fi
        current_time=$(date +%s)
        age_days=$(( (current_time - file_mtime) / 86400 ))
        
        if [ $age_days -lt $CACHE_TTL_DAYS ]; then
            cat "$LOCAL_CONFIG_FILE"
            return 0
        fi
    fi
    
    log_error "未找到配置，请先运行 init-bitable.sh"
    return 1
}

# 保存配置
cmd_set() {
    config_data="$1"
    mkdir -p "$LOCAL_CONFIG_DIR"
    echo "$config_data" > "$LOCAL_CONFIG_FILE"
    chmod 600 "$LOCAL_CONFIG_FILE"
    log_info "配置已保存"
}

# 显示配置
cmd_show() {
    if [ -f "$LOCAL_CONFIG_FILE" ]; then
        cat "$LOCAL_CONFIG_FILE" | jq '.' 2>/dev/null || cat "$LOCAL_CONFIG_FILE"
    else
        log_error "未找到配置"
        exit 1
    fi
}

# 清除缓存
cmd_clear() {
    if [ -f "$LOCAL_CONFIG_FILE" ]; then
        rm "$LOCAL_CONFIG_FILE"
        log_info "本地配置已清除"
    fi
}

# 获取 source-curator 配置（用于协作）
cmd_get_source_curator() {
    # 尝试自动发现 source-curator 配置
    if [ -f "${HOME}/.config/source-curator/config.yml" ]; then
        cat "${HOME}/.config/source-curator/config.yml"
        return 0
    fi
    
    log_error "未找到 source-curator 配置"
    log_info "请先初始化 source-curator"
    return 1
}

# 使用说明
usage() {
    cat <<EOF
配置管理器 - Content Collector

用法: $0 <command> [options]

命令:
    get                    获取本技能配置
    set <json>            保存配置
    show                  显示配置
    clear                 清除本地配置
    get-source-curator    获取 source-curator 配置（用于协作）

示例:
    $0 get
    $0 show
    $0 get-source-curator
EOF
}

case "${1:-}" in
    get)
        cmd_get
        ;;
    set)
        cmd_set "${2:-}"
        ;;
    show)
        cmd_show
        ;;
    clear)
        cmd_clear
        ;;
    get-source-curator)
        cmd_get_source_curator
        ;;
    *)
        usage
        exit 1
        ;;
esac
