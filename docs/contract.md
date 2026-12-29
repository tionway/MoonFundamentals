# 数据约定 · v0.1

输入只包含一个已标准化的来源、自然财年、合并定期报告、人民币元。保留历史原稿和更正稿。调用方应先排除快报、预告、母公司单体表和其他币种，核实口径，保留公告或供应商记录与 report_id 的对应清单。只取得最新覆盖值时，无法证明过去可见的历史。记录少于完整版本或撤销事件时，应在上游暂停该报告的导入。

## reports.csv

采用 UTF-8 和固定表头，字段不自动去空白。每个完整版本每个指标最多一个值。空金额或未列出的指标都表示该版本无值，不能从旧版拼接。

```csv
issuer_id,period_end,metric,kind,amount,basis_id,revision,report_id,published_at,received_at
```

- `issuer_id` 保留前导零和交易所。`period_end` 为 YYYY-MM-DD 的 3、6、9、12 月最后一天。`revision` 是同一证券和报告期内有依据的正整数序号。`report_id` 全局标识一份报告版本，同报告共用披露及接收时间。来源版本号优先于输入行顺序和接收顺序。
- `metric` 允许 `revenue` 营业收入、`net_income` 归母净利、`adjusted_parent_profit` 扣非归母净利、`book_equity` 期末归母权益。前三项为年初至期末累计 `YTD` 或独立季度 `QUARTER`，最后一项只允许 `POINT`。EPS、比例、营业总收入、含少数股东的净利润不适用。
- `amount` 十进制字符串，整数部分 1–30 位，可带负号和一至两位小数。内部为整数分。`basis_id` 由上游对照原文确定，标识该指标的可比组。换算两端和四个单季必须可比。应将可跨年比较的同口径值分到同一组。
- `published_at` 为 YYYY-MM-DD 或 YYYY-MM-DDTHH:MM:SS+08:00。`received_at` 为真实接收时间或空，不把抓取日期当作当年首次接收的证据。时刻统一为上海当地时间，拒绝缺少偏移的时间字符串。

## queries.csv

一行查询一个指标的一个结果。`query_id` 唯一。`target_period` 为 YYYYQ1 到 YYYYQ4 之一或 `latest`。先按时点过滤，再取最新报告期，最后按该期版次取整份报告。指定期永不退到更早的报告。`measure` 为 `POINT`、`QUARTER` 或 `TTM`。

```csv
query_id,issuer_id,target_period,cutoff,policy,metric,measure
```

| policy | cutoff | 判定 |
|---|---|---|
| `strict` | 上海秒级时刻 | 公告与接收时刻均不晚于截点，取两者较晚者。缺少证据时不得默许通过 |
| `published` | 上海秒级时刻 | 仅依据精确公开披露时刻，不推断实际收到时间 |
| `prior_disclosure_day` | YYYY-MM-DD | 披露日期严格早于检查日。只代表日级模拟，不能声称验证盘中可见性 |

时间过滤发生在选版之前。较新的未知时刻不能被当成已知或无条件忽略。累计 Q1 直接读取，Q2 到 Q4 减当年相邻前一期累计值。单季直接使用。TTM 在同一研究截点重建以目标季结束的连续四季，缺期不补零，不跨缺口。所有输出只对提交的记录负责。
