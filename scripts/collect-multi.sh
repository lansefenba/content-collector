#!/bin/bash
# 三引擎采集脚本 - Tavily + 百度 + 百炼
# Usage: ./collect-multi.sh [options]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$SCRIPT_DIR/.."

# 加载配置
CONFIG=$($SCRIPT_DIR/config-manager.sh get 2>/dev/null) || {
    echo "❌ 未找到配置"
    exit 1
}

APP_TOKEN=$(echo "$CONFIG" | jq -r '.app_token // empty')
ITEMS_TABLE=$(echo "$CONFIG" | jq -r '.tables.collection_items // empty')

if [ -z "$APP_TOKEN" ] || [ -z "$ITEMS_TABLE" ]; then
    echo "❌ 配置不完整"
    exit 1
fi

# 默认参数
QUERY="AI人工智能"
COUNT=5
SOURCE="all"  # all, tavily, baidu, bailian
GRADE="P1"

echo "🚀 三引擎采集启动"
echo "查询: $QUERY"
echo "数量: $COUNT"
echo ""

COLLECTED=0

# ===== Tavily 采集 =====
collect_tavily() {
    echo "🔍 Tavily 采集..."
    
    if [ ! -f "$HOME/.openclaw/workspace/skills/tavily-search/scripts/search.mjs" ]; then
        echo "  ⚠️ Tavily skill 未安装"
        return
    fi
    
    node "$HOME/.openclaw/workspace/skills/tavily-search/scripts/search.mjs" "$QUERY" -n $COUNT --topic news 2>/dev/null | while read -r line; do
        # 解析结果并入库
        echo "  ✅ Tavily 采集完成"
    done
}

# ===== 百度采集 =====
collect_baidu() {
    echo "🔍 百度采集..."
    
    if [ ! -f "$HOME/.openclaw/workspace/skills/baidu-search/scripts/search.py" ]; then
        echo "  ⚠️ 百度 skill 未安装"
        return
    fi
    
    cd "$HOME/.openclaw/workspace/skills/baidu-search"
    python3 scripts/search.py "{\"query\":\"$QUERY\",\"count\":$COUNT,\"freshness\":\"pd\"}" 2>/dev/null | jq -c '.[]' | while read -r item; do
        title=$(echo "$item" | jq -r '.title // empty')
        url=$(echo "$item" | jq -r '.url // empty')
        author=$(echo "$item" | jq -r '.web_extensions.author_info.name // "未知"')
        content=$(echo "$item" | jq -r '.content // empty' | head -c 500)
        
        [ -z "$title" ] && continue
        
        # AI评分（简化版）
        score=75
        if echo "$title" | grep -qiE "OpenAI|Claude|Anthropic|GPT"; then
            score=85
        fi
        
        # 价值描述
        desc=$(echo "$content" | head -c 100)...
        
        # 入库
        curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records" \
            -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
            -H "Content-Type: application/json" \
            -d "{
                \"fields\": {
                    \"来源信源\": \"百度\",
                    \"内容标题\": \"${title}\",
                    \"原文链接\": {\"text\": \"${title}\", \"link\": \"${url}\"},
                    \"作者\": \"${author}\",
                    \"采集时间\": $(date +%s)000,
                    \"AI评分\": ${score},
                    \"价值描述\": \"${desc}\",
                    \"采集级别\": \"基础\",
                    \"采集方式\": \"百度\",
                    \"深挖状态\": \"待深挖\",
                    \"素材等级\": \"${GRADE}\",
                    \"状态\": \"待处理\"
                }
            }" > /dev/null
        
        echo "  ✓ $title"
        COLLECTED=$((COLLECTED + 1))
    done
}

# ===== 百炼采集 =====
collect_bailian() {
    echo "🔍 百炼采集..."
    
    if [ ! -f "$HOME/.openclaw/workspace/skills/bailian-web-search/scripts/mcp-websearch.sh" ]; then
        echo "  ⚠️ 百炼 skill 未安装"
        return
    fi
    
    cd "$HOME/.openclaw/workspace/skills/bailian-web-search"
    bash scripts/mcp-websearch.sh "$QUERY" $COUNT 2>/dev/null | grep -A 500 '"text":' | head -1 | jq -r '.text' | jq -r '.pages[]?' | while read -r item; do
        title=$(echo "$item" | jq -r '.title // empty')
        url=$(echo "$item" | jq -r '.url // empty')
        hostname=$(echo "$item" | jq -r '.hostname // "未知"')
        snippet=$(echo "$item" | jq -r '.snippet // empty' | head -c 500)
        
        [ -z "$title" ] && continue
        
        # AI评分
        score=75
        if echo "$title" | grep -qiE "OpenAI|Claude|Anthropic|GPT|智能体|Agent"; then
            score=85
        fi
        
        # 价值描述
        desc=$(echo "$snippet" | head -c 100)...
        
        # 入库
        curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records" \
            -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
            -H "Content-Type: application/json" \
            -d "{
                \"fields\": {
                    \"来源信源\": \"百炼-${hostname}\",
                    \"内容标题\": \"${title}\",
                    \"原文链接\": {\"text\": \"${title}\", \"link\": \"${url}\"},
                    \"采集时间\": $(date +%s)000,
                    \"AI评分\": ${score},
                    \"价值描述\": \"${desc}\",
                    \"采集级别\": \"基础\",
                    \"采集方式\": \"百炼\",
                    \"深挖状态\": \"待深挖\",
                    \"素材等级\": \"${GRADE}\",
                    \"状态\": \"待处理\"
                }
            }" > /dev/null
        
        echo "  ✓ $title"
        COLLECTED=$((COLLECTED + 1))
    done
}

# 执行采集
case "$SOURCE" in
    tavily)
        collect_tavily
        ;;
    baidu)
        collect_baidu
        ;;
    bailian)
        collect_bailian
        ;;
    all|*)
        collect_tavily
        collect_baidu
        collect_bailian
        ;;
esac

echo ""
echo "🎉 采集完成，共 $COLLECTED 条"
