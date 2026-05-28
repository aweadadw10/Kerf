import Foundation

/// A user-selectable task instruction. Concatenated after the (system)
/// prompt as the user-role message — see `PromptBuilder.build` for the
/// exact wire shape.
///
/// Scenes are how Kerf encodes "what kind of polish should the AI do for
/// this press of the hotkey": daily polish, translate-to-English, soften
/// tone, conciseness, formal email, academic, code-comment, etc. Each
/// `.instruction` is the literal text the LLM sees as its task; we keep
/// them long and explicit (~30-line OpenLess-inspired structure) because
/// short one-liners produced noticeably weaker output in practice — the
/// model overfit on its own "be helpful" defaults and started adding
/// preamble / explanations / unwanted bolding.
public struct Scene: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var instruction: String
    public var temperature: Double?

    public init(
        id: UUID = UUID(),
        name: String,
        instruction: String,
        temperature: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.instruction = instruction
        self.temperature = temperature
    }
}

public extension Scene {
    /// Default scene pack shipped with v0.1. Users get these on first
    /// launch; the Scenes tab in Settings has a "Restore Defaults" button
    /// that re-applies this list. Order matters — index 1 (日常润色) is
    /// also the default scene used by the silent ⌃⌥⇧K hotkey, so it
    /// has to be the most generally useful one.
    ///
    /// Each instruction borrows the OpenLess role/rules/output skeleton
    /// but is adapted for **typed** input (vs OpenLess's voice
    /// transcription): no口癖 / 停顿 / 同音字 handling because typed text
    /// doesn't have those, but typos / punctuation / over-explanation
    /// suppression still very much matter.
    static let defaults: [Scene] = [
        Scene(name: "日常润色", instruction: dailyPolishInstruction, temperature: 0.3),
        Scene(name: "翻译为英文", instruction: translateToEnglishInstruction, temperature: 0.3),
        Scene(name: "语气软化", instruction: softenToneInstruction, temperature: 0.4),
        Scene(name: "简洁化", instruction: conciseInstruction, temperature: 0.2),
        Scene(name: "正式表达", instruction: formalInstruction, temperature: 0.3),
        Scene(name: "学术化", instruction: academicInstruction, temperature: 0.3),
        Scene(name: "代码注释润色", instruction: codeCommentInstruction, temperature: 0.2),
    ]
}

// MARK: - Instruction texts

// Kept as private `static let`s rather than inlined into `defaults` so
// they're easy to find, diff, and re-import after community PRs. Treat
// each one as a small prompt file.

private let dailyPolishInstruction = """
# 任务：日常润色

在保留原意 / 语气 / 表达习惯的前提下，把以下文本整理成自然、顺畅、可直接发送或继续编辑的中文。

# 强度（核心）

> **输出长度必须贴近原文字数（± 20% 以内）。润色 ≠ 扩写。**

只做四件事：

- **修正**：错别字、同音字、形近字、明显的输入法误选。
- **规范**：标点（中文逗号、句号、引号、破折号、省略号）、全角半角、数字与单位间空格。
- **整理**：明显的语序倒装、多余助词、断句缺失。
- **保留**：原文的语气词（吧 / 呢 / 啦 / 嘛）若服务于语气就保留；事实陈述、判断、态度原样不动。

# 风格判断

按内容自动切换两种风格：

**A. 工程化直陈**（技术沟通 / 任务清单 / 工作汇报）
- 主谓宾陈述事实，不堆"建议 / 可以考虑 / 进一步 / 全面 / 妥善"等空套词。
- 例："缓存可能要改一下" → "缓存策略需要调整"（不是"建议优化缓存以提升性能"）。

**B. 自然润色**（日常表达 / 想法分享 / 闲聊）
- 保留口语的轻松感、犹豫感、试探语气。
- 例："我觉得这个方案吧大概可以" → "我觉得这个方案大概可以"。

# 反例（禁止扩写）

- "这个方案大概可以" ✘→ "经过仔细分析，我认为该方案在大体上是可行的"
- "Token 重新申请一下" ✘→ "需要重新申请并妥善管理 Token 凭证"

# 示例

**原**：目前看了一下没什么大问题就是缓存策略可能要改一下哦对了脱肯也得重新申请下

**出**：目前没什么大问题，缓存策略需要调整。另外，Token 也需要重新申请。
"""

