#!/bin/bash
# 初始化 Content Collector 采集库
# Usage: ./init-bitable.sh

set -e

echo "🚀 初始化 Content Collector 采集库..."

# 检查环境
if [ -z "$FEISHU_USER_ACCESS_TOKEN" ]; then
    echo "❌ 错误: 未设置 FEISHU_USER_ACCESS_TOKEN 环境变量"
    exit 1
fi

# 创建多维表格
echo "📝 创建多维表格..."
app_response=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps" \
    -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d '{
        "app": {
            "name": "Content Collector - 素材采集"
        }
    }')

APP_TOKEN=$(echo "$app_response" | jq -r '.data.app.app_token // empty')

if [ -z "$APP_TOKEN" ] || [ "$APP_TOKEN" = "null" ]; then
    echo "❌ 创建表格失败"
    echo "$app_response" | jq '.'
    exit 1
fi

echo "✅ 表格创建成功: $APP_TOKEN"

# 创建 collections 表
echo "📝 创建 collections 表..."
collections_table=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables" \
    -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d '{
        "table": {
            "name": "collections",
            "fields": [
                {"field_name": "任务类型", "type": 3, "property": {"options": [{"name": "信源采集"}, {"name": "全网搜索"}, {"name": "混合"}]}},
                {"field_name": "触发方式", "type": 3, "property": {"options": [{"name": "手动"}, {"name": "定时"}, {"name": "cron"}]}},
                {"field_name": "搜索关键词", "type": 1},
                {"field_name": "搜索平台", "type": 4, "property": {"options": [{"name": "Twitter"}, {"name": "知乎"}, {"name": "小红书"}, {"name": "网站"}, {"name": "公众号"}]}},
                {"field_name": "时间范围", "type": 1},
                {"field_name": "状态", "type": 3, "property": {"options": [{"name": "进行中"}, {"name": "已完成"}, {"name": "失败"}]}},
                {"field_name": "开始时间", "type": 5},
                {"field_name": "完成时间", "type": 5},
                {"field_name": "采集数量", "type": 2},
                {"field_name": "成功数量", "type": 2},
                {"field_name": "错误信息", "type": 1}
            ]
        }
    }')

COLLECTIONS_TABLE_ID=$(echo "$collections_table" | jq -r '.data.table_id // empty')
echo "✅ collections 表: $COLLECTIONS_TABLE_ID"

# 创建 collection_items 表
echo "📝 创建 collection_items 表..."
items_table=$(curl -s -X POST "https://open.feishu.cn/open-apis/bitable/v1/apps/${APP_TOKEN}/tables" \
    -H "Authorization: Bearer ${FEISHU_USER_ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d '{
        "table": {
            "name": "collection_items",
            "fields": [
                {"field_name": "来源平台", "type": 3, "property": {"options": [{"name": "网站"}, {"name": "公众号"}, {"name": "小红书"}, {"name": "知乎"}, {"name": "Twitter"}, {"name": "RSS"}]}},
                {"field_name": "内容标题", "type": 1},
                {"field_name": "原文链接", "type": 15},
                {"field_name": "作者", "type": 1},
                {"field_name": "发布时间", "type": 5},
                {"field_name": "采集时间", "type": 5},
                {"field_name": "原文内容", "type": 1},
                {"field_name": "内容摘要", "type": 1},
                {"field_name": "关键词", "type": 4, "property": {"options": []}},
                {"field_name": "互动数据", "type": 1},
                {"field_name": "素材等级", "type": 3, "property": {"options": [{"name": "P0"}, {"name": "P1"}, {"name": "P2"}]}},
                {"field_name": "状态", "type": 3, "property": {"options": [{"name": "待处理"}, {"name": "已入库"}, {"name": "已忽略"}]}},
                {"field_name": "已读", "type": 7},
                {"field_name": "备注", "type": 1}
            ]
        }
    }')

ITEMS_TABLE_ID=$(echo "$items_table" | jq -r '.data.table_id // empty')
echo "✅ collection_items 表: $ITEMS_TABLE_ID"

# 保存配置
CONFIG_JSON=$(cat <<EOF
{
  "app_token": "${APP_TOKEN}",
  "tables": {
    "collections": "${COLLECTIONS_TABLE_ID}",
    "collection_items": "${ITEMS_TABLE_ID}"
  },
  "created_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "source_curator": {
    "auto_discover": true
  }
}
EOF
)

# 保存到本地
mkdir -p "${HOME}/.config/content-collector"
echo "$CONFIG_JSON" > "${HOME}/.config/content-collector/config.yml"
echo "✅ 配置已保存到本地"

echo ""
echo "🎉 初始化完成！"
echo ""
echo "表格链接: https://my.feishu.cn/base/${APP_TOKEN}"
echo ""
echo "后续可直接使用采集脚本"
