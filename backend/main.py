# -*- coding: utf-8 -*-
"""《个人事务与作业管家》后端服务。

FastAPI + SQLite（标准库 sqlite3），不依赖 MySQL；提供同步接口、
智能体日志、主题配置、可选 AI 代理，以及森系风格的 /admin 管理后台。

启动：
    python -m uvicorn main:app --host 0.0.0.0 --port 8000
或双击 start_backend.bat。
"""
from __future__ import annotations

import json
import os
import sqlite3
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional

from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, RedirectResponse
from pydantic import BaseModel, Field

BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = Path(os.environ.get("HT_DATA_DIR") or (BASE_DIR.parent / "data"))
DATA_DIR.mkdir(parents=True, exist_ok=True)
DB_PATH = DATA_DIR / "backend.db"
CONFIG_PATH = BASE_DIR / "config.json"

app = FastAPI(title="个人事务与作业管家 后端", version="1.0.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ---------------------------------------------------------------- 数据库

def now_text() -> str:
    return datetime.now().strftime("%Y-%m-%d %H:%M:%S")


def connect() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, timeout=10)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    return conn


SCHEMA = [
    """CREATE TABLE IF NOT EXISTS devices(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT UNIQUE,
        device_name TEXT,
        last_sync TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS synced_tasks(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT,
        task_json TEXT,
        updated_at TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS synced_steps(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT,
        step_json TEXT,
        updated_at TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS synced_materials(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT,
        material_json TEXT,
        updated_at TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS synced_ledgers(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT,
        ledger_json TEXT,
        updated_at TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS synced_files(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT,
        file_json TEXT,
        updated_at TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS agent_logs(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT,
        instruction TEXT,
        tools TEXT,
        result TEXT,
        created_at TEXT
    )""",
    """CREATE TABLE IF NOT EXISTS theme_configs(
        id INTEGER PRIMARY KEY,
        config_json TEXT,
        updated_at TEXT
    )""",
]


def init_db() -> None:
    with connect() as conn:
        for sql in SCHEMA:
            conn.execute(sql)
        conn.execute(
            "INSERT OR IGNORE INTO devices(device_id, device_name, last_sync) VALUES (?,?,?)",
            ("demo-device", "演示设备", now_text()),
        )
        conn.execute(
            "INSERT OR IGNORE INTO theme_configs(id, config_json, updated_at) VALUES (1,?,?)",
            (
                json.dumps(
                    {
                        "theme_id": "sage",
                        "primary_color": "#8FB996",
                        "background_color": "#FAF7F2",
                    },
                    ensure_ascii=False,
                ),
                now_text(),
            ),
        )
        conn.commit()


init_db()


# ---------------------------------------------------------------- 模型

class SyncUpload(BaseModel):
    device_id: str = Field(default="unknown-device")
    device_name: Optional[str] = "我的手机"
    tasks: List[Dict[str, Any]] = Field(default_factory=list)
    steps: List[Dict[str, Any]] = Field(default_factory=list)
    materials: List[Dict[str, Any]] = Field(default_factory=list)
    ledgers: List[Dict[str, Any]] = Field(default_factory=list)
    files: List[Dict[str, Any]] = Field(default_factory=list)
    agent_logs: List[Dict[str, Any]] = Field(default_factory=list)
    theme_config: Optional[Dict[str, Any]] = None


class AgentLogIn(BaseModel):
    device_id: str = "unknown-device"
    instruction: str = ""
    tools: List[Any] = Field(default_factory=list)
    result: str = ""
    created_at: Optional[str] = None


class ThemeIn(BaseModel):
    theme_id: str = "sage"
    primary_color: str = "#8FB996"
    background_color: str = "#FAF7F2"
    config: Optional[Dict[str, Any]] = None


class AiProxyIn(BaseModel):
    messages: List[Dict[str, Any]] = Field(default_factory=list)
    model: str = "qwen-turbo"


def dump(obj: Any) -> str:
    return json.dumps(obj, ensure_ascii=False)


