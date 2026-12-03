namespace App.Frontend

def indexHtml : String := r###"<!DOCTYPE html>
<html lang="ja">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Lean 4 + SQLite 証明付きバリデーション CRUD アプリ</title>
  <style>
    :root {
      --bg: #0f172a;
      --panel: #1e293b;
      --panel-2: #0b1220;
      --border: #334155;
      --text: #e2e8f0;
      --muted: #94a3b8;
      --accent: #38bdf8;
      --accent-hover: #0ea5e9;
      --ok: #22c55e;
      --warn: #f59e0b;
      --danger: #ef4444;
      --purple: #a78bfa;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Hiragino Sans", "Noto Sans JP", sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.55;
    }
    header {
      border-bottom: 1px solid var(--border);
      background: rgba(15, 23, 42, 0.9);
      backdrop-filter: blur(8px);
      position: sticky;
      top: 0;
      z-index: 10;
    }
    .header-inner {
      max-width: 1120px;
      margin: 0 auto;
      padding: 1rem 1.25rem;
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 1rem;
      flex-wrap: wrap;
    }
    h1 {
      margin: 0;
      font-size: 1.25rem;
      display: flex;
      align-items: center;
      gap: 0.6rem;
    }
    .badge {
      display: inline-flex;
      align-items: center;
      gap: 0.3rem;
      padding: 0.2rem 0.55rem;
      border-radius: 999px;
      font-size: 0.75rem;
      font-weight: 600;
      background: rgba(56, 189, 248, 0.15);
      color: var(--accent);
      border: 1px solid rgba(56, 189, 248, 0.35);
    }
    .badge.ok {
      background: rgba(34, 197, 94, 0.15);
      color: #86efac;
      border-color: rgba(34, 197, 94, 0.35);
    }
    .badge.warn {
      background: rgba(245, 158, 11, 0.15);
      color: #fcd34d;
      border-color: rgba(245, 158, 11, 0.35);
    }
    .badge.purple {
      background: rgba(167, 139, 250, 0.15);
      color: #ddd6fe;
      border-color: rgba(167, 139, 250, 0.35);
    }
    main {
      max-width: 1120px;
      margin: 1.5rem auto 3rem;
      padding: 0 1.25rem;
      display: grid;
      grid-template-columns: minmax(0, 1.65fr) minmax(300px, 1fr);
      gap: 1.5rem;
      align-items: start;
    }
    @media (max-width: 880px) {
      main { grid-template-columns: 1fr; }
    }
    .card {
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 1.25rem;
      margin-bottom: 1.25rem;
    }
    .card h2 {
      margin: 0 0 0.85rem;
      font-size: 1.05rem;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 0.5rem;
    }
    label {
      display: block;
      font-size: 0.85rem;
      color: var(--muted);
      margin-bottom: 0.3rem;
      font-weight: 600;
    }
    input[type="text"], input[type="number"], textarea, select {
      width: 100%;
      background: var(--panel-2);
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 0.55rem 0.75rem;
      font: inherit;
      margin-bottom: 0.8rem;
    }
    input:focus, textarea:focus, select:focus {
      outline: none;
      border-color: var(--accent);
    }
    textarea { min-height: 76px; resize: vertical; }
    .row {
      display: grid;
      grid-template-columns: 1fr 140px;
      gap: 0.85rem;
    }
    button {
      font: inherit;
      cursor: pointer;
      border-radius: 8px;
      border: 1px solid transparent;
      padding: 0.5rem 0.9rem;
      font-weight: 600;
      font-size: 0.875rem;
      transition: background 0.15s, border-color 0.15s, opacity 0.15s;
    }
    button:disabled { opacity: 0.5; cursor: not-allowed; }
    .btn-primary {
      background: var(--accent);
      color: #082f49;
    }
    .btn-primary:hover { background: var(--accent-hover); }
    .btn-ghost {
      background: transparent;
      color: var(--text);
      border-color: var(--border);
    }
    .btn-ghost:hover { border-color: var(--accent); color: var(--accent); }
    .btn-danger {
      background: rgba(239, 68, 68, 0.15);
      color: #fca5a5;
      border-color: rgba(239, 68, 68, 0.4);
    }
    .btn-danger:hover { background: rgba(239, 68, 68, 0.25); }
    .btn-warn {
      background: rgba(245, 158, 11, 0.15);
      color: #fde68a;
      border-color: rgba(245, 158, 11, 0.4);
    }
    .btn-warn:hover { background: rgba(245, 158, 11, 0.25); }
    .btn-sm { padding: 0.3rem 0.6rem; font-size: 0.78rem; }
    .actions {
      display: flex;
      gap: 0.5rem;
      flex-wrap: wrap;
      align-items: center;
    }
    .alert {
      border-radius: 8px;
      padding: 0.75rem 0.9rem;
      margin-bottom: 1rem;
      font-size: 0.875rem;
      display: none;
    }
    .alert.show { display: block; }
    .alert.error {
      background: rgba(239, 68, 68, 0.14);
      border: 1px solid rgba(239, 68, 68, 0.45);
      color: #fecaca;
    }
    .alert.success {
      background: rgba(34, 197, 94, 0.14);
      border: 1px solid rgba(34, 197, 94, 0.45);
      color: #bbf7d0;
    }
    .alert ul { margin: 0.35rem 0 0 1.2rem; padding: 0; }
    .tabs {
      display: flex;
      gap: 0.4rem;
      flex-wrap: wrap;
      margin-bottom: 0.9rem;
    }
    .tab {
      background: var(--panel-2);
      color: var(--muted);
      border: 1px solid var(--border);
      padding: 0.35rem 0.75rem;
      border-radius: 999px;
      font-size: 0.82rem;
    }
    .tab.active {
      background: rgba(56, 189, 248, 0.18);
      color: var(--accent);
      border-color: var(--accent);
    }
    .task-list {
      display: flex;
      flex-direction: column;
      gap: 0.85rem;
    }
    .task-item {
      background: var(--panel-2);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 0.95rem;
    }
    .task-head {
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      gap: 0.75rem;
      margin-bottom: 0.35rem;
    }
    .task-title {
      font-weight: 700;
      font-size: 1rem;
      word-break: break-word;
    }
    .task-desc {
      color: var(--muted);
      font-size: 0.88rem;
      margin: 0.35rem 0 0.7rem;
      white-space: pre-wrap;
      word-break: break-word;
    }
    .task-meta {
      display: flex;
      gap: 0.5rem;
      flex-wrap: wrap;
      align-items: center;
      margin-bottom: 0.7rem;
      font-size: 0.78rem;
      color: var(--muted);
    }
    .empty {
      text-align: center;
      color: var(--muted);
      padding: 2rem 1rem;
      border: 1px dashed var(--border);
      border-radius: 10px;
    }
    .proof-box {
      font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      font-size: 0.78rem;
      background: var(--panel-2);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 0.75rem;
      margin-bottom: 0.75rem;
      overflow-x: auto;
      color: #cbd5e1;
    }
    .proof-box .kw { color: #38bdf8; }
    .proof-box .ty { color: #a78bfa; }
    .proof-box .ok { color: #4ade80; }
    .hint {
      font-size: 0.78rem;
      color: var(--muted);
      margin: -0.45rem 0 0.75rem;
    }
    .edit-box {
      margin-top: 0.75rem;
      padding-top: 0.75rem;
      border-top: 1px solid var(--border);
    }
    .state-diagram {
      font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      font-size: 0.8rem;
      background: var(--panel-2);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 0.7rem;
      margin-bottom: 0.8rem;
      color: #cbd5e1;
    }
  </style>
</head>
<body>
  <header>
    <div class="header-inner">
      <h1>
        Lean 4 × SQLite タスク管理 CRUD
        <span class="badge">Std.Http.Server</span>
        <span class="badge ok">0 sorry 証明済み</span>
      </h1>
      <span class="badge purple">Proof-Carrying Validation</span>
    </div>
  </header>

  <main>
    <section>
      <div id="alert" class="alert"></div>

      <div class="card">
        <h2>
          <span>新しいタスクを作成</span>
          <span style="font-size:0.78rem;color:var(--muted)">POST /api/tasks</span>
        </h2>
        <form id="create-form" novalidate>
          <div class="row">
            <div>
              <label for="title">タイトル (1〜100文字・制御文字禁止)</label>
              <input id="title" type="text" placeholder="例: Lean 4の証明を書く" />
            </div>
            <div>
              <label for="priority">優先度 (1〜5)</label>
              <input id="priority" type="number" value="3" />
            </div>
          </div>
          <label for="description">説明 (500文字以内)</label>
          <textarea id="description" placeholder="タスクの詳細（任意）"></textarea>
          <p class="hint">※ あえてHTML側の <code>required/min/max</code> を外してあるため、不正値もそのまま Lean 4 の証明付きバリデータで検証できます。</p>
          <div class="actions">
            <button type="submit" class="btn-primary">作成する</button>
            <button type="button" class="btn-warn btn-sm" id="test-invalid-btn">不正入力テスト（空タイトル + 優先度9）</button>
          </div>
        </form>
      </div>

      <div class="card">
        <h2>
          <span>タスク一覧</span>
          <span id="task-count" style="font-size:0.82rem;color:var(--muted)">0 件</span>
        </h2>
        <div class="tabs" id="filter-tabs">
          <button class="tab active" data-status="">すべて</button>
          <button class="tab" data-status="todo">未着手</button>
          <button class="tab" data-status="in_progress">進行中</button>
          <button class="tab" data-status="done">完了</button>
        </div>
        <div id="task-list" class="task-list">
          <div class="empty">読み込み中...</div>
        </div>
      </div>
    </section>

    <aside>
      <div class="card">
        <h2>Lean 4 証明済みバリデーション</h2>
        <p style="font-size:0.85rem;color:var(--muted);margin-top:0">
          DB層 (<code>App/Repository.lean</code>) は生の文字列や数値を受け取らず、
          <strong>証明項（Propの証拠）を内包したリファインメント型</strong>のみを受け付けます。
        </p>

        <div class="proof-box"><span class="kw">structure</span> <span class="ty">ValidTitle</span> <span class="kw">where</span>
  val   : String
  hSpec : <span class="ok">1 ≤ val.length ∧ val.length ≤ 100
          ∧ ∀ c ∈ val.toList, !isControlChar c</span>

<span class="kw">structure</span> <span class="ty">ValidPriority</span> <span class="kw">where</span>
  val   : Nat
  hSpec : <span class="ok">1 ≤ val ∧ val ≤ 5</span>

<span class="kw">structure</span> <span class="ty">ValidTransition</span> (s : TaskStatus) <span class="kw">where</span>
  toSt   : TaskStatus
  hValid : <span class="ok">CanTransition s toSt</span></div>

        <h3 style="font-size:0.9rem;margin:0.8rem 0 0.4rem">状態遷移マシン（CanTransition）</h3>
        <div class="state-diagram">todo ──▶ in_progress ──▶ done
  ▲           │            │
  └───────────┴────────────┘
✗ todo ──▶ done は証明により禁止 (422)
✗ s ──▶ s （自己遷移）も禁止 (422)</div>

        <h3 style="font-size:0.9rem;margin:0.8rem 0 0.4rem">カーネル検証済み定理 (App/Proofs.lean)</h3>
        <div id="theorems-list" class="proof-box">読み込み中...</div>
      </div>
    </aside>
  </main>

  <script>
    let currentFilter = "";
    let editingId = null;

    const STATUS_LABELS = {
      todo: "未着手",
      in_progress: "進行中",
      done: "完了"
    };
    const STATUS_BADGE = {
      todo: "badge",
      in_progress: "badge warn",
      done: "badge ok"
    };

    function showAlert(type, title, errors = []) {
      const el = document.getElementById("alert");
      el.className = `alert show ${type}`;
      let html = `<strong>${escapeHtml(title)}</strong>`;
      if (errors.length > 0) {
        html += "<ul>" + errors.map(e =>
          `<li><code>${escapeHtml(e.code)}</code> [${escapeHtml(e.field)}]: ${escapeHtml(e.message)}</li>`
        ).join("") + "</ul>";
      }
      el.innerHTML = html;
    }

    function clearAlert() {
      const el = document.getElementById("alert");
      el.className = "alert";
      el.innerHTML = "";
    }

    function escapeHtml(s) {
      return String(s)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;");
    }

    async function apiFetch(url, options = {}) {
      const res = await fetch(url, {
        headers: { "Content-Type": "application/json", ...(options.headers || {}) },
        ...options
      });
      const text = await res.text();
      let data = null;
      try { data = text ? JSON.parse(text) : null; } catch (_) {}
      return { status: res.status, ok: res.ok, data };
    }

    async function loadSpec() {
      const { ok, data } = await apiFetch("/api/spec");
      if (!ok || !data) return;
      const box = document.getElementById("theorems-list");
      box.innerHTML = data.theorems.map(t =>
        `<div><span class="ok">✓</span> <span class="ty">${escapeHtml(t.name)}</span><br/><span style="color:#94a3b8">  ${escapeHtml(t.statement)}</span></div>`
      ).join('<div style="height:6px"></div>');
    }

    async function loadTasks() {
      const qs = currentFilter ? `?status=${encodeURIComponent(currentFilter)}` : "";
      const { ok, data } = await apiFetch(`/api/tasks${qs}`);
      const listEl = document.getElementById("task-list");
      if (!ok || !data) {
        listEl.innerHTML = `<div class="empty">タスクの取得に失敗しました。</div>`;
        return;
      }
      const tasks = data.tasks || [];
      document.getElementById("task-count").textContent = `${tasks.length} 件`;
      if (tasks.length === 0) {
        listEl.innerHTML = `<div class="empty">タスクがありません。上のフォームから作成してみてください。</div>`;
        return;
      }

      listEl.innerHTML = tasks.map(task => {
        const nextBtns = (task.allowedNext || []).map(next => {
          const labelMap = { in_progress: "進行中へ", done: "完了にする", todo: "未着手に戻す" };
          return `<button class="btn-ghost btn-sm" onclick="transitionTask(${task.id}, '${next}')">→ ${labelMap[next] || next}</button>`;
        }).join("");

        const illegalTestBtn = task.status === "todo"
          ? `<button class="btn-warn btn-sm" onclick="transitionTask(${task.id}, 'done')">不正遷移テスト (→ done)</button>`
          : "";

        const editForm = editingId === task.id ? `
          <div class="edit-box">
            <div class="row">
              <div>
                <label>タイトル</label>
                <input id="edit-title-${task.id}" type="text" value="${escapeHtml(task.title)}" />
              </div>
              <div>
                <label>優先度 (1〜5)</label>
                <input id="edit-priority-${task.id}" type="number" value="${task.priority}" />
              </div>
            </div>
            <label>説明</label>
            <textarea id="edit-desc-${task.id}">${escapeHtml(task.description)}</textarea>
            <div class="actions">
              <button class="btn-primary btn-sm" onclick="saveEdit(${task.id})">保存</button>
              <button class="btn-ghost btn-sm" onclick="cancelEdit()">キャンセル</button>
            </div>
          </div>
        ` : "";

        return `
          <div class="task-item">
            <div class="task-head">
              <div class="task-title">#${task.id} ${escapeHtml(task.title)}</div>
              <span class="${STATUS_BADGE[task.status] || 'badge'}">${STATUS_LABELS[task.status] || task.status}</span>
            </div>
            <div class="task-meta">
              <span>優先度: <strong>P${task.priority}</strong></span>
              <span>作成: ${escapeHtml(task.createdAt)}</span>
              <span>更新: ${escapeHtml(task.updatedAt)}</span>
            </div>
            ${task.description ? `<div class="task-desc">${escapeHtml(task.description)}</div>` : ""}
            <div class="actions">
              ${nextBtns}
              ${illegalTestBtn}
              <button class="btn-ghost btn-sm" onclick="startEdit(${task.id})">編集</button>
              <button class="btn-danger btn-sm" onclick="deleteTask(${task.id})">削除</button>
            </div>
            ${editForm}
          </div>
        `;
      }).join("");
    }

    document.getElementById("create-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      const title = document.getElementById("title").value;
      const description = document.getElementById("description").value;
      const priority = Number(document.getElementById("priority").value);

      const res = await apiFetch("/api/tasks", {
        method: "POST",
        body: JSON.stringify({ title, description, priority })
      });
      if (res.ok) {
        showAlert("success", `タスク #${res.data.id} を作成しました（Lean 4 バリデーション証明を通過）。`);
        document.getElementById("title").value = "";
        document.getElementById("description").value = "";
        document.getElementById("priority").value = "3";
        await loadTasks();
      } else {
        showAlert("error", `HTTP ${res.status}: バリデーションエラー`, res.data?.errors || []);
      }
    });

    document.getElementById("test-invalid-btn").addEventListener("click", async () => {
      const res = await apiFetch("/api/tasks", {
        method: "POST",
        body: JSON.stringify({ title: "   ", description: "", priority: 9 })
      });
      showAlert("error", `HTTP ${res.status}: 証明付きバリデータが不正入力を拒否しました`, res.data?.errors || []);
    });

    async function transitionTask(id, nextStatus) {
      const res = await apiFetch(`/api/tasks/${id}/status`, {
        method: "PATCH",
        body: JSON.stringify({ status: nextStatus })
      });
      if (res.ok) {
        showAlert("success", `タスク #${id} のステータスを '${nextStatus}' に遷移しました（CanTransition 証明済み）。`);
        await loadTasks();
      } else {
        showAlert("error", `HTTP ${res.status}: 状態遷移が拒否されました`, res.data?.errors || []);
      }
    }

    function startEdit(id) {
      editingId = id;
      loadTasks();
    }

    function cancelEdit() {
      editingId = null;
      loadTasks();
    }

    async function saveEdit(id) {
      const title = document.getElementById(`edit-title-${id}`).value;
      const description = document.getElementById(`edit-desc-${id}`).value;
      const priority = Number(document.getElementById(`edit-priority-${id}`).value);

      const res = await apiFetch(`/api/tasks/${id}`, {
        method: "PUT",
        body: JSON.stringify({ title, description, priority })
      });
      if (res.ok) {
        editingId = null;
        showAlert("success", `タスク #${id} を更新しました。`);
        await loadTasks();
      } else {
        showAlert("error", `HTTP ${res.status}: 更新バリデーションエラー`, res.data?.errors || []);
      }
    }

    async function deleteTask(id) {
      const res = await apiFetch(`/api/tasks/${id}`, { method: "DELETE" });
      if (res.ok) {
        showAlert("success", `タスク #${id} を削除しました。`);
        await loadTasks();
      } else {
        showAlert("error", `HTTP ${res.status}: 削除に失敗しました`, res.data?.errors || []);
      }
    }

    document.getElementById("filter-tabs").addEventListener("click", (e) => {
      const btn = e.target.closest("button[data-status]");
      if (!btn) return;
      document.querySelectorAll("#filter-tabs .tab").forEach(t => t.classList.remove("active"));
      btn.classList.add("active");
      currentFilter = btn.dataset.status;
      clearAlert();
      loadTasks();
    });

    loadSpec();
    loadTasks();
  </script>
</body>
</html>
"###

end App.Frontend
