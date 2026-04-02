#!/bin/bash
# 网站采集模块 - 使用 web_fetch 按规则采集

# 采集单个URL
collect_url() {
    local url="$1"
    local source_name="$2"
    
    # 使用 curl 获取页面
    local html=$(curl -s -L "$url" -H "User-Agent: Mozilla/5.0" 2>/dev/null)
    
    if [ -z "$html" ]; then
        echo '{"error": "fetch_failed"}'
        return 1
    fi
    
    # 根据信源名称选择解析规则
    case "$source_name" in
        "虎嗅")
            parse_huxiu "$html" "$url"
            ;;
        *)
            parse_generic "$html" "$url"
            ;;
    esac
}

# 提取meta标签内容
extract_meta() {
    local html="$1"
    local property="$2"
    echo "$html" | sed -n 's/.*<meta[^>]*property="'"$property"'"[^>]*content="\([^"]*\)".*/\1/p' | head -1
}

# 虎嗅解析规则
parse_huxiu() {
    local html="$1"
    local url="$2"
    
    # 页面标题
    local title=$(echo "$html" | sed -n 's/.*<h1 class="article__title">\([^<]*\)<.*/\1/p' | head -1)
    
    # SEO标题
    local seo_title=$(extract_meta "$html" "og:title")
    
    # 作者
    local author=$(echo "$html" | sed -n 's/.*class="article__author-name">\([^<]*\)<.*/\1/p' | head -1)
    
    # 发布时间
    local pub_time=$(echo "$html" | sed -n 's/.*class="article__time">\([^<]*\)<.*/\1/p' | head -1)
    
    # 输出JSON
    echo "{\"title\":\"$title\",\"seo_title\":\"$seo_title\",\"author\":\"$author\",\"pub_time\":\"$pub_time\",\"url\":\"$url\"}"
}

# 通用解析规则
parse_generic() {
    local html="$1"
    local url="$2"
    
    local title=$(echo "$html" | sed -n 's/.*<h1[^>]*>\([^<]*\)<.*/\1/p' | head -1)
    local seo_title=$(extract_meta "$html" "og:title")
    
    if [ -z "$title" ]; then
        title=$(echo "$html" | sed -n 's/.*<title>\([^<]*\)<.*/\1/p' | head -1)
    fi
    
    echo "{\"title\":\"$title\",\"seo_title\":\"$seo_title\",\"author\":\"\",\"pub_time\":\"\",\"url\":\"$url\"}"
}

# 测试
if [ -n "$1" ] && [ -n "$2" ]; then
    collect_url "$1" "$2"
else
    echo "Usage: $0 [url] [source_name]"
fi