def load(text: Optional[str]) -> Any:
    if not text:
        return {}
    try:
        return json.loads(text)
    except (TypeError, ValueError):
        return {}


# ---------------------------------------------------------------- 基础接口

@app.get("/")
def root() -> Dict[str, Any]:
    return {
        "name": "个人事务与作业管家 后端",
        "admin": "/admin",
        "docs": "/docs",
        "health": "/health",
    }


@app.get("/health")
def health() -> Dict[str, Any]:
    return {"status": "ok", "time": now_text(), "database": str(DB_PATH)}


# ---------------------------------------------------------------- 同步

@app.post("/api/sync/upload")
def sync_upload(payload: SyncUpload) -> Dict[str, Any]:
    ts = now_text()
    device_id = payload.device_id.strip() or "unknown-device"
    with connect() as conn:
        try:
            conn.execute("BEGIN")
            for table in (
                "synced_tasks",
                "synced_steps",
                "synced_materials",
                "synced_ledgers",
                "synced_files",
            ):
                conn.execute(f"DELETE FROM {table} WHERE device_id = ?", (device_id,))
            conn.execute("DELETE FROM agent_logs WHERE device_id = ?", (device_id,))

            for task in payload.tasks:
                conn.execute(
                    "INSERT INTO synced_tasks(device_id, task_json, updated_at) VALUES (?,?,?)",
                    (device_id, dump(task), ts),
                )
            for step in payload.steps:
                conn.execute(
                    "INSERT INTO synced_steps(device_id, step_json, updated_at) VALUES (?,?,?)",
                    (device_id, dump(step), ts),
                )
            for material in payload.materials:
                conn.execute(
                    "INSERT INTO synced_materials(device_id, material_json, updated_at) VALUES (?,?,?)",
                    (device_id, dump(material), ts),
                )
            for ledger in payload.ledgers:
                conn.execute(
                    "INSERT INTO synced_ledgers(device_id, ledger_json, updated_at) VALUES (?,?,?)",
                    (device_id, dump(ledger), ts),
                )
            for file_row in payload.files:
                conn.execute(
                    "INSERT INTO synced_files(device_id, file_json, updated_at) VALUES (?,?,?)",
                    (device_id, dump(file_row), ts),
                )
            for log in payload.agent_logs:
                conn.execute(
                    "INSERT INTO agent_logs(device_id, instruction, tools, result, created_at) "
                    "VALUES (?,?,?,?,?)",
                    (
                        device_id,
                        str(log.get("instruction", "")),
                        dump(log.get("tool_calls", log.get("tools", []))),
                        str(log.get("result_summary", log.get("result", ""))),
                        str(log.get("created_at", ts)),
                    ),
                )

            conn.execute(
                "INSERT INTO devices(device_id, device_name, last_sync) VALUES (?,?,?) "
                "ON CONFLICT(device_id) DO UPDATE SET device_name=excluded.device_name, "
                "last_sync=excluded.last_sync",
                (device_id, payload.device_name or "我的手机", ts),
            )

            if payload.theme_config is not None:
                conn.execute(
                    "INSERT INTO theme_configs(id, config_json, updated_at) VALUES (1,?,?) "
                    "ON CONFLICT(id) DO UPDATE SET config_json=excluded.config_json, "
                    "updated_at=excluded.updated_at",
                    (dump(payload.theme_config), ts),
                )
            conn.commit()
        except Exception as exc:  # noqa: BLE001 - 事务回滚并回传中文错误
            conn.rollback()
            raise HTTPException(status_code=500, detail=f"同步写入失败：{exc}") from exc

    return {
        "status": "ok",
        "device_id": device_id,
        "synced_at": ts,
        "counts": {
            "tasks": len(payload.tasks),
            "steps": len(payload.steps),
            "materials": len(payload.materials),
            "ledgers": len(payload.ledgers),
            "files": len(payload.files),
            "agent_logs": len(payload.agent_logs),
        },
    }


def _rows_of(conn: sqlite3.Connection, table: str, field: str, device_id: str) -> List[Any]:
    rows = conn.execute(
        f"SELECT {field} FROM {table} WHERE device_id = ? ORDER BY id", (device_id,)
    ).fetchall()
    return [load(row[0]) for row in rows]


