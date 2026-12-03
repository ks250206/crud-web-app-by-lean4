import Std.Http.Server
import Std.Net.Addr
import App

open Std.Http
open Std.Async
open Std.Net

private def parsePort (s : String) : IO UInt16 :=
  match s.toNat? with
  | some n =>
    if n ≥ 1 && n ≤ 65535 then
      pure n.toUInt16
    else
      throw <| IO.userError s!"Invalid port: {s}"
  | none =>
    throw <| IO.userError s!"Invalid port: {s}"

private structure CliConfig where
  port : UInt16 := 8080
  dbPath : String := "tasks.db"

private def parseArgs : List String → CliConfig → IO CliConfig
  | [], cfg => pure cfg
  | "--port" :: p :: rest, cfg => do
    let port ← parsePort p
    parseArgs rest { cfg with port }
  | "--db" :: path :: rest, cfg =>
    parseArgs rest { cfg with dbPath := path }
  | flag :: _, _ =>
    throw <| IO.userError s!"Unknown argument: {flag}\nUsage: crud-web-app [--port 8080] [--db tasks.db]"

def main (args : List String) : IO Unit := do
  let envPort ← IO.getEnv "PORT"
  let envDb ← IO.getEnv "DB_PATH"
  let defaultPort ← match envPort with
    | some p => parsePort p
    | none => pure 8080
  let baseCfg : CliConfig := {
    port := defaultPort
    dbPath := envDb.getD "tasks.db"
  }
  let cfg ← parseArgs args baseCfg

  let db ← App.Sqlite.Database.openFile cfg.dbPath
  App.Repository.initSchema db

  let addr : SocketAddress := .v4 { addr := IPv4Addr.ofParts 127 0 0 1, port := cfg.port }
  let handler : App.Http.AppHandler := { db }

  IO.println s!"Lean 4 + SQLite CRUD Server running at http://127.0.0.1:{cfg.port}"
  IO.println s!"SQLite database: {cfg.dbPath}"

  Async.block do
    let server ← Server.serve addr handler
    server.waitShutdown
