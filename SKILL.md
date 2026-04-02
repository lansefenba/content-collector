---
name: content-collector
description: 素材采集系统，从信源库或全网搜索采集内容。支持多平台采集（网站/公众号/小红书/知乎/Twitter/RSS），自动生成内容摘要，按P0/P1/P2分级。可与source-curator配合实现自动化采集，也可独立使用进行全网搜索采集。
---

# Content Collector - 素材采集系统

从信源库或全网搜索采集内容，自动生成摘要并分级。

## 核心能力

| 能力 | 说明 |
|------|------|
| **信源采集** | 从source-curator管理的信源库采集最新内容 |
| **全网搜索** | 基于关键词全网搜索补充采集 |
| **多平台支持** | 网站/公众号/小红书/知乎/Twitter/RSS |
| **智能摘要** | AI自动生成内容摘要和关键词 |
| **素材分级** | P0/P1/P2三级分类 |

## 快速开始

### 1. 初始化采集库

```bash
# 创建采集库表格
scripts/init-bitable.sh

# 功能：
# - 创建 collections（采集任务）表
# - 创建 collection_items（采集内容）表
# - 自动保存配置
```

### 2. 从信源库采集

```bash
# 采集所有S级信源
scripts/collect.sh --grade S

# 采集指定信源
scripts/collect.sh --source-id src_xxx

# 采集特定领域
scripts/collect.sh --category AI --limit 20
```

### 3. 全网搜索采集

```bash
# 基于关键词搜索采集
scripts/collect.sh --search "AI agents" --platforms twitter,zhihu

# 采集最近24小时的内容
scripts/collect.sh --search "ChatGPT" --time-range 24h
```

### 4. 查看采集结果

```bash
# 列出最近采集的内容
scripts/list-items.sh --limit 50

# 按分级筛选
scripts/list-items.sh --grade P0

# 导出到本地
scripts/export.sh --output ./collected.md
```

## 表格结构

### 表1: 采集任务 (collections)

| 字段 | 类型 | 说明 |
|------|------|------|
| 任务ID | 自动编号 | 唯一标识 |
| 任务类型 | 单选 | 信源采集/全网搜索/混合 |
| 触发方式 | 单选 | 手动/定时/cron |
| 目标信源 | 多选 | 关联sources表（信源采集时用）|
| 搜索关键词 | 文本 | 全网搜索时用 |
| 搜索平台 | 多选 | Twitter/知乎/小红书等 |
| 时间范围 | 文本 | 1h/24h/7d/30d |
| 状态 | 单选 | 进行中/已完成/失败 |
| 开始时间 | 日期 | - |
| 完成时间 | 日期 | - |
| 采集数量 | 数字 | 实际采集条数 |
| 成功数量 | 数字 | 成功处理条数 |
| 错误信息 | 文本 | 失败原因 |

### 表2: 采集内容 (collection_items)

| 字段 | 类型 | 说明 |
|------|------|------|
| 内容ID | 自动编号 | 唯一标识 |
| 所属任务 | 关联 | 关联collections表 |
| 来源信源 | 关联 | 关联sources表 |
| 来源平台 | 单选 | 实际采集的平台 |
| 内容标题 | 文本 | - |
| 原文链接 | 超链接 | - |
| 作者 | 文本 | 内容作者 |
| 发布时间 | 日期 | 原文发布时间 |
| 采集时间 | 日期 | 采集入库时间 |
| 原文内容 | 文本 | 完整原文（可选存储）|
| 内容摘要 | 文本 | AI生成摘要 |
| 关键词 | 多选 | 自动提取 |
| 互动数据 | 文本 | 点赞/评论/转发数 |
| 素材等级 | 单选 | P0/P1/P2 |
| 状态 | 单选 | 待处理/已入库/已忽略 |
| 已读 | 复选框 | 用户是否已读 |
| 备注 | 文本 | 人工标注 |

## 使用场景

### 场景1: 早新闻速览

```
每天早上自动执行：
1. 从所有S级信源采集最新内容（限制每人3条）
2. 生成摘要，按领域分组
3. 输出「今日快讯」列表
4. 标记为已读或入库到素材池
```

### 场景2: Twitter大V跟踪

```
每小时采集S级Twitter大V：
1. 获取source-curator中平台=Twitter且等级=S的信源
2. 使用bird CLI采集最新推文
3. 生成摘要，提取关键词
4. 高互动推文标记为P0
```

### 场景3: 热点事件追踪

```
发现热点事件后：
1. 全网搜索相关关键词
2. 采集多平台内容（微博/知乎/小红书/Twitter）
3. 去重、摘要、分级
4. 快速了解事件全貌
```

### 场景4: 与source-curator协作

```
1. source-curator维护信源库，定期健康检查
2. content-collector从健康信源采集
3. 上报采集结果（数量、质量）
4. source-curator更新信源统计
```

