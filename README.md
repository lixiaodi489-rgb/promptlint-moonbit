# PromptLint（MoonBit 版）

AI 图片 / 视频生成提示词的结构检查器。用 MoonBit 实现核心逻辑，零第三方依赖，
可在 wasm / native / js 目标运行。

它不评判审美，只查生成前最容易翻车的结构问题：

- **缺结构**：主体 / 场景 / 光影 / 镜头 / 风格 / 负面约束六大部分缺了哪块
（中英双语关键词，适配中文创作者的中英混写提示词）
- **占位没填**：`TODO`、`XXX`、`待填写` 等模板残留（子串去重，不重复报错）
- **括号不配平**：`() [] {} 《》 （） 「」`，含嵌套顺序检查
- **过短 / 过长**：<20 字大概率没写清；>2000 字多数生成器会截断或稀释
- **空泛堆词**：好看 / amazing / good quality 这类词命中 ≥3 个时警告
- **重复堆词**：同一英文词重复 ≥4 次时警告
- **缺规格**：没写画幅 / 时长 / 分辨率（9:16、5秒、1080…）时给提示

每条问题带稳定机器码（如 `missing-section`、`placeholder`）和中文说明，
总分 0–100 并给 A/B/C/D 等级，方便接进自己的提示词工作流做提交前检查。

## 快速开始

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/)（免费）后：

```bash
# 跑内置三个示例（完整提示词 / 弱提示词 / 模板没填完）
moon run cmd/main

# 检查你自己的提示词
moon run cmd/main -- "主体：机甲少女角色，雨夜城市街道场景，霓虹光影，镜头推镜特写，电影级写实风格，9:16 5秒，避免水印不要多余手指"

# 跑测试（wasm 与 native 均可）
moon test
moon test --target native
```

示例输出（真实运行结果）：

```text
PromptLint 报告：得分 100/100（等级 A）
长度：57 字 / 10 词 / 1 行
已有结构：主体 subject、场景 scene、光影 lighting、镜头 camera、风格 style、负面约束 negative
未发现结构问题，可以直接拿去生成。
```

弱提示词 `a beautiful girl, amazing, nice, good quality` 得 42 分（D），
会逐条指出缺失的六个结构部分和空泛词问题。

## 作为库使用

```moonbit
let report = @promptlint.analyze(my_prompt)
if report.score < 75 {
println(@promptlint.format_report(report))
}
```

公开 API（见 `pkg.generated.mbti`）：

| API | 说明 |
| --- | --- |
| `analyze(String) -> Report` | 主入口，返回得分/等级/计数/已有与缺失结构/问题列表 |
| `format_report(Report) -> String` | 渲染为纯文本报告 |
| `contains_ci(String, String) -> Bool` | ASCII 大小写不敏感子串查找（中文精确匹配） |
| `brackets_balanced(String) -> Bool` | 括号配平与嵌套检查 |

## 设计取舍（为什么这样写）

- **纯函数、零依赖**：核心逻辑只用标准库，任何 MoonBit 目标都能跑，
也方便以后移植到网页端做在线检查。
- **关键词而非模型**：结构检查不需要大模型；关键词表双语、可读、可改，
创作者能自己往 `core_sections()` 里加词。
- **扣分制**：错误 −25、警告 −8、提示 −2。占位和括号错误是硬伤，
缺规格只是提醒，所以权重拉开。
- **不做假退出码**：wasm 的 `main` 没有可移植退出码，CLI 只打印报告，
分数在文本里，脚本可 grep；不伪造成功/失败状态。

## 已知限制

- 关键词命中不等于写得好：写了「镜头」二字但没写运镜方式也会算有镜头部分。
它是提交前粗筛，不是质量裁判。
- 中文无空格分词，`token_count` 按标点切分，仅作长度参考。
- 重复词检查只看长度 ≥3 的英文词（中文重复靠空泛词表覆盖一部分）。

## 项目结构

```text
promptlint.mbt 核心库（分析、评分、报告渲染）
promptlint_test.mbt 黑盒测试（14 个用例，只用公开 API）
cmd/main/main.mbt CLI 入口（无参数跑示例，有参数查提示词）
examples/prompts.md 可直接试的示例提示词
```

## 许可证

MIT，见 [LICENSE](LICENSE)。
