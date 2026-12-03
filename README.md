# Lean 4 × SQLite 証明付きバリデーション CRUD Web アプリ

外部ライブラリを使わず、**Lean 4 (v4.36.0) 標準ライブラリ (`Std.Http.Server` / `Lean.Data.Json`)** と **SQLite3 C FFI (`-lsqlite3`)** のみで自前実装したタスク管理 CRUD Web アプリです。

Lean 4 ならではの **証明付きリファインメント型（Proof-Carrying Validation）** と **カーネル検証済みの定理（`sorry` ゼロ）** により、バリデーションと状態遷移の正当性を型レベル・数学レベルで保証しています。

## Lean ならではの設計ポイント

### 1. 証明付きリファインメント型（`App/Domain.lean`）

DB 書き込み層（`App/Repository.lean`）は生の `String` や `Nat` を一切受け付けず、仕様 `Prop` の証明項を保持した型だけを要求します。

- `ValidTitle` : `1 ≤ val.length ∧ val.length ≤ 100 ∧ ∀ c ∈ val.toList, isControlChar c = false`
- `ValidDescription` : `val.length ≤ 500`
- `ValidPriority` : `1 ≤ val ∧ val ≤ 5`（SQLite の `CHECK (priority >= 1 AND priority <= 5)` と一致）
- `PositiveId` : `0 < val`
- `ValidTransition current` : `CanTransition current toSt` の証拠を保持

これにより、**バリデーションを通さずに SQLite へ書き込むコードはコンパイルエラー**になります。

### 2. 帰納的関係による状態遷移マシン（`CanTransition`）

タスクの状態遷移を `Prop` の帰納的関係として定義しています。

```text
todo ──▶ in_progress ──▶ done
  ▲           │            │
  └───────────┴────────────┘
```

- `todo → done`（進行中を飛ばした完了）や自己遷移 `s → s` には証明項が存在しないため、DB の `transitionTaskStatus` を呼ぶこと自体が不可能です。

### 3. カーネル検証済みの定理（`App/Proofs.lean`・0 `sorry`）

| 定理 | 意味 |
|---|---|
| `validateTitle_iff` | ランタイムのタイトル検証が `TitleSpec` と完全に同値（健全性＋完全性） |
| `validateDescription_iff` | 説明文検証が `DescriptionSpec` と同値 |
| `validatePriority_iff` | 優先度検証が `1 ≤ n ∧ n ≤ 5` と同値 |
| `validateId_iff` | ID 検証が `0 < n` と同値 |
| `validateCreateTask_sound` / `complete` | 複合バリデータが全仕様と整合 |
| `validateTransition_iff` | 遷移バリデータが `CanTransition` と同値 |
| `todo_cannot_skip_to_done` | `¬ CanTransition .todo .done`（直接完了の禁止） |
| `done_cannot_skip_to_inProgress` | `¬ CanTransition .done .inProgress` |
| `transition_irrefl` | `∀ s, ¬ CanTransition s s`（自己遷移禁止） |
| `allowedNext_iff_canTransition` | UI/API の `allowedNext` が形式仕様 `CanTransition` と完全一致 |
| `every_status_has_next` | デッドロック不在（すべての状態から次の遷移先が存在） |
| `can_reach_done_in_two_steps` | どの状態からでも最大2ステップで `done` に到達可能 |
| `status_db_roundtrip` / `injective` | DB 文字列変換の可逆性・単射性 |

## ディレクトリ構成

```text
.
├── lean-toolchain        # leanprover/lean4:v4.36.0
├── lakefile.lean         # SQLite C FFI ビルド + アプリ / テスト定義
├── c/
│   └── sqlite_ffi.c      # libsqlite3 への C FFI バインディング（プリペアドステートメント）
├── App/
│   ├── Domain.lean       # 仕様 (Prop)・証明付きリファインメント型・状態遷移関係
│   ├── Validation.lean   # 証明項を構築するバリデータ群
│   ├── Proofs.lean       # 0 sorry のカーネル検証済み定理群
│   ├── Sqlite.lean       # Mutex 保護された SQLite ラッパー
│   ├── Repository.lean   # 証明付き型のみを受け付ける SQLite CRUD 層
│   ├── Frontend.lean     # Web UI (HTML/CSS/JS)
│   └── Http.lean         # Std.Http.Server ルータ & JSON API
├── Main.lean             # サーバーエントリポイント
└── Tests/
    └── Main.lean         # バリデーション・SQLite CRUD・HTTP E2E テスト
```

## ビルド・テスト・起動

```bash
# ビルド（同時に App/Proofs.lean の全定理がカーネル検証されます）
lake build

# テスト実行
lake exe crud-tests

# サーバー起動（デフォルト: http://127.0.0.1:8080, DB: tasks.db）
lake exe crud-web-app

# ポートやDBパスを変更して起動
lake exe crud-web-app --port 3000 --db ./my_tasks.db
```

## API エンドポイント

| Method | Path | 説明 |
|---|---|---|
| `GET` | `/` | Web UI |
| `GET` | `/api/health` | ヘルスチェック |
| `GET` | `/api/spec` | バリデーション仕様と証明済み定理一覧 |
| `GET` | `/api/tasks` | タスク一覧（`?status=todo\|in_progress\|done` 対応） |
| `GET` | `/api/tasks/:id` | タスク詳細取得 |
| `POST` | `/api/tasks` | タスク作成（`{"title", "description", "priority"}`） |
| `PUT` | `/api/tasks/:id` | タスク更新（`{"title", "description", "priority"}`） |
| `PATCH` | `/api/tasks/:id/status` | 状態遷移（`{"status": "in_progress"}` など・`CanTransition` 検証） |
| `DELETE` | `/api/tasks/:id` | タスク削除 |
