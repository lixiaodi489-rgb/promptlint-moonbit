/// PromptLint: a structural checker for AI image / video generation prompts.
///
/// It does not judge taste. It checks the things that most often make a
/// prompt fail before generation even starts:
///   * missing structural sections (subject / scene / lighting / camera /
///     style / negative constraints),
///   * leftover placeholders (TODO, XXX, 待填写 ...),
///   * unbalanced brackets and quotes,
///   * prompts that are far too short or too long,
///   * vague filler words and heavily repeated tokens,
///   * missing output specs (aspect ratio / duration / resolution).
///
/// Keywords are bilingual (Chinese + English) because most Chinese creators
/// write mixed prompts. All checks are pure functions over `String`, so the
/// library runs on every MoonBit target (wasm, native, js) with no deps.

///|
#derive(Debug, Eq)
pub enum Severity {
  Info
  Warning
  Error
}

///|
#derive(Debug)
pub(all) struct Issue {
  severity : Severity
  /// Stable machine-readable code, e.g. "missing-section".
  code : String
  /// Human-readable explanation (Chinese, aimed at creators).
  message : String
}

///|
#derive(Debug)
pub(all) struct Report {
  /// 0..100, higher is better.
  score : Int32
  /// "A" | "B" | "C" | "D"
  grade : String
  char_count : Int32
  /// Tokens split on whitespace and common CJK / ASCII punctuation.
  token_count : Int32
  line_count : Int32
  present_sections : Array[String]
  missing_sections : Array[String]
  issues : Array[Issue]
}

///|
/// One structural section: display name + bilingual trigger keywords.
priv struct Section {
  name : String
  keywords : Array[String]
}

///|
fn core_sections() -> Array[Section] {
  [
    {
      name: "主体 subject",
      keywords: [
        "主体", "主角", "人物", "角色", "肖像", "subject", "character",
        "protagonist", "portrait",
      ],
    },
    {
      name: "场景 scene",
      keywords: [
        "场景", "背景", "环境", "街道", "森林", "海边", "城市", "scene",
        "background", "environment", "setting", "street", "forest", "beach", "city",
      ],
    },
    {
      name: "光影 lighting",
      keywords: [
        "光影", "光线", "阳光", "逆光", "霓虹", "月光", "烛光", "lighting",
        "sunlight", "backlit", "neon", "golden hour", "moonlight",
      ],
    },
    {
      name: "镜头 camera",
      keywords: [
        "镜头", "运镜", "特写", "推镜", "拉镜", "航拍", "跟拍", "close-up",
        "close up", "camera", "shot", "aerial", "dolly", "tracking",
      ],
    },
    {
      name: "风格 style",
      keywords: [
        "风格", "质感", "电影级", "写实", "动漫", "胶片", "style", "cinematic",
        "photorealistic", "anime", "film grain", "realistic",
      ],
    },
    {
      name: "负面约束 negative",
      keywords: [
        "负面", "避免", "不要", "禁止", "无水印", "negative", "avoid",
        "without", "no watermark", "no text",
      ],
    },
  ]
}

///|
fn spec_keywords() -> Array[String] {
  ["9:16", "16:9", "1:1", "4:3", "1080", "720", "4k", "秒", "fps", "duration"]
}

///|
fn placeholder_keywords() -> Array[String] {
  [
    "todo", "xxx", "待填写", "待填", "占位符", "lorem ipsum", "your prompt here",
  ]
}

///|
fn vague_keywords() -> Array[String] {
  [
    "好看", "漂亮", "美丽", "很棒", "高质量", "amazing", "beautiful",
    "nice", "good quality", "high quality", "stunning", "awesome",
  ]
}

///|
fn to_chars(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for c in s {
    out.push(c)
  }
  out
}

///|
fn lower_ascii(c : Char) -> Char {
  let n = c.to_int()
  if n >= 65 && n <= 90 {
    (n + 32).unsafe_to_char()
  } else {
    c
  }
}

