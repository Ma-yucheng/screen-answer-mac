# 测试与开发说明

这里的测试不需要真实 DeepSeek API Key，也不需要联网。

## 1. 启动 mock DeepSeek 服务

```bash
cd screen-answer
MOCK_LOG=/tmp/screenanswer-mock.jsonl python3 tests/mock_deepseek_server.py 8787
```

- 支持的模型/路径：`POST /chat/completions`，Bearer 鉴权。
- 请求 `Authorization: Bearer invalid-key` 会返回 401，便于测试错误卡片。
- 流式响应包含 `reasoning_content`（当 `thinking.type == "enabled"`）与 `content`，最后以 `data: [DONE]` 结束。
- 回答内容故意包含 Markdown 表格、代码块、`$...$`/`$$...$$` 公式以及一个 `<script>` 测试标记，用来验证渲染与清洗（该标记不会执行）。
- 环境变量：`MOCK_LOG` 请求日志 JSONL；`MOCK_DELAY` 首包延迟；`MOCK_CLEAN=1` 去掉 XSS 测试行。

## 2. 编译并打开演示题目窗口

```bash
swiftc -O tests/demo_question.swift -o tests/demo_question
./tests/demo_question --frame 220 330 700 420
# 可选：--cycle 4 每 4 秒在两道题之间切换，用来测试自动识别
```

演示窗口的内容区域正好位于屏幕点 `(220, 330, 700, 420)`（AppKit 左下角坐标）。

## 3. 以测试模式启动应用

测试模式不读写正式设置/凭据文件，并使用独立的临时数据目录：

```bash
env TMPDIR=/tmp/sa_tmp \
  SA_TEST_MODE=1 \
  SA_API_BASE=http://127.0.0.1:8787 \
  SA_API_KEY=test-key \
  SA_DATA_DIR=/tmp/sa_data \
  SA_DEBUG_LOG=1 \
  SA_FRAME_X=220 SA_FRAME_Y=330 SA_FRAME_W=700 SA_FRAME_H=420 \
  ./build/ScreenAnswer.app/Contents/MacOS/ScreenAnswer --capture-delay 1.8
```

> 直接从终端启动会继承终端（或当前宿主）的屏幕录制权限，适合自动化测试；普通用户从 Finder / `open` 启动时，需要按引导授予「识屏答题」本身的屏幕录制权限。

常用环境变量：

| 变量 | 说明 |
| --- | --- |
| `SA_TEST_MODE=1` | 测试模式；不写正式 UserDefaults/凭据文件；用 `SA_API_KEY`/`SA_API_BASE` 覆盖配置 |
| `SA_API_BASE` / `SA_API_KEY` / `SA_MODEL` | API 配置 |
| `SA_SEND_IMAGES=0` | 仅文字模式（先用本地 OCR，再发文本） |
| `SA_MODE` | `smart` `quick` `detailed` `translate` `summary` `custom` |
| `SA_THINKING` | `off` `low` `high` `max` |
| `SA_OCR_OVERRIDE` | 注入本地 OCR 文本（不依赖 Vision，用于测试文字模式/OCR 条） |
| `SA_ACCENT` / `SA_BORDER_WIDTH` | 识别框主题与线条宽度 |
| `SA_FRAME_X/Y/W/H` | 测试用初始识别框 |
| `SA_AUTO_INTERVAL` / `SA_SENSITIVITY` | 自动识别间隔/灵敏度（`sensitive` `standard` `relaxed`） |
| `SA_SETTINGS_TAB` | 启动时直接定位设置分页（`api` `answer` `frame` `general` `about`） |
| `SA_DEBUG_LOG=1` | 把调试信息打到 stdout |

常用启动参数（放在 `--args` 后或直接传给可执行文件）：

| 参数 | 说明 |
| --- | --- |
| `--capture-delay <秒>` | 启动后延迟自动触发一次识别解答 |
| `--auto` | 启动后自动开启自动识别 |
| `--follow-up "<文字>"` | 第一次回答完成后自动发送一条追问 |
| `--test-connection 1` | 执行一次连接测试，结果写到 `/tmp/screenanswer-connection-test.json` |
| `--load-latest-history 1` | 打开最新一条历史会话 |
| `--expand-panel` | 以放大尺寸打开答案面板 |
| `--open-settings` / `--open-history` / `--show-welcome` | 启动后打开对应窗口 |

## 4. 已执行的验证

以下项目在开发时用上述 mock 服务 + 演示窗口实测（结果记录于项目交付时）：

1. 视觉识别主流程：`--capture-delay 1.8` → mock 收到 `images: 1` 的视觉请求，`thinking: {"type":"enabled"}`、`reasoning_effort: "low"`，答案流式显示；历史记录保存 1 条，OCR 文本写入。
2. 追问：`--follow-up "为什么不用梯形法？"` → 第二次请求的角色序列为 `system,user,assistant,user`，图片仍只在首轮；历史记录 2 轮。
3. 历史会话追问：`--load-latest-history 1 --follow-up ...` → 从磁盘加载历史截图重新发送并完成第 3 轮。
4. 仅文字模式：`SA_SEND_IMAGES=0`（真实 Vision OCR 与 `SA_OCR_OVERRIDE` 两种）→ `images: 0`，用户消息含 OCR 文本；历史条目 `sentImage: false`。
5. 思考强度：`SA_THINKING=off` → `thinking.type == "disabled"`，无 `reasoning_content`；`SA_THINKING=high` → `reasoning_effort == "high"`。
6. 自动识别：静态画面 12 秒只触发 1 次；`--cycle 4` 切换题目后按阈值自动触发后续解答。
7. 错误路径：`SA_API_KEY=invalid-key` → 401 错误卡片；`SA_API_KEY=` → 缺少 Key 卡片；截图与准备界面显示正常。
8. 连接测试：有效 Key 返回「连接成功」；无效 Key 返回中文错误说明与 HTTP 服务端消息。
9. 本地 OCR 子进程：在由 LaunchServices 正常启动的测试应用中，对演示截图识别出题目文字（约 0.5–1 秒）；在受限开发沙盒中即使子进程崩溃，主应用也不会崩溃。
10. 界面：设置 5 个分页、历史窗口、欢迎引导、答案面板（默认/放大/错误/OCR 条）截图检查通过。

发布前如需重新执行，按上面三步启动，并查看 `/tmp/screenanswer-mock.jsonl`、`/tmp/sa_data/history.json` 和截图。
