#!/usr/bin/env python3
"""A deliberately small, real task app for the EC2 troubleshooting lab."""
import json
import os
import sqlite3
import sys
import uuid
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

DB = Path(os.environ.get("DB_PATH", "/var/lib/devops-full-lab/tasks.db"))
LAB_ID = os.environ.get("LAB_ID", "devops-full-lab")
INSTANCE = os.environ.get("LAB_INSTANCE_ID", "unknown")

HTML = r'''<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>DevOps Task Lab</title>
<style>
body{font:17px system-ui,sans-serif;background:#edf1f7;color:#182238;margin:0}main{max-width:760px;margin:35px auto;padding:28px;background:white;border-radius:16px;box-shadow:0 8px 35px #14243b15}h1{margin-top:0}small{color:#526177}.path{background:#eaf5ef;padding:16px;border-radius:10px;margin:22px 0}form{display:flex;gap:10px}input{flex:1;min-width:0;padding:12px;border:1px solid #bbc6d6;border-radius:8px;font:inherit}button{padding:10px 16px;border:0;border-radius:8px;background:#2058c8;color:white;font:inherit;cursor:pointer}li{display:flex;align-items:center;gap:12px;padding:12px 0;border-bottom:1px solid #e4e9f0}li span{flex:1;overflow-wrap:anywhere}.done{text-decoration:line-through;color:#697588}.remove{background:#eef1f6;color:#314059}.status{padding:12px 0;white-space:pre-wrap}.error{color:#b42318}code{background:#f1f4fa;padding:2px 5px}footer{margin-top:24px;font-size:14px;color:#526177}
</style><main>
<h1>DevOps Task Lab</h1><small>A temporary learning app. Use made-up tasks.</small>
<div class="path"><b>Your request's journey</b><br>Browser → AWS load balancer → nginx :8090 → Python app :9000 → SQLite</div>
<div id="status" class="status">Checking the app…</div>
<form id="form"><input id="title" maxlength="120" placeholder="Example: learn how the app works" required><button>Add task</button></form>
<ul id="tasks"></ul><button id="refresh">Refresh</button>
<footer>This lab has one EC2 backend. The load balancer does not make that backend redundant.<br>Health endpoint: <code>/health</code> · Data endpoint: <code>/api/tasks</code></footer>
</main><script>
const status=document.querySelector('#status'), list=document.querySelector('#tasks');
async function api(path, options={}) {const r=await fetch(path,{...options,headers:{'Content-Type':'application/json',...(options.headers||{})}});let data;try{data=await r.json()}catch{throw Error('HTTP '+r.status+' from the web server')}if(!r.ok)throw Error(data.error||('HTTP '+r.status));return data}
function failed(e){status.className='status error';status.textContent=e.message+' — record this error before changing anything.'}
async function refresh(){try{const health=await api('/health');const data=await api('/api/tasks');status.className='status';status.textContent='App: healthy · Database: '+health.database+' · EC2: '+health.instance+' · '+data.tasks.length+' task(s)';list.replaceChildren();for(const t of data.tasks){const li=document.createElement('li'),cb=document.createElement('input'),text=document.createElement('span'),del=document.createElement('button');cb.type='checkbox';cb.style.flex='0';cb.checked=t.done;cb.onchange=async()=>{try{await api('/api/tasks/'+t.id,{method:'PATCH',body:JSON.stringify({done:cb.checked})});await refresh()}catch(e){failed(e)}};text.textContent=t.title;text.className=t.done?'done':'';del.textContent='Remove';del.className='remove';del.onclick=async()=>{try{await api('/api/tasks/'+t.id,{method:'DELETE'});await refresh()}catch(e){failed(e)}};li.append(cb,text,del);list.append(li)}}catch(e){failed(e)}}
document.querySelector('#form').onsubmit=async e=>{e.preventDefault();try{await api('/api/tasks',{method:'POST',body:JSON.stringify({title:document.querySelector('#title').value})});document.querySelector('#title').value='';await refresh()}catch(e){failed(e)}};
document.querySelector('#refresh').onclick=refresh;refresh();
</script></html>'''


