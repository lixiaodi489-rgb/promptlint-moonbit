/// PromptLint CLI.
///
/// Usage:
///   moon run cmd/main -- "your prompt here"
///   moon run cmd/main            (runs the built-in demo prompts)
///
/// Exit behaviour: prints the report; the score is in the text so shell
/// scripts can grep it. (MoonBit wasm main has no portable exit code, so
/// we deliberately do not fake one.)

///|
fn demo_prompts() -> Array[(String, String)] {
  [
    (
      "示例1：结构完整的视频提示词",
      "主体：一位穿红色机甲的少女角色站在雨夜城市街道场景中，" +
      "霓虹光影打在湿润地面上形成倒影，镜头缓慢推镜到面部特写，" +
      "电影级写实风格、胶片质感，9:16 竖屏 5秒 1080，" +
      "负面约束：避免多余手指，不要水印，no text",
    ),
    (
      "示例2：太弱的提示词", "a beautiful girl, amazing, nice, good quality",
    ),
    (
      "示例3：模板没填完的提示词", "主体：TODO 待填写，场景：城市街道，风格：电影级（未闭合括号",
    ),
  ]
}

///|
fn main {
  let args = @env.args()
  // args[0] is the program name (verified on the wasm target: running
  // with no user arguments yields exactly one entry). Everything after
  // it is prompt text; no user arguments means demo mode.
  let mut prompt = ""
  let start = 1
  for i in start..<args.length() {
    if prompt.length() > 0 {
      prompt = prompt + " "
    }
    prompt = prompt + args[i]
  }
  if prompt.length() > 0 {
    println(@promptlint.format_report(@promptlint.analyze(prompt)))
  } else {
    for (title, text) in demo_prompts() {
      println("==== " + title + " ====")
      println(text)
      println(@promptlint.format_report(@promptlint.analyze(text)))
    }
  }
}