@app.get("/api/sync/download")
def sync_download(device_id: str = Query(default="")) -> Dict[str, Any]:
    with connect() as conn:
        target = device_id.strip()
        if target:
            row = conn.execute(
                "SELECT device_id FROM devices WHERE device_id = ?", (target,)
            ).fetchone()
            if row is None:
                target = ""
        if not target:
            row = conn.execute(
                "SELECT device_id FROM devices ORDER BY last_sync DESC, id DESC LIMIT 1"
            ).fetchone()
            target = row["device_id"] if row else ""

        if not target:
            return {
                "device_id": device_id,
                "device_name": "",
                "last_sync": "",
                "tasks": [],
                "steps": [],
                "materials": [],
                "ledgers": [],
                "files": [],
                "agent_logs": [],
                "theme_config": {},
            }

        device = conn.execute(
            "SELECT device_id, device_name, last_sync FROM devices WHERE device_id = ?",
            (target,),
        ).fetchone()
        logs = [
            {
                "instruction": log["instruction"],
                "tool_calls": load(log["tools"]),
                "result_summary": log["result"],
                "created_at": log["created_at"],
            }
            for log in conn.execute(
                "SELECT instruction, tools, result, created_at FROM agent_logs "
                "WHERE device_id = ? ORDER BY id DESC",
                (target,),
            ).fetchall()
        ]
        theme_row = conn.execute(
            "SELECT config_json FROM theme_configs WHERE id = 1"
        ).fetchone()
        tasks = _rows_of(conn, "synced_tasks", "task_json", target)
        steps = _rows_of(conn, "synced_steps", "step_json", target)
        materials = _rows_of(conn, "synced_materials", "material_json", target)
        ledgers = _rows_of(conn, "synced_ledgers", "ledger_json", target)
        files = _rows_of(conn, "synced_files", "file_json", target)

    return {
        "device_id": device["device_id"] if device else target,
        "device_name": device["device_name"] if device else "",
        "last_sync": device["last_sync"] if device else "",
        "tasks": tasks,
        "steps": steps,
        "materials": materials,
        "ledgers": ledgers,
        "files": files,
        "agent_logs": logs,
        "theme_config": load(theme_row["config_json"]) if theme_row else {},
    }


# ---------------------------------------------------------------- 智能体日志

@app.post("/api/agent/log")
def agent_log(payload: AgentLogIn) -> Dict[str, Any]:
    ts = payload.created_at or now_text()
    with connect() as conn:
        conn.execute(
            "INSERT INTO agent_logs(device_id, instruction, tools, result, created_at) "
            "VALUES (?,?,?,?,?)",
            (
                payload.device_id,
                payload.instruction,
                dump(payload.tools),
                payload.result,
                ts,
            ),
        )
        conn.execute(
            "INSERT INTO devices(device_id, device_name, last_sync) VALUES (?,?,?) "
            "ON CONFLICT(device_id) DO UPDATE SET last_sync=excluded.last_sync",
            (payload.device_id, "我的手机", ts),
        )
        conn.commit()
    return {"status": "ok", "created_at": ts}


# ---------------------------------------------------------------- 主题

@app.get("/api/theme")
def get_theme() -> Dict[str, Any]:
    with connect() as conn:
        row = conn.execute(
            "SELECT config_json, updated_at FROM theme_configs WHERE id = 1"
        ).fetchone()
    config = load(row["config_json"]) if row else {}
    return {
        "theme_id": config.get("theme_id", "sage"),
        "primary_color": config.get("primary_color", "#8FB996"),
        "background_color": config.get("background_color", "#FAF7F2"),
        "config": config,
        "updated_at": row["updated_at"] if row else "",
    }


