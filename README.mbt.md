# MoonFundamentals

[![GitHub Actions](https://github.com/tionway/MoonFundamentals/actions/workflows/stable_check.yml/badge.svg?branch=main)](https://github.com/tionway/MoonFundamentals/actions/workflows/stable_check.yml)

用 MoonBit 从带历史版本的 A 股合并报表重建单季流量、连续四季度合计（TTM）和期末归母净资产。每个结果都列出用了哪些公告、取了哪一版、何时可用以及每一项的加减方向。

例如，查询易事特的 **2023 年第三季度扣非归母净利润**，用原半年报和三季报可得 **101,477,554.74 元**。到 2024 年两份更正稿披露后，重算同一季度得到 **129,809,545.57 元**。这两次计算的目标季度相同，研究截点不同。[查看原始披露、修订稿与验算表](examples/SOURCES.md)

[数据格式和诊断码](docs/contract.md) · [公开 API](src/pkg.generated.mbti) · [测试与复现](docs/verification.md) · [Apache-2.0](LICENSE)

## 三分钟复现

首次使用时，先克隆仓库并进入项目目录。

```sh
git clone https://github.com/tionway/MoonFundamentals.git
cd MoonFundamentals
```

使用含 `core/encoding/csv`、`core/async/fs` 的 MoonBit 工具链和可用的 Native C 编译器。本地验证版本为 `moon 0.1.20261218`，`moonc v1.0.0-rc3+59b6157b9`。依赖只来自工具链核心库。源码和工具链就绪后，演示不需要 Python、网络、行情账号或其他项目。

```sh
moon version --all
moon test --target native
moon run src/cmd/main --target native -- reconstruct \
  --reports examples/east/reports.csv \
  --queries examples/east/queries.csv \
  --out east-result --strict
cat east-result/values.csv
cat east-result/evidence.csv
```

输出目录的父目录须已存在。为保护过去的研究记录，目标必须是新路径。再次运行可改为 `--out east-result-2`。演示的值表按查询编号升序输出，下表按研究时间排列。

| query_id | 检查日 | 原始操作数（元） | 单季结果（元） | 状态 |
|---|---|---|---:|---|
| before | 2023-11-01 | 367,091,256.29 − 265,613,701.55 | 101,477,554.74 | OK_DATE_ONLY |
| after | 2024-05-10 | 423,801,525.40 − 293,991,979.83 | 129,809,545.57 | OK_DATE_ONLY |

在 `evidence.csv` 中查看 `before` 的两行，它们指向 `east-2023Q3-v1` 与 `east-2023Q2-v1`。`after` 的两行则指向对应的 `v2`。两套报表均只有披露日期，示例只允许使用检查日前已公告的记录，不能推算盘中送达时间。

### 另两个离线场景

```sh
moon run src/cmd/main --target native -- reconstruct \
  --reports examples/moutai/reports.csv \
  --queries examples/moutai/queries.csv \
  --out moutai-result --strict

moon run src/cmd/main --target native -- reconstruct \
  --reports examples/replay/reports.csv \
  --queries examples/replay/queries.csv \
  --out replay-result
cat replay-result/diagnostics.csv
```

| 输入 | 要核实的结果 |
|---|---|
| [贵州茅台](examples/moutai/) | 四份累计营业收入还原四个单季。2024Q3 为 38,845,154,206.94 元，四季合计为 170,899,152,276.34 元。逐季答案取自年报分季度表，仅供比对 |
| [合成时间边界与坏数据](examples/replay/) | 更正于 15:05 披露，16:15 到库。严格接收口径在 16:14:59 的净利 TTM 是 35.00，下一秒变为 31.00。另三条请求有意缺少前序累计、可比口径或精确时间，应留下三条诊断 |

一条命令复验全部三个场景，另检查严格模式、坏文件与重复写入。需要 POSIX shell、`cut`、`sort`、`diff` 等常用命令。

```sh
sh tests/acceptance.sh
```

## 输入自己的数据

复制示例里的两个表头。UTF-8 CSV 支持带引号的字段、BOM、LF 和 CRLF。金额统一为人民币元，不含千分位符，最多两位小数。下方给出一个最小的 `reports.csv`。

```csv
issuer_id,period_end,metric,kind,amount,basis_id,revision,report_id,published_at,received_at
DEMO,2024-03-31,revenue,YTD,100.01,main,1,d1,2024-04-30T09:00:00+08:00,2024-04-30T09:01:00+08:00
DEMO,2024-06-30,revenue,YTD,250.10,main,1,d2,2024-08-01T15:01:00+08:00,2024-08-01T15:02:00+08:00
```

在 `queries.csv` 中每行指定一个目标。

```csv
query_id,issuer_id,target_period,cutoff,policy,metric,measure
sales,DEMO,2024Q2,2024-08-01T15:30:00+08:00,strict,revenue,QUARTER
```

结果为 150.09 元。`basis_id` 表示经核实可以比较的报表口径。`report_id` 表示整份报告版本，不能跨企业或版本复用。同一版有多个指标时，重复填写相同的报告元数据。漏掉的指标视为缺失，不会从旧版补齐。

- `revenue`、`net_income`、`adjusted_parent_profit` 分别表示营业收入、归母净利润、扣非归母净利润。输入类型用 `YTD` 或 `QUARTER`，输出选 `QUARTER` 或 `TTM`。
- `book_equity` 表示期末归母权益，输入和输出都用 `POINT`。
- 指定 `2024Q2` 等具体季度，或用 `latest` 取可见的最近报告期。较早报告期的新更正不会挤掉较新的报告期。
- `strict` 要求精确披露与接收时刻均不晚于查询截点，`published` 只看精确披露时刻。`prior_disclosure_day` 使用日级近似，公告日期必须严格早于检查日。

### 输出与返回码

| 文件 | 如何使用 |
|---|---|
| `values.csv` | 每个请求一行。按 `query_id` 连接，保留 `status`。失败时金额留空，真正的零输出 `0.00` |
| `evidence.csv` | 查看各单季的 `add` 和 `subtract` 操作数。TTM 中同一报告可在两个相邻季度一加一减，不能去重 |
| `diagnostics.csv` | 仅列出拒算的请求、状态及原因。失败请求的证据仅用于排查，不能当作部分合计 |
| `manifest.json` | 记录软件版本、币种、时区、输入报告版本总数、查询数、失败数、操作数与时间策略分布 |

命令行 `--strict` 控制进程退出码，查询字段 `policy=strict` 控制选版时间。两者相互独立。

| 退出码 | 含义 |
|---|---|
| 0 | 已导出。未设置 `--strict` 时也应查看诊断表 |
| 1 | 设置了 `--strict` 且至少一项拒算。四份文件仍会保留 |
| 2 | 参数、文件、编码或结构错误。本次不会发布结果目录 |

## 源码布局

| 路径 | 职责 |
|---|---|
| [src/](src/) | 单个核心包 `tionway/moonfundamentals`，包含所有计算逻辑、公开接口与包内测试 |
| [src/cmd/main/](src/cmd/main/) | 独立的 Native 命令行包 `tionway/moonfundamentals/cmd/main`，负责参数和文件 I/O |
| [examples/](examples/) · [tests/](tests/) · [scripts/](scripts/) | 演示数据、集成测试和研究对照脚本 |

[moon.mod](moon.mod) 将 `src/` 设为源码根目录。包的导入名保持不变。从旧版源码升级时，请把运行命令中的目录改成 `src/cmd/main`。可执行文件的参数、输出文件和退出码保持不变。

## 在 MoonBit 中调用

核心包支持 wasm、wasm-gc、js 和 native，命令行工具只在 Native 构建。当前模块路径是 `tionway/moonfundamentals`。可从源码离线接入。新建一个与本仓库并列的消费项目，在两者的父目录中用 `moon work init MoonFundamentals consumer` 建立本地工作区（目录名按实际路径调整），或将它们加入已有的工作区。在消费项目的 `moon.mod` 中声明依赖，`moon.pkg` 中导入同名包。可运行的完整演示见 [tests/consumer.sh](tests/consumer.sh)，它从本地打包产物开始验证，无需注册表账号。

```moon.mod
import {
  "tionway/moonfundamentals@0.1.0",
}
```

```moon.pkg
import {
  "tionway/moonfundamentals",
}
```

以下代码由 `moon test` 检查。重复查询同一批报告时，复用 `Ledger`。传入结构无效会得到 `Err`，业务条件不足则返回带状态和空金额的 `Observation`。

```mbt check
///|
test "derive a quarter and inspect both sources" {
  let reports =
    #|issuer_id,period_end,metric,kind,amount,basis_id,revision,report_id,published_at,received_at
    #|DEMO,2024-03-31,revenue,YTD,100.01,main,1,d1,2024-04-30T09:00:00+08:00,2024-04-30T09:01:00+08:00
    #|DEMO,2024-06-30,revenue,YTD,250.10,main,1,d2,2024-08-01T15:01:00+08:00,2024-08-01T15:02:00+08:00
  let query : @moonfundamentals.Query = {
    query_id: "sales",
    issuer_id: "DEMO",
    target_period: "2024Q2",
    cutoff: "2024-08-01T15:30:00+08:00",
    policy: "strict",
    metric: "revenue",
    measure: "QUARTER",
  }
  guard @moonfundamentals.Ledger::from_csv(reports) is Ok(db) else {
    fail("invalid reports")
  }
  guard db.lookup(query) is Ok(value) else { fail("invalid query") }
  assert_eq(value.status, "OK")
  guard value.fen is Some(fen) else { fail("no amount") }
  assert_eq(@moonfundamentals.format_yuan(fen), "150.09")
  assert_eq(value.evidence[1].source.report_id, "d1")
  assert_eq(value.evidence[1].operation, "subtract")
}
```

已有两张 CSV 字符串时可以直接批处理。

```mbt check
///|
test "distinguish missing history from a real zero" {
  let reports =
    #|issuer_id,period_end,metric,kind,amount,basis_id,revision,report_id,published_at,received_at
    #|DEMO,2024-09-30,revenue,YTD,0,main,1,d3,2024-10-28,
  let queries =
    #|query_id,issuer_id,target_period,cutoff,policy,metric,measure
    #|lookup,DEMO,2024Q3,2024-11-01,prior_disclosure_day,revenue,QUARTER
  guard @moonfundamentals.reconstruct(reports, queries) is Ok(out) else {
    fail("invalid CSV")
  }
  assert_eq(out.failures, 1)
  assert_true(out.diagnostics.contains("MISSING_PREDECESSOR"))
}
```

## 适用范围

v0.1 处理经标准化的单一数据来源、自然年度、合并定期报告和完整更正版本。调用者须保留历史版本、核实可比性并提供正确的时间证据。若供应商已覆盖历史值，工具无法推回丢失的原始报告。当前版本在内存中处理文件，不含 PDF 解析、行情下载、业绩预告、汇率换算或交易逻辑。

代码采用 Apache-2.0。项目使用 MoonBit 核心库，AI 参与实现、测试和文档。设计参考与原始数据出处见[验证说明](docs/verification.md)及[样例清单](examples/SOURCES.md)。
