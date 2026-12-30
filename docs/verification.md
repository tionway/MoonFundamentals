# 从干净源码验收

从仓库根目录运行。核心库仅依赖随工具链安装的标准库。使用 Native 后端需有本地 C 开发环境，JS 目标需 Node.js。推荐在 macOS 或 Linux 的本地磁盘运行。文件系统必须支持禁止覆盖的目录重命名，输出父目录应已存在。该版本没有验证 Windows。

## 1. 编译和单元测试

```sh
moon version --all
moon check --target all --deny-warn
moon build --target all --deny-warn
moon test --target all
moon test --target all --release
moon info
moon fmt
git diff --exit-code
```

核心包位于 [src/](../src/)，[Native CLI](../src/cmd/main/) 独立成包。源码目录改变后，模块的导入名和构建产物的相对路径保持不变。用 `moon run src/cmd/main --target native -- --help` 检查命令行入口。

核心包包含黑盒、白盒与两个 README 测试。[src/README.mbt.md](../src/README.mbt.md) 是指向根目录文档的符号链接，让示例随核心包参与测试。请在支持符号链接的文件系统上检出，修改文档时只需编辑根目录的 `README.mbt.md`。Native 额外包含文件与参数测试。`moon test --outline` 可列出测试名称。只跑 CLI 的 4 条白盒测试不足以验证实际进程的返回码，请继续执行下一步。

## 2. 用户路径与真实披露

```sh
sh tests/acceptance.sh
```

[验收脚本](../tests/acceptance.sh) 先核实 README 用例已进入测试清单，再构建 Native 发布模式的可执行文件，在新临时目录离线检查 14 个示例查询。逐项比较 `query_id,amount_yuan,status`，核实修订前后两条来源、TTM 的七个加减项和三项预期诊断。脚本同时验证严格模式写完后退出、拒绝覆盖已有目录、错误表头和非法 UTF-8 不产生结果目录。退出时只清理本次临时目录。

独立答案保存在各场景的 `expected.csv`。真实样例采用公司直接披露的单季数值，计算输入只有累计数。[查阅原始材料和使用范围](../examples/SOURCES.md)。故意拒算的三项来自合成数据，避免让实际披露文件承担没有证据的时间假设。

## 3. 随机差分与可选的 Quant Lab 对照

```sh
moon build --target native --release
python3 tests/differential.py --binary _build/native/release/build/cmd/main/main.exe
```

随机差分脚本使用固定种子 20240531。先生成 3 家企业、3 项流量、连续 12 个季度的原始单季真值，保留这些真值计算 TTM 答案。对输入按年累加为 YTD，再交给 CLI 逆算。189 个原始查询通过后，加入 9 行修订、打乱输入，检查修订接收前一秒及接收时的 378 个结果。覆盖负数、零、超出双精度安全整数范围的分值和跨年窗口。Python 仅用标准库，未参与项目的生产计算。

若另有可信任的 Quant Lab 教学项目，可将下方示意路径替换为其根目录，运行可选对照。它会导入该目录的已有 Python 取数函数，使用 Python 3.10 或更新版本。公开验收与 CI 不需要该项目。

```sh
python3 -B scripts/check_quant.py --quant /path/to/quant
```

[对照脚本](../scripts/check_quant.py) 将 61 行教学财务记录映射为 183 个观测，营收和归母净利润按独立单季录入。教学 `available_at` 同时填入两个时钟，只用于该模拟数据。以 2024-03-29、04-30、05-31 三次 15:30 截面检查 10 个标的的净资产、净利 TTM 和营收 TTM，共 90 项。另以四季原值手算核对 A02 在 16:14:59 和 16:15:00 的 6 项边界结果。脚本不会执行训练、策略或课程作业。

## 4. 覆盖率与独立消费项目

在独立检出中进行覆盖率计算。`moon clean` 会清理当前项目本地构建产物，避免不同版本的覆盖率元数据相互干扰。

```sh
moon clean
moon test --target native --enable-coverage
moon coverage report -f full_summary
moon package --list
sh tests/consumer.sh
```

[消费项目检查](../tests/consumer.sh) 需要 `unzip`。脚本打包后解压至临时目录，核对源码路径、文档和两份 API 摘要，并在旁边新建一个空消费模块，通过本地 MoonBit workspace 导入归档中的公开 API，检查负数季度差分、来源记录和批处理。这里验证的是本地归档。正式发布前应确认命名空间和仓库地址，再做注册表预检。上架后还要从新目录通过注册表安装指定版本并重复调用。[MoonBit 打包说明](https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html) · [发布命令](https://docs.moonbitlang.com/en/latest/toolchain/moon/commands.html)

## 5. 设计参考和维护边界

本项目以 MoonBit 独立实现上述数据契约，使用核心库的 CSV、BigInt、JSON、UTF-8 和 Native 文件接口，无额外运行时依赖。可比较的开源项目包括 [Qlib 的 PIT 资料](https://github.com/microsoft/qlib/blob/main/docs/advanced/PIT.rst)、[MoonBitemporal](https://github.com/yyyt0807/MoonBitemporal) 与 [XBRLens](https://github.com/ggbond44439/xbrlens)。核心功能集中在财务期间组合、完整版本选取、拒算与证据输出。该工具无法替代输入来源的历史完整性证明。

当前实现按证券保留内存中的报告版本。每个请求扫描该证券的历史，四季窗口只按需要额外读取每季的前序累计，批处理按请求编号排序。无全市场速度或内存承诺。若语义或格式发生变动，应同步改动契约、独立样例、公开接口摘要、使用者测试和版本说明。