@app.post("/api/theme")
def save_theme(payload: ThemeIn) -> Dict[str, Any]:
    config = payload.config or {}
    config.update(
        {
            "theme_id": payload.theme_id,
            "primary_color": payload.primary_color,
            "background_color": payload.background_color,
        }
    )
    ts = now_text()
    with connect() as conn:
        conn.execute(
            "INSERT INTO theme_configs(id, config_json, updated_at) VALUES (1,?,?) "
            "ON CONFLICT(id) DO UPDATE SET config_json=excluded.config_json, "
            "updated_at=excluded.updated_at",
            (dump(config), ts),
        )
        conn.commit()
    return {"status": "ok", "updated_at": ts, "config": config}


# ---------------------------------------------------------------- AI 代理（可选）

def load_api_key() -> str:
    key = os.environ.get("DASHSCOPE_API_KEY", "").strip()
    if key:
        return key
    if CONFIG_PATH.exists():
        try:
            data = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return ""
        return str(data.get("api_key", "")).strip()
    return ""


@app.post("/api/ai/proxy")
def ai_proxy(payload: AiProxyIn) -> Dict[str, Any]:
    key = load_api_key()
    if not key:
        raise HTTPException(
            status_code=400,
            detail=(
                "后端未配置千问密钥：请设置环境变量 DASHSCOPE_API_KEY，"
                "或在 backend/config.json 写入 {\"api_key\": \"sk-xxx\"}；"
                "客户端仍可直接使用本地 lib/secrets.dart。"
            ),
        )
    body = dump(
        {
            "model": payload.model or "qwen-turbo",
            "messages": payload.messages,
        }
    ).encode("utf-8")
    request = urllib.request.Request(
        "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions",
        data=body,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {key}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=25) as response:
            raw = response.read().decode("utf-8")
        return {"status": "ok", "data": json.loads(raw)}
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="ignore")
        raise HTTPException(status_code=502, detail=f"千问接口返回错误：{detail}") from exc
    except (urllib.error.URLError, TimeoutError) as exc:
        raise HTTPException(status_code=504, detail=f"调用千问失败：{exc}") from exc


# ---------------------------------------------------------------- 管理接口

@app.get("/api/admin/stats")
def admin_stats() -> Dict[str, Any]:
    with connect() as conn:
        def count(sql: str, args: tuple = ()) -> int:
            return int(conn.execute(sql, args).fetchone()[0])

        return {
            "devices": count("SELECT COUNT(*) FROM devices"),
            "tasks": count("SELECT COUNT(*) FROM synced_tasks"),
            "agent_logs": count("SELECT COUNT(*) FROM agent_logs"),
            "files": count("SELECT COUNT(*) FROM synced_files"),
            "ledgers": count("SELECT COUNT(*) FROM synced_ledgers"),
            "materials": count("SELECT COUNT(*) FROM synced_materials"),
            "steps": count("SELECT COUNT(*) FROM synced_steps"),
            "updated_at": now_text(),
        }


@app.get("/api/admin/data")
def admin_data() -> Dict[str, Any]:
    with connect() as conn:
        devices = [
            dict(row)
            for row in conn.execute(
                "SELECT id, device_id, device_name, last_sync FROM devices ORDER BY id DESC"
            ).fetchall()
        ]
        tasks = []
        for row in conn.execute(
            "SELECT device_id, task_json, updated_at FROM synced_tasks ORDER BY id DESC LIMIT 200"
        ).fetchall():
            task = load(row["task_json"])
            task["device_id"] = row["device_id"]
            task["updated_at"] = row["updated_at"]
            tasks.append(task)
        logs = [
            {
                "id": row["id"],
                "device_id": row["device_id"],
                "instruction": row["instruction"],
                "tools": load(row["tools"]),
                "result": row["result"],
                "created_at": row["created_at"],
            }
            for row in conn.execute(
                "SELECT id, device_id, instruction, tools, result, created_at "
                "FROM agent_logs ORDER BY id DESC LIMIT 100"
            ).fetchall()
        ]
        theme_row = conn.execute(
            "SELECT config_json, updated_at FROM theme_configs WHERE id = 1"
        ).fetchone()
    return {
        "devices": devices,
        "tasks": tasks,
        "logs": logs,
        "theme": load(theme_row["config_json"]) if theme_row else {},
        "theme_updated_at": theme_row["updated_at"] if theme_row else "",
    }