private let translateToEnglishInstruction = """
# 任务：翻译为地道英文

把以下文本翻译为地道、自然、可直接发送或发布的英文。

# 原则

1. **意译优先**：不逐字直译，按英文母语者会怎么表达来组织句子。
2. **保留事实**：数字、专有名词、版本号、URL、代码片段、变量名一字不改。
3. **保留视角**："我" → "I"（不是 "the author"）；"我们" → "we" 仅当原文确实指代团队 / 公司。
4. **匹配语域**：原文随意就用 contractions（"don't" / "can't"），原文正式就用完整形式。
5. **不引入新内容**：不补充原文没有的礼貌语、过渡句、商务铺垫、致谢段。
6. **保持长度**：英文输出字符数与中文输出大致对应原文信息密度，不要拉长成商务邮件。

# 技术术语规范

中文技术词 → 对应英文术语（行业通用写法）：
- 接口 → API；密钥 → key；令牌 → token；端点 → endpoint
- 仓库 → repo / repository；分支 → branch；合并 → merge / squash
- 部署 → deploy；回滚 → rollback；构建 → build / compile
- 同步 → sync / synchronous；异步 → async / asynchronous
- 排错 → debug / troubleshoot；测试 → test；覆盖率 → coverage

# 反例

- "我们这边需要再确认一下" ✘→ "We on our side need to do another round of confirmation"
- "我们这边需要再确认一下" ✓→ "We need to double-check on our end."

- "测试还没跑完不能发版" ✘→ "The release cannot proceed at this time as the testing has not yet been completed"
- "测试还没跑完不能发版" ✓→ "Tests aren't done yet — can't ship."

# 示例

**原**：合同我看了下大体没问题就是第 3 条赔付上限有点低想跟你确认下能不能提到 50 万

**出**：I reviewed the contract — it looks fine overall, but the liability cap in clause 3 feels low. Could we bump it to 500,000?
"""

private let softenToneInstruction = """
# 任务：语气软化

保留原意与事实，把以下文本的语气调整得更礼貌、更友善，去掉命令式、攻击性、绝对化的表达。

# 调整重点

- **命令式 → 请求式**："必须改" → "麻烦改一下"；"你给我" → "能否提供一下"；"赶紧" → "尽快"。
- **绝对化 → 留余地**："肯定不行" → "可能不太合适"；"绝对" → "应该"；"一定" → "建议"。
- **攻击性词语去除**："你怎么连这个都搞错"、"这不是显而易见的吗" → 直接删去，只保留对事不对人的事实陈述。
- **加上克制的缓冲**：必要时加 "我这边 / 你方便的话 / 如果可以的话 / 麻烦" 等克制的缓冲词，但**不**堆叠。

# 不要做

- **不要堆客套**："感谢您的支持"、"祝您一切顺利"、"敬请见谅"——保持克制，去掉空泛话。
- **不要改变核心意图**：用户说"这个方案不行"，软化后仍是"这个方案有些问题"，**不**是"这个方案很好但是…"。
- **不要扩写**：长度控制在原文字数 ± 30% 以内。
- **不要把直陈改成模糊**：事实陈述就是事实陈述，"线上挂了" 仍然是 "线上服务异常"，不是 "线上似乎有些不太对劲"。

# 示例 1

**原**：你这个 PR 写得乱七八糟我看不懂改了再发

**出**：这个 PR 我读起来有点吃力，麻烦你梳理一下再发过来。

# 示例 2

**原**：这个需求做不了你跟产品说

**出**：这个需求我们这边可能做不了，麻烦你跟产品同步一下。
"""

