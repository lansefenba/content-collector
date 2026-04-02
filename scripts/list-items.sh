#!/bin/bash
# 列出采集内容
# Usage: ./list-items.sh [options]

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
LIMIT=20
GRADE=""
UNREAD=false
SOURCE_ID=""
DATE=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --limit)
            LIMIT="$2"
            shift 2
            ;;
        --grade)
            GRADE="$2"
            shift 2
            ;;
        --unread)
            UNREAD=true
            shift
            ;;
        --source-id)
            SOURCE_ID="$2"
            shift 2
            ;;
        --date)
            DATE="$2"
            shift 2
            ;;
        *)
            echo "未知参数: $1"
            exit 1
            ;;
    esac
done

# 构建查询条件
filter_conditions='{"conjunction": "and", "conditions": []}'

if [ -n "$GRADE" ]; then
    filter_conditions=$(echo "$filter_conditions" | jq ".conditions += [{\"field_name\": \"素材等级\", \"operator\": \"is\", \"value\": [\"${GRADE}\"]}]")
fi

if [ "$UNREAD" = true ]; then
    filter_conditions=$(echo "$filter_conditions" | jq ".conditions += [{\"field_name\": \"已读\", \"operator\": \"is\", \"value\": [false]}]")
fi

# 查询数据
echo "📋 采集内容列表"
echo ""

response=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records/search" \
    -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{
        \"filter\": ${filter_conditions},
        \"page_size\": ${LIMIT},
        \"sort\": [{\"field_name\": \"采集时间\", \"desc\": true}]
    }")

# 显示结果
echo "$response" | jq -r '.data.items[] | "\n【\(.fields."素材等级" // "无")】\(.fields."内容标题" // "无标题")\n   来源: \(.fields."来源平台" // "未知") | 作者: \(.fields."作者" // "未知")\n   互动: \(.fields."互动数据" // "无") | 时间: \(.fields."采集时间" // "未知")\n   摘要: \(.fields."内容摘要" // "无")\n   链接: \(.fields."原文链接" // "无")"' 2>/dev/null || {
    echo "暂无数据"
}

echo ""
total=$(echo "$response" | jq '.data.total // 0')
echo "共 $total 条记录"
