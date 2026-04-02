#!/bin/bash
# 批量分级素材
# Usage: ./grade-items.sh [options]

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
AUTO=false
ITEM_ID=""
GRADE=""
BATCH_FILE=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --auto)
            AUTO=true
            shift
            ;;
        --item-id)
            ITEM_ID="$2"
            shift 2
            ;;
        --grade)
            GRADE="$2"
            shift 2
            ;;
        --batch)
            BATCH_FILE="$2"
            shift 2
            ;;
        *)
            echo "未知参数: $1"
            exit 1
            ;;
    esac
done

# 验证参数
if [ "$AUTO" = false ] && [ -z "$ITEM_ID" ] && [ -z "$BATCH_FILE" ]; then
    echo "用法:"
    echo "  ./grade-items.sh --auto                    # AI自动分级"
    echo "  ./grade-items.sh --item-id xxx --grade P0  # 手动指定分级"
    echo "  ./grade-items.sh --batch ./grading.csv     # 批量导入分级"
    exit 1
fi

# 手动指定分级
if [ -n "$ITEM_ID" ] && [ -n "$GRADE" ]; then
    echo "📝 更新分级: $ITEM_ID -> $GRADE"
    
    curl -s -X PATCH "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records/${ITEM_ID}" \
        -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"fields\": {
                \"素材等级\": \"${GRADE}\"
            }
        }" > /dev/null
    
    echo "✅ 已更新"
    exit 0
fi

# 批量导入分级
if [ -n "$BATCH_FILE" ]; then
    if [ ! -f "$BATCH_FILE" ]; then
        echo "❌ 文件不存在: $BATCH_FILE"
        exit 1
    fi
    
    echo "📁 批量导入分级..."
    
    count=0
    while IFS=',' read -r item_id grade; do
        [ -z "$item_id" ] && continue
        
        curl -s -X PATCH "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records/${item_id}" \
            -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
            -H "Content-Type: application/json" \
            -d "{
                \"fields\": {
                    \"素材等级\": \"${grade}\"
                }
            }" > /dev/null
        
        count=$((count + 1))
        echo "  ✓ $item_id -> $grade"
    done < "$BATCH_FILE"
    
    echo ""
    echo "✅ 已更新 $count 条记录"
    exit 0
fi

# AI自动分级
if [ "$AUTO" = true ]; then
    echo "🤖 AI自动分级..."
    echo "💡 提示: 自动分级基于互动数据"
    echo "   P0: 高互动 (>1000赞/500评论)"
    echo "   P1: 中互动 (>100赞/50评论)"
    echo "   P2: 低互动"
    echo ""
    
    # 获取待分级的素材
    response=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records/search" \
        -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d '{
            "filter": {"conjunction": "and", "conditions": []},
            "page_size": 100
        }')
    
    count=0
    echo "$response" | jq -c '.data.items[]' 2>/dev/null | while read -r item; do
        item_id=$(echo "$item" | jq -r '.record_id // empty')
        engagement=$(echo "$item" | jq -r '.fields."互动数据" // ""')
        current_grade=$(echo "$item" | jq -r '.fields."素材等级" // ""')
        
        [ -z "$item_id" ] && continue
        
        # 解析互动数据 (格式: "👍123 🔁45")
        likes=$(echo "$engagement" | grep -oE '👍[0-9]+' | grep -oE '[0-9]+' || echo 0)
        [ -z "$likes" ] && likes=0
        
        # 确定分级
        new_grade="P2"
        if [ "$likes" -gt 1000 ]; then
            new_grade="P0"
        elif [ "$likes" -gt 100 ]; then
            new_grade="P1"
        fi
        
        # 只有分级变化才更新
        if [ "$new_grade" != "$current_grade" ]; then
            curl -s -X PATCH "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records/${item_id}" \
                -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
                -H "Content-Type: application/json" \
                -d "{
                    \"fields\": {
                        \"素材等级\": \"${new_grade}\"
                    }
                }" > /dev/null
            
            count=$((count + 1))
            title=$(echo "$item" | jq -r '.fields."内容标题" // "无标题"' | head -c 30)
            echo "  ✓ $title... -> $new_grade"
        fi
    done
    
    echo ""
    echo "✅ 已更新 $count 条记录"
fi