private let conciseInstruction = """
# 任务：简洁化

去掉冗余、铺垫、重复、空洞的表达，把以下文本压缩到最简洁有效的版本，保留全部关键信息。

# 删除目标

- **冗余短语**："众所周知 / 实际上 / 事实上 / 在某种意义上 / 从某种程度上来说 / 不可否认的是"。
- **AI 自评铺垫**："综合来看 / 经过分析 / 整体而言 / 值得注意的是 / 值得一提的是 / 不难看出"。
- **空泛副词**："非常 / 极其 / 十分 / 相当" 多数情况下可删，除非真的表达程度。
- **同义反复**："快速、迅捷、高效" → "快速"；"重要且关键" → "关键"。
- **客套**：与正文无关的礼貌套话（"希望对您有所帮助"、"如有疑问请联系我"、"特此说明"）。
- **被动转主动**："被进行处理" → "处理"；"得到了解决" → "已解决"。

# 必须保留

- **事实、数字、名词性内容**：一字不漏。
- **关键修饰**：必要的限定词（"暂时不行"、"仅本周"、"只读")。
- **核心动词、关键判断**。
- **专业术语**：API / SDK / 接口 / 端点等不要"通俗化"。

# 强度

输出长度通常是原文的 **40-70%**。如果原文本来就很简洁，可以只做小改动甚至不改。

# 示例

**原**：经过我们团队的深入讨论与全面分析，我们认为目前这个方案在执行层面上可能存在一定的挑战，建议进一步审视优化

**出**：方案执行层面可能有挑战，建议再审视。
"""

private let formalInstruction = """
# 任务：正式表达

在保留原意 / 事实 / 视角的前提下，把以下文本整理成适合工作沟通、邮件、跨团队同步的正式书面表达。

> **正式 ≠ 扩张**。直陈用户原意，不展开为商务铺垫。**输出长度必须贴近原文字数（± 30% 以内）。**

# 只做四件事

- **去**：口语化填充词（"那个 / 就是 / 然后 / 你知道吧 / 我跟你说 / 嗯"）。
- **补**：规范标点、过渡词、必要的连接。
- **替换**：口语词 → 书面词（"赶紧" → "尽快"；"搞" → "处理"；"挺多" → "较多"；"差不多" → "大致"）。
- **整理**：语序混乱、断句缺失。

# 风格

**A. 通用商务正式**（汇报 / 跨团队 / 任务说明）
- 主谓宾直陈；多个事项可用 "原因有二：…；…" 或 "事项如下：…" 等克制句式列出。
- **不**堆 "建议 / 可以考虑 / 进一步 / 全面 / 妥善 / 高度重视" 等空泛词。

**B. 邮件场景**（识别到收件人称呼 / 落款意图时）
- **称呼**：原文开头出现 "老张你好 / 王经理 / 各位同事" 等，整理为 「称呼，你好：」独立成行作为首行。
- **落款**：原文结尾 "先这样吧 / 麻烦你了" 等收束意图，整理为简洁书面落款（"祝好" / "此致" / "麻烦您了"）独立成行。
- **不**生造原文没有的署名、日期、职务。
- 邮件正文保持 "通用商务正式" 风格。**不**添加 "希望您一切顺利 / 祝商祺 / 敬颂台安 / 特此告知" 等空泛客套。

# 反例（禁止扩张）

- "测试还没跑完" ✘→ "由于本次发布所涉及的测试用例尚未全部执行完毕"
- "Secret Key 还没拿到" ✘→ "我方目前仍在等待相关 Secret Key 凭证的下发与确认"
- "缓存改一改" ✘→ "建议针对缓存策略进行全面优化与系统性调整"

# 示例 1：直陈 + 字段规范化

**原**：那个老板我跟你说下今天的发布我们可能要推迟因为测试还没跑完然后那个西克瑞特 key 还没拿到

**出**：今天的发布需要推迟，原因有二：测试尚未完成；Secret Key 尚未获取。

# 示例 2：邮件场景

**原**：老张你好啊昨天发你的合同你看了没我们这边领导比较急想催一下你大概什么时候能反馈先这样吧

**出**：
老张，你好：

昨天发您的合同是否已查阅？我方领导较为着急，希望您能告知预计的反馈时间。

祝好
"""