def connect():
    conn = sqlite3.connect(DB, timeout=3)
    conn.row_factory = sqlite3.Row
    return conn


class Handler(BaseHTTPRequestHandler):
    server_version = "DevOpsLab/1.0"

    def log_message(self, fmt, *args):
        print(json.dumps({"time": datetime.now(timezone.utc).isoformat(),
                          "request_id": getattr(self, "request_id", "-"),
                          "message": fmt % args}), flush=True)

    def reply(self, code, data, content_type="application/json"):
        body = data.encode() if isinstance(data, str) else json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Lab-App", LAB_ID)
        self.send_header("X-Request-ID", self.request_id)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def payload(self):
        length = int(self.headers.get("Content-Length", "0"))
        if length < 1 or length > 2048:
            raise ValueError("Expected a small JSON body")
        value = json.loads(self.rfile.read(length))
        if not isinstance(value, dict):
            raise ValueError("Expected a JSON object")
        return value

    def dispatch(self):
        self.request_id = self.headers.get("X-Request-ID") or str(uuid.uuid4())
        path = urlsplit(self.path).path
        try:
            if self.command in ("GET", "HEAD") and path == "/":
                return self.reply(200, HTML, "text/html; charset=utf-8")
            if self.command in ("GET", "HEAD") and path == "/health":
                with connect() as db:
                    db.execute("SELECT count(*) FROM tasks").fetchone()
                return self.reply(200, {"status": "healthy", "database": "ok", "instance": INSTANCE, "lab": LAB_ID})
            if path == "/api/tasks" and self.command in ("GET", "HEAD"):
                with connect() as db:
                    rows = db.execute("SELECT id,title,done,created_at FROM tasks ORDER BY id DESC").fetchall()
                return self.reply(200, {"tasks": [dict(r) for r in rows]})
            if path == "/api/tasks" and self.command == "POST":
                value = self.payload().get("title")
                if not isinstance(value, str) or not 1 <= len(value.strip()) <= 120:
                    raise ValueError("Task must contain 1 to 120 characters")
                with connect() as db:
                    result = db.execute("INSERT INTO tasks(title,done,created_at) VALUES (?,0,?)",
                                        (value.strip(), datetime.now(timezone.utc).isoformat()))
                    task_id = result.lastrowid
                return self.reply(201, {"id": task_id})
            if path.startswith("/api/tasks/") and self.command in ("PATCH", "DELETE"):
                task_id = int(path.rsplit("/", 1)[1])
                with connect() as db:
                    if self.command == "DELETE":
                        result = db.execute("DELETE FROM tasks WHERE id=?", (task_id,))
                    else:
                        done = self.payload().get("done")
                        if not isinstance(done, bool):
                            raise ValueError("done must be true or false")
                        result = db.execute("UPDATE tasks SET done=? WHERE id=?", (int(done), task_id))
                    if result.rowcount != 1:
                        return self.reply(404, {"error": "Task not found"})
                return self.reply(200, {"ok": True})
            return self.reply(404, {"error": "Route not found"})
        except (ValueError, json.JSONDecodeError):
            return self.reply(400, {"error": "Invalid request data"})
        except sqlite3.Error as exc:
            self.log_message("database_error: %s", exc)
            return self.reply(503, {"error": "Database unavailable"})
        except Exception as exc:
            self.log_message("application_error: %s", exc)
            return self.reply(500, {"error": "Application error"})

    do_GET = dispatch
    do_HEAD = dispatch
    do_POST = dispatch
    do_PATCH = dispatch
    do_DELETE = dispatch


if __name__ == "__main__":
    DB.parent.mkdir(parents=True, exist_ok=True)
    with connect() as db:
        db.execute("CREATE TABLE IF NOT EXISTS tasks (id INTEGER PRIMARY KEY, title TEXT NOT NULL, done INTEGER NOT NULL, created_at TEXT NOT NULL)")
    print(json.dumps({"event": "started", "listen": "127.0.0.1:9000", "database": str(DB), "lab": LAB_ID}), flush=True)
    ThreadingHTTPServer(("127.0.0.1", 9000), Handler).serve_forever()
