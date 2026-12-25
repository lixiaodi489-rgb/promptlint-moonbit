/// Blackbox tests: only the public API is used, exactly like a downstream
/// user of the library would.

///|
fn has_code(report : @promptlint.Report, code : String) -> Bool {
  for it in report.issues {
    if it.code == code {
      return true
    }
  }
  false
}

///|
fn good_prompt() -> String {
  "主体：一位穿红色机甲的少女角色站在雨夜城市街道场景中，" +
  "霓虹光影打在湿润地面上形成倒影，镜头缓慢推镜到面部特写，" +
  "电影级写实风格、胶片质感，9:16 竖屏 5秒 1080，" +
  "负面约束：避免多余手指，不要水印，no text"
}

///|
test "empty prompt scores zero" {
  let r = @promptlint.analyze("")
  assert_eq(r.score, 0)
  assert_eq(r.grade, "D")
  assert_true(has_code(r, "empty"))
}

///|
test "whitespace-only prompt is empty" {
  let r = @promptlint.analyze("   \n\t  ")
  assert_eq(r.score, 0)
  assert_true(has_code(r, "empty"))
}

///|
test "complete bilingual prompt has no missing section" {
  let r = @promptlint.analyze(good_prompt())
  assert_eq(r.missing_sections.length(), 0)
  assert_eq(r.present_sections.length(), 6)
  assert_true(r.score >= 90)
  assert_eq(r.grade, "A")
}

///|
test "weak prompt misses sections and scores low" {
  let r = @promptlint.analyze("a girl")
  assert_true(has_code(r, "too-short"))
  assert_true(has_code(r, "missing-section"))
  assert_true(r.score < 60)
}

///|
test "english-only complete prompt passes sections" {
  let p = "subject: a robot character in a forest scene at dawn, " +
    "golden hour lighting through the trees, slow dolly camera shot, " +
    "cinematic photorealistic style, 16:9, negative: avoid blur, no watermark"
  let r = @promptlint.analyze(p)
  assert_eq(r.missing_sections.length(), 0)
  assert_true(r.score >= 90)
}

///|
test "placeholder is an error" {
  let r = @promptlint.analyze(good_prompt() + "，TODO 待填写")
  assert_true(has_code(r, "placeholder"))
  assert_true(r.score <= 75)
  // 待填 is a substring of 待填写 and must not double-report:
  // exactly two placeholder issues (todo + 待填写).
  let mut placeholders = 0
  for it in r.issues {
    if it.code == "placeholder" {
      placeholders += 1
    }
  }
  assert_eq(placeholders, 2)
}

///|
test "unbalanced brackets are an error" {
  let r = @promptlint.analyze(good_prompt() + "（未闭合")
  assert_true(has_code(r, "unbalanced-brackets"))
}

///|
test "contains_ci is ascii case-insensitive" {
  assert_true(@promptlint.contains_ci("Cinematic Style", "cinematic"))
  assert_true(@promptlint.contains_ci("cinematic", "CINEMATIC"))
  assert_true(!@promptlint.contains_ci("cinematic", "anime"))
  assert_true(@promptlint.contains_ci("电影级质感", "质感"))
  assert_true(@promptlint.contains_ci("abc", ""))
  assert_true(!@promptlint.contains_ci("ab", "abc"))
}

///|
test "brackets_balanced handles nesting and cjk marks" {
  assert_true(@promptlint.brackets_balanced("(a[b]{c})《标题》"))
  assert_true(@promptlint.brackets_balanced("没有括号"))
  assert_true(!@promptlint.brackets_balanced("(a]"))
  assert_true(!@promptlint.brackets_balanced("a)"))
  assert_true(!@promptlint.brackets_balanced("《标题"))
  assert_true(
    @promptlint.brackets_balanced("（全角）【括号】「引号」"),
  )
  assert_true(!@promptlint.brackets_balanced("（全角未闭合"))
}

///|
test "vague filler pile is flagged" {
  let p = "主体人物在城市街道场景，阳光光线，镜头特写，写实风格，" +
    "避免水印，9:16，好看 漂亮 美丽 amazing beautiful stunning"
  let r = @promptlint.analyze(p)
  assert_true(has_code(r, "vague-words"))
}

///|
test "repeated token stuffing is flagged" {
  let p = "subject character city scene sunlight camera cinematic style " +
    "avoid watermark 16:9 dragon dragon dragon dragon dragon"
  let r = @promptlint.analyze(p)
  assert_true(has_code(r, "repeated-token"))
}

///|
test "missing spec is only info level" {
  let p = "主体：少女角色，城市街道场景，霓虹光影，镜头特写推镜，" +
    "电影级写实风格，避免水印不要多余手指"
  let r = @promptlint.analyze(p)
  assert_true(has_code(r, "missing-spec"))
  // 100 - 2 (info) = 98, still grade A.
  assert_eq(r.score, 98)
  assert_eq(r.grade, "A")
}

///|
test "counts are reported" {
  let r = @promptlint.analyze("one two\nthree")
  assert_eq(r.line_count, 2)
  assert_eq(r.token_count, 3)
  assert_eq(r.char_count, 13)
}

///|
test "format_report mentions score and grade" {
  let text = @promptlint.format_report(@promptlint.analyze(good_prompt()))
  assert_true(@promptlint.contains_ci(text, "PromptLint"))
  assert_true(@promptlint.contains_ci(text, "/100"))
  assert_true(@promptlint.contains_ci(text, "已有结构"))
}