///|
/// ASCII-case-insensitive substring search. Non-ASCII characters (Chinese
/// keywords) must match exactly, which is the behaviour creators expect.
pub fn contains_ci(haystack : String, needle : String) -> Bool {
  let h = to_chars(haystack)
  let n = to_chars(needle)
  if n.length() == 0 {
    return true
  }
  if n.length() > h.length() {
    return false
  }
  for start in 0..<=(h.length() - n.length()) {
    let mut matched = true
    for j in 0..<n.length() {
      if lower_ascii(h[start + j]) != lower_ascii(n[j]) {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn contains_any(text : String, keywords : Array[String]) -> Bool {
  for kw in keywords {
    if contains_ci(text, kw) {
      return true
    }
  }
  false
}

///|
fn count_hits(text : String, keywords : Array[String]) -> Int32 {
  let mut hits = 0
  for kw in keywords {
    if contains_ci(text, kw) {
      hits += 1
    }
  }
  hits
}

///|
/// Brackets () [] {} and CJK book-title marks 《》 must balance and nest in
/// the right order. A stray closing bracket is also unbalanced.
pub fn brackets_balanced(s : String) -> Bool {
  let stack : Array[Char] = []
  for c in s {
    if c == '(' ||
      c == '[' ||
      c == '{' ||
      c == '《' ||
      c == '（' ||
      c == '【' ||
      c == '「' {
      stack.push(c)
    } else if c == ')' ||
      c == ']' ||
      c == '}' ||
      c == '》' ||
      c == '）' ||
      c == '】' ||
      c == '」' {
      if stack.length() == 0 {
        return false
      }
      let open = stack[stack.length() - 1]
      let ok = (open == '(' && c == ')') ||
        (open == '[' && c == ']') ||
        (open == '{' && c == '}') ||
        (open == '《' && c == '》') ||
        (open == '（' && c == '）') ||
        (open == '【' && c == '】') ||
        (open == '「' && c == '」')
      if !ok {
        return false
      }
      stack.pop() |> ignore
    }
  }
  stack.length() == 0
}

///|
fn is_separator(c : Char) -> Bool {
  c == ' ' ||
  c == '\t' ||
  c == '\n' ||
  c == '\r' ||
  c == ',' ||
  c == '，' ||
  c == '。' ||
  c == '、' ||
  c == ';' ||
  c == '；' ||
  c == ':' ||
  c == '：' ||
  c == '|' ||
  c == '/'
}

///|
fn tokens(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut current = ""
  for c in s {
    if is_separator(c) {
      if current.length() > 0 {
        out.push(current)
        current = ""
      }
    } else {
      current = current + c.to_string()
    }
  }
  if current.length() > 0 {
    out.push(current)
  }
  out
}

///|
fn lower_string(s : String) -> String {
  let mut out = ""
  for c in s {
    out = out + lower_ascii(c).to_string()
  }
  out
}

///|
/// Most-repeated ASCII token of length >= 3, with its count.
/// Returns ("", 0) when nothing repeats 4+ times.
fn most_repeated(toks : Array[String]) -> (String, Int32) {
  let mut best = ""
  let mut best_count = 0
  let limit = if toks.length() > 400 { 400 } else { toks.length() }
  for i in 0..<limit {
    let word = lower_string(toks[i])
    if word.length() < 3 {
      continue
    }
    // Only count the first occurrence position to avoid O(n^2) recounts
    // of the same word being reported multiple times.
    let mut seen_before = false
    for k in 0..<i {
      if lower_string(toks[k]) == word {
        seen_before = true
        break
      }
    }
    if seen_before {
      continue
    }
    let mut count = 0
    for j in 0..<limit {
      if lower_string(toks[j]) == word {
        count += 1
      }
    }
    if count > best_count {
      best_count = count
      best = word
    }
  }
  (best, best_count)
}

///|
fn grade_of(score : Int32) -> String {
  if score >= 90 {
    "A"
  } else if score >= 75 {
    "B"
  } else if score >= 60 {
    "C"
  } else {
    "D"
  }
}

///|
fn issue(severity : Severity, code : String, message : String) -> Issue {
  { severity, code, message, }
}

///|
/// Analyse one prompt and return a scored structural report.
pub fn analyze(prompt : String) -> Report {
  let chars = to_chars(prompt)
  let char_count = chars.length()
  let toks = tokens(prompt)
  let mut line_count = 0
  if char_count > 0 {
    line_count = 1
    for c in prompt {
      if c == '\n' {
        line_count += 1
      }
    }
  }
  let issues : Array[Issue] = []
  let present : Array[String] = []
  let missing : Array[String] = []

  // Empty / whitespace-only prompt: nothing else is meaningful.
  if toks.length() == 0 {
    issues.push(
      issue(Error, "empty", "提示词为空，先写清主体再谈风格。"),
    )
    return {
      score: 0,
      grade: "D",
      char_count,
      token_count: 0,
      line_count,
      present_sections: present,
      missing_sections: missing,
      issues,
    }
  }

  // Length sanity. Very short prompts under-specify; very long ones get
  // truncated or diluted by most generators.
  if char_count < 20 {
    issues.push(
      issue(
        Warning,
        "too-short",
        "提示词过短（<20字），主体/场景/光影大概率没写清。",
      ),
    )
  } else if char_count > 2000 {
    issues.push(
      issue(
        Warning,
        "too-long",
        "提示词过长（>2000字），多数生成器会截断或稀释权重，建议拆分。",
      ),
    )
  }

  // Structural sections.
  for section in core_sections() {
    if contains_any(prompt, section.keywords) {
      present.push(section.name)
    } else {
      missing.push(section.name)
      issues.push(
        issue(
          Warning,
          "missing-section",
          "缺少「" +
          section.name +
          "」部分，生成结果容易随机漂移。",
        ),
      )
    }
  }

  // Output specs are optional but save a regeneration round.
  if !contains_any(prompt, spec_keywords()) {
    issues.push(
      issue(
        Info,
        "missing-spec",
        "未写画幅/时长/分辨率规格（如 9:16、5秒、1080），生成后可能要裁切。",
      ),
    )
  }

  // Leftover placeholders from a template. A keyword that is a substring
  // of another matched keyword (待填 inside 待填写) is reported once.
  let matched_placeholders : Array[String] = []
  for kw in placeholder_keywords() {
    if contains_ci(prompt, kw) {
      matched_placeholders.push(kw)
    }
  }
  for kw in matched_placeholders {
    let mut shadowed = false
    for other in matched_placeholders {
      if other != kw && contains_ci(other, kw) {
        shadowed = true
      }
    }
    if !shadowed {
      issues.push(
        issue(
          Error,
          "placeholder",
          "发现未填写的占位内容「" +
          kw +
          "」，提交生成前必须替换。",
        ),
      )
    }
  }

  // Bracket balance.
  if !brackets_balanced(prompt) {
    issues.push(
      issue(
        Error,
        "unbalanced-brackets",
        "括号不配平（() [] {} 《》 （） 【】），权重语法可能被生成器误读。",
      ),
    )
  }

  // Vague filler: a couple is fine, a pile means no concrete description.
  let vague = count_hits(prompt, vague_keywords())
  if vague >= 3 {
    issues.push(
      issue(
        Warning,
        "vague-words",
        "空泛形容词过多（命中 " +
        vague.to_string() +
        " 个，如好看/amazing），换成具体的光影、材质、动作描述。",
      ),
    )
  }

  // Token repetition (keyword stuffing).
  let (word, count) = most_repeated(toks)
  if count >= 4 {
    issues.push(
      issue(
        Warning,
        "repeated-token",
        "词「" +
        word +
        "」重复 " +
        count.to_string() +
        " 次，堆词不等于加权重，建议删减。",
      ),
    )
  }

  // Score: errors hurt most, info barely.
  let mut score = 100
  for it in issues {
    match it.severity {
      Error => score -= 25
      Warning => score -= 8
      Info => score -= 2
    }
  }
  if score < 0 {
    score = 0
  }
  {
    score,
    grade: grade_of(score),
    char_count,
    token_count: toks.length(),
    line_count,
    present_sections: present,
    missing_sections: missing,
    issues,
  }
}

///|
fn join(items : Array[String], sep : String) -> String {
  let mut out = ""
  for i in 0..<items.length() {
    if i > 0 {
      out = out + sep
    }
    out = out + items[i]
  }
  out
}

///|
fn severity_label(s : Severity) -> String {
  match s {
    Error => "错误"
    Warning => "警告"
    Info => "提示"
  }
}

///|
/// Render a report as plain text (terminal / log friendly).
pub fn format_report(report : Report) -> String {
  let mut out = "PromptLint 报告：得分 " +
    report.score.to_string() +
    "/100（等级 " +
    report.grade +
    "）\n"
  out = out +
    "长度：" +
    report.char_count.to_string() +
    " 字 / " +
    report.token_count.to_string() +
    " 词 / " +
    report.line_count.to_string() +
    " 行\n"
  out = out + "已有结构：" + join(report.present_sections, "、") + "\n"
  if report.missing_sections.length() > 0 {
    out = out + "缺失结构：" + join(report.missing_sections, "、") + "\n"
  }
  if report.issues.length() == 0 {
    out = out + "未发现结构问题，可以直接拿去生成。\n"
  } else {
    for it in report.issues {
      out = out +
        "[" +
        severity_label(it.severity) +
        "] " +
        it.code +
        "：" +
        it.message +
        "\n"
    }
  }
  out
}
