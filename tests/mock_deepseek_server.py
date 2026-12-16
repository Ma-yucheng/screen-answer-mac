#!/usr/bin/env python3
"""本地 mock DeepSeek Chat Completions 服务，用于端到端测试（不访问外网）。

用法：python3 tests/mock_deepseek_server.py [port]
环境变量：MOCK_LOG（请求日志 JSONL 路径）、MOCK_DELAY（首包延迟秒数）
"""
import json
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8787
LOG_PATH = os.environ.get("MOCK_LOG", "/tmp/screenanswer-mock-requests.jsonl")
DELAY = float(os.environ.get("MOCK_DELAY", "0.35"))

INITIAL_ANSWER = """## 结论

题目：求定积分 $\\displaystyle \\int_0^1 x^2 \\, dx$ 的值。

**答案：** $\\dfrac{1}{3}$

## 解题步骤

1. 找到被积函数 $x^2$ 的一个原函数：$F(x)=\\dfrac{x^3}{3}$。
2. 代入积分上下限：

$$
\\int_0^1 x^2\\,dx=\\left[\\frac{x^3}{3}\\right]_0^1=\\frac{1}{3}-0=\\frac{1}{3}
$$

3. 因此答案是 $\\boxed{\\dfrac{1}{3}}$。

| 方法 | 结果 | 说明 |
| --- | --- | --- |
| 牛顿-莱布尼茨公式 | $1/3$ | 直接求原函数 |
| 梯形法（$n=1$） | $1/2$ | 只是近似值 |

```python
# 用数值积分验证
x = 1 / 3
print(round(x, 6))  # 0.333333
```

> 注意：这里使用的是**定积分**，不需要加常数 $C$。

<script>window.__mockXSS = 1</script>
"""

FOLLOWUP_ANSWER = """梯形法使用的是直线近似曲线，所以对 $x^2$ 这样的曲线会产生误差。

- 当 $n=1$ 时，梯形把区间 $[0,1]$ 上的 $x^2$ 近似成直线，得到 $\\dfrac{1}{2}$；
- 真实值是 $\\dfrac{1}{3}$，误差为 $\\dfrac{1}{2}-\\dfrac{1}{3}=\\dfrac{1}{6}$；
- 增加分段数 $n$，误差会按 $O(1/n^2)$ 的速度减小。

**所以**：定积分要用原函数计算，梯形法只能给出近似值。
"""

REASONING = "先识别题目是求 x^2 在 0 到 1 上的定积分，再找原函数 x^3/3，代入上下限即可得到 1/3。"

# MOCK_CLEAN=1 时移除 XSS 测试行，得到更适合截图的干净回答。
if os.environ.get("MOCK_CLEAN") == "1":
    INITIAL_ANSWER = INITIAL_ANSWER.replace("<script>window.__mockXSS = 1</script>\n", "")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def _log(self, record):
        try:
            with open(LOG_PATH, "a", encoding="utf-8") as f:
                f.write(json.dumps(record, ensure_ascii=False) + "\n")
        except OSError:
            pass

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body_raw = self.rfile.read(length)
        try:
            body = json.loads(body_raw.decode("utf-8"))
        except Exception:
            self._send_json(400, {"error": {"message": "invalid JSON"}})
            return

        auth = self.headers.get("Authorization", "")
        messages = body.get("messages", [])
        stream = bool(body.get("stream", False))
        last_user = ""
        for m in reversed(messages):
            if m.get("role") == "user":
                content = m.get("content")
                if isinstance(content, str):
                    last_user = content
                elif isinstance(content, list):
                    last_user = " ".join(p.get("text", "") for p in content if p.get("type") == "text")
                break

        images = 0
        for m in messages:
            content = m.get("content")
            if isinstance(content, list):
                images += sum(1 for p in content if p.get("type") == "image_url")

        self._log({
            "time": time.time(),
            "path": self.path,
            "model": body.get("model"),
            "stream": stream,
            "thinking": body.get("thinking"),
            "reasoning_effort": body.get("reasoning_effort"),
            "max_tokens": body.get("max_tokens"),
            "message_count": len(messages),
            "roles": [m.get("role") for m in messages],
            "images": images,
            "last_user": last_user[:500],
            "auth_prefix": auth[:16],
            "has_authorization": auth.startswith("Bearer "),
        })

        if not self.path.endswith("/chat/completions"):
            self._send_json(404, {"error": {"message": "not found"}})
            return
        if not auth.startswith("Bearer "):
            self._send_json(401, {"error": {"message": "missing api key"}})
            return
        if auth.strip() == "Bearer invalid-key":
            self._send_json(401, {"error": {"message": "Authentication Fails, Your api key is invalid"}})
            return

        is_followup = len([m for m in messages if m.get("role") == "assistant"]) > 0
        is_test = "连接成功" in last_user
        if is_test:
            self._send_json(200, {
                "id": "mock-test",
                "object": "chat.completion",
                "model": body.get("model", "deepseek-flash"),
                "choices": [{"index": 0, "message": {"role": "assistant", "content": "连接成功"}, "finish_reason": "stop"}],
            })
            return

        answer = FOLLOWUP_ANSWER if is_followup else INITIAL_ANSWER
        thinking_enabled = (body.get("thinking") or {}).get("type") == "enabled"

        if not stream:
            self._send_json(200, {
                "id": "mock-nonstream",
                "object": "chat.completion",
                "model": body.get("model", "deepseek-flash"),
                "choices": [{
                    "index": 0,
                    "message": {"role": "assistant", "content": answer, "reasoning_content": REASONING if thinking_enabled else ""},
                    "finish_reason": "stop",
                }],
            })
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "keep-alive")
        self.end_headers()

        try:
            time.sleep(DELAY)
            if thinking_enabled:
                for i in range(0, len(REASONING), 8):
                    chunk = {"choices": [{"index": 0, "delta": {"reasoning_content": REASONING[i:i + 8]}}]}
                    self.wfile.write(("data: " + json.dumps(chunk, ensure_ascii=False) + "\n\n").encode("utf-8"))
                    self.wfile.flush()
                    time.sleep(0.03)
            time.sleep(max(0.05, DELAY / 2))
            step = 14
            for i in range(0, len(answer), step):
                chunk = {"choices": [{"index": 0, "delta": {"content": answer[i:i + step]}}]}
                self.wfile.write(("data: " + json.dumps(chunk, ensure_ascii=False) + "\n\n").encode("utf-8"))
                self.wfile.flush()
                time.sleep(0.018)
            self.wfile.write(b"data: [DONE]\n\n")
            self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _send_json(self, status, payload):
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print(f"mock DeepSeek server listening on http://127.0.0.1:{PORT}", flush=True)
    server.serve_forever()
