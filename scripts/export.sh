#!/bin/bash
# 导出采集内容
# Usage: ./export.sh [options]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 加载配置
CONFIG=$($SCRIPT_DIR/config-manager.sh get 2>/dev/null) || {
    echo "❌ 未找到配置"
    exit 1
}

APP_TOKEN=$(echo "$CONFIG" | jq -r '.app_token // empty')
ITEMS_TABLE=$(echo "$CONFIG" | jq -r '.tables.collection_items // empty')

# 解析参数
OUTPUT=""
FORMAT="markdown"
GRADE=""
LIMIT=100

while [[ $# -gt 0 ]]; do
    case $1 in
        --output)
            OUTPUT="$2"
            shift 2
            ;;
        --format)
            FORMAT="$2"
            shift 2
            ;;
        --grade)
            GRADE="$2"
            shift 2
            ;;
        --limit)
            LIMIT="$2"
            shift 2
            ;;
        *)
            echo "未知参数: $1"
            exit 1
            ;;
    esac
done

# 验证参数
if [ -z "$OUTPUT" ]; then
    echo "用法: ./export.sh --output <文件路径> [options]"
    echo ""
    echo "选项:"
    echo "  --output <path>   输出文件路径（必填）"
    echo "  --format <format> 输出格式: markdown/json（默认: markdown）"
    echo "  --grade <grade>   只导出指定分级: P0/P1/P2"
    echo "  --limit <num>     最大导出数量（默认: 100）"
    echo ""
    echo "示例:"
    echo "  ./export.sh --output ./collected.md"
    echo "  ./export.sh --output ./p0-items.md --grade P0"
    echo "  ./export.sh --output ./data.json --format json"
    exit 1
fi

# 构建查询条件
filter_conditions='[]'

if [ -n "$GRADE" ]; then
    filter_conditions=$(echo "$filter_conditions" | jq ". + [{\"field_name\": \"素材等级\", \"operator\": \"is\", \"value\": [\"${GRADE}\"]}]")
fi

filter_json=$(echo "{\"conjunction\": \"and\", \"conditions\": $filter_conditions}")

echo "📥 导出采集内容..."
echo "格式: $FORMAT"
[ -n "$GRADE" ] && echo "分级筛选: $GRADE"
echo ""

# 查询数据
response=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records/search" \
    -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{
        \"filter\": ${filter_json},
        \"page_size\": ${LIMIT},
        \"sort\": [{\"field_name\": \"采集时间\", \"desc\": true}]
    }")

total=$(echo "$response" | jq '.data.total // 0')
echo "共 $total 条记录"

# 导出为 Markdown
if [ "$FORMAT" = "markdown" ]; then
    cat > "$OUTPUT" << 'EOF'
# 采集内容导出

> 导出时间: 
EOF
    echo "$(date '+%Y-%m-%d %H:%M:%S')" >> "$OUTPUT"
    echo "" >> "$OUTPUT"
    
    echo "$response" | jq -c '.data.items[]' 2>/dev/null | while read -r item; do
        grade=$(echo "$item" | jq -r '.fields."素材等级" // "无"')
        title=$(echo "$item" | jq -r '.fields."内容标题" // "无标题"')
        platform=$(echo "$item" | jq -r '.fields."来源平台" // "未知"')
        author=$(echo "$item" | jq -r '.fields."作者" // "未知"')
        url=$(echo "$item" | jq -r '.fields."原文链接" // ""')
        summary=$(echo "$item" | jq -r '.fields."内容摘要" // "无摘要"')
        engagement=$(echo "$item" | jq -r '.fields."互动数据" // "无"')
        pub_time=$(echo "$item" | jq -r '.fields."发布时间" // ""')
        
        cat >> "$OUTPUT" << EOF

## 【${grade}】${title}

- **来源**: ${platform} | ${author}
- **链接**: ${url}
- **互动**: ${engagement}
- **发布时间**: ${pub_time}

**摘要**: ${summary}

---

EOF
    done
    
    echo "✅ 已导出到: $OUTPUT"

# 导出为 JSON
elif [ "$FORMAT" = "json" ]; then
    echo "$response" | jq '.data.items' > "$OUTPUT"
    echo "✅ 已导出到: $OUTPUT"

else
    echo "❌ 不支持的格式: $FORMAT"
    exit 1
fi
