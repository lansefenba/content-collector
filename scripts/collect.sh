#!/bin/bash
# 执行采集任务
# Usage: ./collect.sh [options]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 加载配置
CONFIG=$($SCRIPT_DIR/config-manager.sh get 2>/dev/null) || {
    echo "❌ 未找到配置，请先运行 init-bitable.sh"
    exit 1
}

APP_TOKEN=$(echo "$CONFIG" | jq -r '.app_token // empty')
COLLECTIONS_TABLE=$(echo "$CONFIG" | jq -r '.tables.collections // empty')
ITEMS_TABLE=$(echo "$CONFIG" | jq -r '.tables.collection_items // empty')

if [ -z "$APP_TOKEN" ] || [ -z "$COLLECTIONS_TABLE" ]; then
    echo "❌ 配置不完整"
    exit 1
fi

# 解析参数
GRADE=""
SOURCE_ID=""
CATEGORY=""
SEARCH=""
PLATFORMS=""
TIME_RANGE="24h"
LIMIT=10
TASK_TYPE="信源采集"

while [[ $# -gt 0 ]]; do
    case $1 in
        --grade)
            GRADE="$2"
            shift 2
            ;;
        --source-id)
            SOURCE_ID="$2"
            shift 2
            ;;
        --category)
            CATEGORY="$2"
            shift 2
            ;;
        --search)
            SEARCH="$2"
            TASK_TYPE="全网搜索"
            shift 2
            ;;
        --platforms)
            PLATFORMS="$2"
            shift 2
            ;;
        --time-range)
            TIME_RANGE="$2"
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

echo "🚀 开始采集任务"
echo "任务类型: $TASK_TYPE"

# 创建采集任务记录
echo "📝 创建采集任务..."

# 构建任务数据
if [ -n "$SEARCH" ]; then
    # 全网搜索任务
    platforms_json=""
    if [ -n "$PLATFORMS" ]; then
        platforms_json=$(echo "$PLATFORMS" | tr ',' '\n' | sed 's/^/"/' | sed 's/$/"/' | tr '\n' ',' | sed 's/,$//')
    fi
    
    task_data=$(cat <<EOF
{
    "任务类型": "全网搜索",
    "触发方式": "手动",
    "搜索关键词": "${SEARCH}",
    "时间范围": "${TIME_RANGE}",
    "状态": "进行中",
    "开始时间": $(date +%s)000
}
EOF
)
else
    # 信源采集任务
    task_data=$(cat <<EOF
{
    "任务类型": "信源采集",
    "触发方式": "手动",
    "时间范围": "${TIME_RANGE}",
    "状态": "进行中",
    "开始时间": $(date +%s)000
}
EOF
)
fi

task_response=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${COLLECTIONS_TABLE}/records" \
    -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{\"fields\": ${task_data}}")

TASK_RECORD_ID=$(echo "$task_response" | jq -r '.data.record.record_id // empty')

if [ -z "$TASK_RECORD_ID" ]; then
    echo "❌ 创建任务失败"
    echo "$task_response" | jq '.'
    exit 1
fi

echo "✅ 任务创建: $TASK_RECORD_ID"

# 初始化计数器
COLLECTED_FILE=$(mktemp)
SUCCESS_FILE=$(mktemp)
echo 0 > "$COLLECTED_FILE"
echo 0 > "$SUCCESS_FILE"

# 根据任务类型执行采集
if [ -n "$SEARCH" ]; then
    # 全网搜索采集
    echo "🔍 全网搜索: $SEARCH"
    echo "平台: ${PLATFORMS:-所有平台}"
    echo "时间范围: $TIME_RANGE"
    
    echo ""
    echo "💡 提示: 全网搜索需要配合 web-access skill 使用"
    echo "   请使用: web_search '$SEARCH'"
    echo ""
    