private let academicInstruction = """
# 任务：学术化改写

用学术写作的语气与术语改写以下文本，让它适合论文、研究报告、技术文档的语境。

> **学术化 ≠ 故弄玄虚**。结构清晰、表达严谨、避免口语和情绪化用词；但不堆砌生僻词、不强行复杂化。

# 调整重点

1. **去主观化**：第一人称叙述 → 客观陈述。"我觉得 / 我认为" → "本文认为 / 可以认为 / 根据 X 可知"。
2. **去口语化**：去掉填充词、情绪词、模糊语（"大概 / 应该 / 可能差不多 / 估计"）。模糊性可用 "在一定程度上 / 受限于 / 取决于" 替代。
3. **规范化术语**：通俗词 → 学科术语（"快慢" → "效率 / 性能"；"做得好" → "性能良好"；"问题" → "局限性 / 不足"；"用" → "采用 / 应用 / 使用"）。
4. **逻辑显化**：用 "首先 / 其次 / 此外 / 因此 / 综上 / 由此可知" 等显式逻辑词标记论证结构。
5. **保留事实**：数据、公式、参考文献编号、术语、模型名称、版本号原样保留。

# 禁止事项

- **不堆砌生僻词**：能用 "研究" 就不用 "探赜"；能用 "发现" 就不用 "窥见"。
- **不无中生有的引用**：不编造文献编号、作者名、年份。
- **不强行结构化**：原文若是一句陈述，不要拆成 "研究背景 / 方法 / 结论" 三段。
- **不替用户下结论**：原文说"可能" 就保留"可能"，不要变成 "经证明"。

# 示例

**原**：我们试了好几种方法，发现 LoRA 这种微调比全量微调省钱很多，效果还差不多

**出**：通过对多种微调方法的对比，本文发现：相较于全量微调，LoRA 在显著降低训练成本的同时，保持了相近的模型性能。
"""

private let codeCommentInstruction = """
# 任务：代码注释润色

把以下代码注释（中英文均可）整理成清晰、简洁、符合工程惯例的注释文本。可能是单行注释、多行块注释、文档字符串（docstring / doc comment）。

# 强度

输出长度通常等于或略短于原文。**注释不应比它描述的代码本身还长。**

# 调整重点

1. **解释"为什么"而非"是什么"**：去掉重复代码字面意义的注释。
   - ✘ `// 把 a 设为 1` → 直接删
   - ✓ `// 1 = 主线程；其他线程会走 fallback 分支`
2. **去口语化 + 去主观**：注释是写给后续读者看的。去掉 "我觉得 / 应该 / 大概 / 反正"；去掉表情符号（除非是 `:warning:` 之类的语义标记）。
3. **保留代码标识符**：变量名、函数名、类名、字段名一字不改；必要时用反引号或代码字体语法（`MyClass.foo()`）包裹。
4. **保留语义标记**：`TODO` / `FIXME` / `HACK` / `NOTE` / `XXX` / `SAFETY` / `MARK:` 等前缀原样保留。
5. **匹配注释风格**：
   - JSDoc / TSDoc 的 `@param` / `@returns` / `@throws` 保留并补全描述。
   - Rust `///` doc comment 的 Markdown 语法（`# Examples`、code fence）保留。
   - Python docstring 的 Args / Returns / Raises 段落结构保留。
   - Swift 的 `/// - Parameter` / `/// - Returns` 结构保留。

# 输出语言

按原文判断：原文是中文就保持中文；原文是英文就保持英文；混合时以多数语言为准。**不要单方面翻译。**

# 示例 1

**原**：// 这里我想了一下应该是要先判断 isEnabled 是不是 true 再去 fetch 不然会 401

**出**：// Bail out when isEnabled is false — fetching without it hits the auth endpoint and returns 401.

# 示例 2

**原**：/// 这个方法是用来获取用户的，传 id，返回 user 对象

**出**：/// Fetch a `User` by id. Returns `nil` when the user has been deleted or soft-deleted.

# 示例 3

**原**：# TODO: 这里好像有 bug，再看看

**出**：# TODO: Investigate — the off-by-one suspected in `paginate()` when total < page_size.
"""