@app.post("/api/admin/reset")
def admin_reset(confirm: bool = Query(default=False)) -> Dict[str, Any]:
    if not confirm:
        raise HTTPException(status_code=400, detail="需要确认参数 confirm=true 才能清空同步数据")
    with connect() as conn:
        for table in (
            "synced_tasks",
            "synced_steps",
            "synced_materials",
            "synced_ledgers",
            "synced_files",
            "agent_logs",
            "devices",
        ):
            conn.execute(f"DELETE FROM {table}")
        conn.commit()
    return {"status": "ok", "message": "已清空同步数据（主题配置保留）", "time": now_text()}


# ---------------------------------------------------------------- 管理后台页面

ADMIN_HTML = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>个人事务与作业管家 · 管理后台</title>
<style>
  :root {
    --bg: #FAF7F2;
    --card: #FFFDF9;
    --green: #8FB996;
    --green-dark: #6E9C78;
    --text: #2F4F3E;
    --muted: #7C8B80;
    --line: #E8E2D6;
    --warm: #F9E2B0;
    --danger: #C97B7B;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0;
    background: radial-gradient(circle at 12% 8%, #EAF2E6 0, var(--bg) 45%, #F6F1E7 100%);
    color: var(--text);
    font-family: "PingFang SC", "Microsoft YaHei", system-ui, sans-serif;
    min-height: 100vh;
  }
  header {
    padding: 28px 24px 8px;
    max-width: 1180px;
    margin: 0 auto;
  }
  h1 { font-size: 22px; margin: 0 0 6px; letter-spacing: .5px; }
  .sub { color: var(--muted); font-size: 13px; }
  main { max-width: 1180px; margin: 0 auto; padding: 8px 24px 48px; }
  .stats {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(170px, 1fr));
    gap: 14px;
    margin: 18px 0;
  }
  .stat {
    background: var(--card);
    border: 1px solid var(--line);
    border-radius: 18px;
    padding: 16px 18px;
    box-shadow: 0 8px 22px rgba(47, 79, 62, .06);
    transition: transform .2s ease;
  }
  .stat:hover { transform: translateY(-2px); }
  .stat .label { font-size: 12px; color: var(--muted); }
  .stat .value { font-size: 27px; font-weight: 700; margin-top: 6px; }
  .dot {
    display: inline-block; width: 8px; height: 8px; border-radius: 50%;
    background: var(--green); margin-right: 6px;
    animation: breath 1.8s ease-in-out infinite;
  }
  @keyframes breath { 0%,100% { opacity: .4; } 50% { opacity: 1; } }
  .grid { display: grid; grid-template-columns: 1.6fr 1fr; gap: 16px; }
  @media (max-width: 900px) { .grid { grid-template-columns: 1fr; } }
  .panel {
    background: var(--card);
    border: 1px solid var(--line);
    border-radius: 18px;
    padding: 18px;
    box-shadow: 0 8px 22px rgba(47, 79, 62, .06);
    margin-bottom: 16px;
  }
  .panel h2 { font-size: 15px; margin: 0 0 12px; display: flex; align-items: center; gap: 8px; }
  table { width: 100%; border-collapse: collapse; font-size: 12.5px; }
  th, td { text-align: left; padding: 9px 8px; border-bottom: 1px solid var(--line); }
  th { color: var(--muted); font-weight: 600; font-size: 12px; }
  td { color: #40584A; word-break: break-all; }
  .tag {
    display: inline-block; padding: 2px 8px; border-radius: 8px;
    background: #EAF2E6; color: var(--green-dark); font-size: 11px;
  }
  button {
    border: none; border-radius: 12px; padding: 9px 15px;
    font-size: 13px; cursor: pointer; color: #fff; background: var(--green);
    box-shadow: 0 3px 0 var(--green-dark); transition: all .15s ease;
  }
  button:active { transform: translateY(2px); box-shadow: 0 1px 0 var(--green-dark); }
  button.ghost { background: #fff; color: var(--text); box-shadow: none; border: 1px solid var(--line); }
  button.danger { background: var(--danger); box-shadow: 0 3px 0 #A96060; }
  .row { display: flex; gap: 10px; flex-wrap: wrap; align-items: center; }
  input {
    border: 1px solid var(--line); border-radius: 10px; padding: 9px 11px;
    font-size: 13px; color: var(--text); background: #fff; width: 100%;
  }
  label { font-size: 12px; color: var(--muted); display: block; margin: 10px 0 4px; }
  .hint { font-size: 12px; color: var(--muted); margin-top: 10px; line-height: 1.6; }
  .toast {
    position: fixed; left: 50%; bottom: 26px; transform: translateX(-50%) translateY(30px);
    background: var(--text); color: #fff; padding: 10px 18px; border-radius: 12px;
    font-size: 13px; opacity: 0; transition: all .3s ease; pointer-events: none;
  }
  .toast.show { opacity: .95; transform: translateX(-50%) translateY(0); }
  .empty { color: var(--muted); font-size: 12.5px; padding: 10px 0; }
</style>
</head>
<body>
<header>
  <h1>个人事务与作业管家 · 管理后台</h1>
  <div class="sub"><span class="dot"></span>FastAPI + SQLite 本地服务 · <span id="updated">加载中…</span></div>
</header>
<main>
  <div class="stats" id="stats"></div>

  <div class="grid">
    <div>
      <div class="panel">
        <h2>设备同步记录</h2>
        <table>
          <thead><tr><th>设备</th><th>ID</th><th>最近同步</th></tr></thead>
          <tbody id="devices"></tbody>
        </table>
      </div>
      <div class="panel">
        <h2>同步任务</h2>
        <table>
          <thead><tr><th>课程 / 标题</th><th>截止</th><th>状态</th><th>设备</th></tr></thead>
          <tbody id="tasks"></tbody>
        </table>
      </div>
      <div class="panel">
        <h2>智能体日志</h2>
        <table>
          <thead><tr><th>指令</th><th>结果</th><th>时间</th></tr></thead>
          <tbody id="logs"></tbody>
        </table>
      </div>
    </div>

    <div>
      <div class="panel">
        <h2>主题配置</h2>
        <label>主题 ID</label>
        <input id="themeId" placeholder="sage / blue_scrapbook / glow_forest / warm_cream" />
        <label>主色</label>
        <input id="primaryColor" placeholder="#8FB996" />
        <label>背景色</label>
        <input id="bgColor" placeholder="#FAF7F2" />
        <div class="row" style="margin-top:14px">
          <button onclick="saveTheme()">保存主题</button>
          <button class="ghost" onclick="loadAll()">刷新数据</button>
        </div>
        <div class="hint" id="themeHint">保存后客户端可在「后台管理 → 后端服务」拉取远程主题。</div>
      </div>

      <div class="panel">
        <h2>维护</h2>
        <div class="row">
          <button class="danger" onclick="resetData()">清空测试数据</button>
        </div>
        <div class="hint">清空会删除设备、同步任务/步骤/材料/记账/文件与智能体日志，主题配置保留。</div>
      </div>

      <div class="panel">
        <h2>接口速查</h2>
        <div class="hint">
          GET /health<br />
          POST /api/sync/upload<br />
          GET /api/sync/download?device_id=xxx<br />
          POST /api/agent/log<br />
          GET / POST /api/theme<br />
          POST /api/ai/proxy<br />
          GET /api/admin/stats<br />
          GET /api/admin/data<br />
          POST /api/admin/reset
        </div>
      </div>
    </div>
  </div>
</main>
<div class="toast" id="toast"></div>

<script>
const API = '';
let toastTimer = null;

function toast(text, isError) {
  const el = document.getElementById('toast');
  el.textContent = text;
  el.style.background = isError ? '#C97B7B' : '#2F4F3E';
  el.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('show'), 2600);
}

async function getJson(url, options) {
  const res = await fetch(API + url, options);
  if (!res.ok) {
    let detail = '';
    try { detail = (await res.json()).detail || ''; } catch (e) { detail = ''; }
    throw new Error(detail || ('请求失败：' + res.status));
  }
  return res.json();
}

function esc(value) {
  return String(value === undefined || value === null ? '' : value)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

async function loadStats() {
  try {
    const stats = await getJson('/api/admin/stats');
    const cards = [
      ['设备数', stats.devices],
      ['同步任务数', stats.tasks],
      ['智能体日志数', stats.agent_logs],
      ['文件记录数', stats.files],
      ['记账条数', stats.ledgers]
    ];
    document.getElementById('stats').innerHTML = cards.map(function (item) {
      return '<div class="stat"><div class="label">' + item[0] + '</div><div class="value">' + item[1] + '</div></div>';
    }).join('');
    document.getElementById('updated').textContent = '统计时间 ' + stats.updated_at;
  } catch (e) {
    toast(e.message, true);
    document.getElementById('updated').textContent = '后端连接失败';
  }
}

async function loadData() {
  try {
    const data = await getJson('/api/admin/data');
    document.getElementById('devices').innerHTML = data.devices.length
      ? data.devices.map(function (d) {
          return '<tr><td>' + esc(d.device_name) + '</td><td>' + esc(d.device_id) + '</td><td>' + esc(d.last_sync) + '</td></tr>';
        }).join('')
      : '<tr><td colspan="3" class="empty">暂无设备同步记录</td></tr>';

    document.getElementById('tasks').innerHTML = data.tasks.length
      ? data.tasks.map(function (t) {
          const name = (t.course ? t.course + ' · ' : '') + (t.title || '(未命名)');
          return '<tr><td>' + esc(name) + '</td><td>' + esc(t.deadline) + '</td><td><span class="tag">' + esc(t.status || '-') + '</span></td><td>' + esc(t.device_id) + '</td></tr>';
        }).join('')
      : '<tr><td colspan="4" class="empty">暂无同步任务，先在 App 里点“上传同步到后端”</td></tr>';

    document.getElementById('logs').innerHTML = data.logs.length
      ? data.logs.map(function (l) {
          return '<tr><td>' + esc(l.instruction) + '</td><td>' + esc(l.result) + '</td><td>' + esc(l.created_at) + '</td></tr>';
        }).join('')
      : '<tr><td colspan="3" class="empty">暂无智能体日志</td></tr>';

    const theme = data.theme || {};
    document.getElementById('themeId').value = theme.theme_id || 'sage';
    document.getElementById('primaryColor').value = theme.primary_color || '#8FB996';
    document.getElementById('bgColor').value = theme.background_color || '#FAF7F2';
    document.getElementById('themeHint').textContent = data.theme_updated_at
      ? '主题最近保存：' + data.theme_updated_at
      : '尚未保存过主题配置。';
  } catch (e) {
    toast(e.message, true);
  }
}

async function loadAll() {
  await loadStats();
  await loadData();
}

async function saveTheme() {
  try {
    const payload = {
      theme_id: document.getElementById('themeId').value.trim() || 'sage',
      primary_color: document.getElementById('primaryColor').value.trim() || '#8FB996',
      background_color: document.getElementById('bgColor').value.trim() || '#FAF7F2'
    };
    const res = await getJson('/api/theme', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    });
    toast('主题已保存：' + res.updated_at);
    loadData();
  } catch (e) {
    toast(e.message, true);
  }
}

async function resetData() {
  if (!confirm('确定清空所有同步测试数据吗？该操作不可撤销。')) { return; }
  try {
    const res = await getJson('/api/admin/reset?confirm=true', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    toast(res.message);
    loadAll();
  } catch (e) {
    toast(e.message, true);
  }
}

loadAll();
setInterval(loadStats, 20000);
</script>
</body>
</html>
"""


@app.get("/admin", response_class=HTMLResponse)
def admin_page() -> HTMLResponse:
    return HTMLResponse(ADMIN_HTML)


@app.get("/admin/")
def admin_redirect() -> RedirectResponse:
    return RedirectResponse(url="/admin")


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(app, host="0.0.0.0", port=int(os.environ.get("PORT", "8000")))