else
    # 从信源库采集
    echo "📚 从信源库采集"
    
    # 获取 source-curator 配置
    SC_CONFIG=$($SCRIPT_DIR/config-manager.sh get-source-curator 2>/dev/null) || {
        echo "❌ 未找到 source-curator 配置"
        echo "请先初始化 source-curator"
        exit 1
    }
    
    SC_APP_TOKEN=$(echo "$SC_CONFIG" | jq -r '.app_token // empty')
    SC_SOURCES_TABLE=$(echo "$SC_CONFIG" | jq -r '.tables.sources // empty')
    
    # 构建查询条件
    filter_conditions='[]'
    
    if [ -n "$GRADE" ]; then
        filter_conditions=$(echo "$filter_conditions" | jq ". + [{\"field_name\": \"信源等级\", \"operator\": \"is\", \"value\": [\"${GRADE}\"]}]")
    fi
    
    if [ -n "$CATEGORY" ]; then
        filter_conditions=$(echo "$filter_conditions" | jq ". + [{\"field_name\": \"内容领域\", \"operator\": \"contains\", \"value\": [\"${CATEGORY}\"]}]")
    fi
    
    if [ -n "$SOURCE_ID" ]; then
        filter_conditions=$(echo "$filter_conditions" | jq ". + [{\"field_name\": \"信源ID\", \"operator\": \"is\", \"value\": [\"${SOURCE_ID}\"]}]")
    fi
    
    # 默认只采集健康信源
    filter_conditions=$(echo "$filter_conditions" | jq ". + [{\"field_name\": \"健康状态\", \"operator\": \"is\", \"value\": [\"正常\"]}]")
    
    filter_json=$(echo "{\"conjunction\": \"and\", \"conditions\": $filter_conditions}")
    
    echo "🔍 查询信源库..."
    sources_response=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${SC_APP_TOKEN}/tables/${SC_SOURCES_TABLE}/records/search" \
        -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{\"filter\": ${filter_json}, \"page_size\": 100}")
    
    total_sources=$(echo "$sources_response" | jq '.data.total // 0')
    echo "找到 $total_sources 个信源"
    
    # 遍历采集
    echo "$sources_response" | jq -c '.data.items[]' 2>/dev/null | while read -r source; do
        source_name=$(echo "$source" | jq -r '.fields."信源名称" // "未知"')
        source_id=$(echo "$source" | jq -r '.fields."信源ID" // empty')
        platform=$(echo "$source" | jq -r '.fields."平台"[0] // "网站"')
        url=$(echo "$source" | jq -r '.fields."主URL" // empty')
        social_id=$(echo "$source" | jq -r '.fields."社交ID" // empty')
        
        echo ""
        echo "🌐 采集: $source_name ($platform)"
        
        # 根据平台执行采集
        case "$platform" in
            "Twitter")
                if [ -n "$social_id" ] && command -v bird &> /dev/null; then
                    echo "   使用 bird CLI 采集 @$social_id"
                    
                    # 采集最近推文
                    tweets=$(bird timeline "$social_id" --json -n "$LIMIT" 2>&1) || {
                        echo "   ⚠️ 采集失败: $tweets"
                        continue
                    }
                    
                    # 解析并保存推文
                    echo "$tweets" | jq -c '.[]' 2>/dev/null | while read -r tweet; do
                        tweet_text=$(echo "$tweet" | jq -r '.text // empty')
                        tweet_id=$(echo "$tweet" | jq -r '.id // empty')
                        created_at=$(echo "$tweet" | jq -r '.createdAt // empty')
                        likes=$(echo "$tweet" | jq -r '.likeCount // 0')
                        retweets=$(echo "$tweet" | jq -r '.retweetCount // 0')
                        
                        [ -z "$tweet_text" ] && continue
                        
                        # 生成分级
                        grade="P2"
                        if [ "$likes" -gt 1000 ]; then
                            grade="P0"
                        elif [ "$likes" -gt 100 ]; then
                            grade="P1"
                        fi
                        
                        # 处理时间戳
                        pub_timestamp=$(date -d "$created_at" +%s 2>/dev/null || date +%s)
                        
                        # 保存到 collection_items
                        item_data=$(cat <<EOF
{
    "来源平台": "Twitter",
    "内容标题": "$(echo "$tweet_text" | head -c 50 | sed 's/"/\\"/g')...",
    "原文链接": "https://twitter.com/${social_id}/status/${tweet_id}",
    "作者": "${source_name}",
    "发布时间": ${pub_timestamp}000,
    "采集时间": $(date +%s)000,
    "原文内容": "$(echo "$tweet_text" | sed 's/"/\\"/g')",
    "内容摘要": "$(echo "$tweet_text" | head -c 100 | sed 's/"/\\"/g')...",
    "互动数据": "👍${likes} 🔁${retweets}",
    "素材等级": "${grade}",
    "状态": "待处理"
}
EOF
)
                        
                        curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${ITEMS_TABLE}/records" \
                            -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
                            -H "Content-Type: application/json" \
                            -d "{\"fields\": ${item_data}}" > /dev/null
                        
                        # 更新计数
                        current=$(cat "$COLLECTED_FILE")
                        echo $((current + 1)) > "$COLLECTED_FILE"
                        current=$(cat "$SUCCESS_FILE")
                        echo $((current + 1)) > "$SUCCESS_FILE"
                    done
                    
                    echo "   ✅ 采集完成"
                else
                    echo "   ⚠️ 未安装 bird CLI 或无社交ID，跳过"
                    echo "   安装: npm i -g bird-cli"
                fi
                ;;
            "网站"|"RSS")
                echo "   网站/RSS采集需要具体实现"
                echo "   URL: $url"
                ;;
            "小红书")
                echo "   ⚠️ 小红书采集暂未实现（需要登录态）"
                ;;
            "知乎")
                echo "   ⚠️ 知乎采集暂未实现（需要API密钥）"
                ;;
            *)
                echo "   ⚠️ $platform 采集暂未实现"
                ;;
        esac
    done
fi

# 读取最终计数
collected_count=$(cat "$COLLECTED_FILE")
success_count=$(cat "$SUCCESS_FILE")
rm -f "$COLLECTED_FILE" "$SUCCESS_FILE"

# 更新任务状态
echo ""
echo "📝 更新任务状态..."
curl -s -X PATCH "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables/${COLLECTIONS_TABLE}/records/${TASK_RECORD_ID}" \
    -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{
        \"fields\": {
            \"状态\": \"已完成\",
            \"完成时间\": $(date +%s)000,
            \"采集数量\": ${collected_count},
            \"成功数量\": ${success_count}
        }
    }" > /dev/null

echo ""
echo "🎉 采集任务完成"
echo "采集数量: $collected_count"
echo "成功数量: $success_count"
echo ""
echo "查看结果: ./list-items.sh"