## 平台采集策略

| 平台 | 采集方式 | 限制 | 备注 |
|------|---------|------|------|
| 网站 | RSS/爬虫 | 需遵守robots.txt | 优先RSS |
| 公众号 | 第三方API/模拟 | 频率限制 | 可能需要登录 |
| 小红书 | browser模拟 | 严格反爬 | 需登录态 |
| 知乎 | 官方API/爬虫 | 需OAuth | 优先API |
| Twitter | bird CLI/API | 15分钟窗口 | 需用户授权 |
| RSS | 标准解析 | 无限制 | 最稳定 |

## 素材分级标准

| 等级 | 标准 | 处理建议 |
|------|------|---------|
| **P0** | 高互动（Twitter>1k赞/知乎>500赞）、独家信息、热点首发 | 立即入库，优先处理 |
| **P1** | 中等互动、有价值观点、数据支撑 | 常规入库，选题参考 |
| **P2** | 低互动、参考性内容、待验证信息 | 暂不处理，定期清理 |

## 与source-curator协作

### 调用source-curator API

```bash
# 获取健康信源列表
source_curator_api=$(cat <<EOF
{
  "action": "listSources",
  "filter": {
    "healthStatus": ["healthy"],
    "minGrade": "B"
  },
  "sort": {
    "field": "grade",
    "order": "desc"
  }
}
EOF
)

# 执行采集后上报结果
curl -X POST .../reportCollectionResult -d '{
  "sourceId": "src_xxx",
  "collectionCount": 5,
  "quality": "high"
}'
```

### 上报采集结果

采集完成后，自动更新source-curator中的信源统计：
- 累计采集量
- 平均质量评分
- 最后采集时间

## 配置说明

配置文件：`~/.config/content-collector/config.yml`

```yaml
# 存储配置
storage:
  feishu:
    app_token: ${FEISHU_BITABLE_APP_TOKEN}
    collections_table: tbl_xxx
    collection_items_table: tbl_yyy

# 采集配置
collection:
  # 默认采集数量限制
  default_limit: 10
  
  # 各平台采集频率（分钟）
  platform_intervals:
    web: 60
    twitter: 15
    xiaohongshu: 30
    zhihu: 60
  
  # 并发控制
  max_concurrent: 5
  
  # 摘要生成
  summary:
    enabled: true
    max_length: 200
    model: default

# source-curator连接
source_curator:
  # 自动发现source-curator配置
  auto_discover: true
  # 或手动指定
  # config_file: ~/.config/source-curator/config.yml
```

## 脚本说明

### collect.sh - 执行采集

```bash
# 从信源采集
./collect.sh --grade S --limit 5              # S级信源，每人5条
./collect.sh --source-id src_xxx --limit 10   # 指定信源
./collect.sh --category AI --platform twitter # AI领域Twitter信源

# 全网搜索采集
./collect.sh --search "AI agents" --time-range 24h
./collect.sh --search "ChatGPT" --platforms twitter,zhihu,rednote

# 混合模式（信源+搜索补充）
./collect.sh --grade A --search "补充关键词"
```

### list-items.sh - 查看采集内容

```bash
./list-items.sh --limit 20                    # 最近20条
./list-items.sh --grade P0                    # 只看P0级
./list-items.sh --unread                      # 未读内容
./list-items.sh --source-id src_xxx           # 指定信源
./list-items.sh --date 2026-04-02             # 指定日期
```

### grade-items.sh - 批量分级

```bash
./grade-items.sh --auto                       # AI自动分级
./grade-items.sh --item-id itm_xxx --grade P0 # 手动指定分级
./grade-items.sh --batch ./grading.csv        # 批量导入分级
```

### export.sh - 导出内容

```bash
./export.sh --output ./collected.md           # 导出Markdown
./export.sh --grade P0 --output ./p0-items.md # 只导出P0
./export.sh --format json                     # 导出JSON
```

## 故障排查

### 采集失败

1. 检查信源健康状态：`source-curator/scripts/health-check.sh`
2. 检查平台认证状态（Twitter需bird CLI登录）
3. 查看采集日志：`cat logs/collection.log`

### 摘要生成失败

1. 检查模型配置
2. 原文内容过长，尝试分段摘要
3. 特殊格式内容可能无法摘要

### 与source-curator连接失败

1. 检查source-curator是否已初始化
2. 检查配置路径：`config-manager.sh show`
3. 手动指定source-curator配置路径

## 迭代记录

| 版本 | 日期 | 变更 |
|------|------|------|
| v0.1 | 2026-04-02 | 初始版本，核心功能：信源采集、全网搜索、素材分级 |

## 相关技能

- **source-curator**: 信源管理
- **topic-analyzer**: 选题分析
- **content-creator**: 完整内容生产工作流（整合版）
