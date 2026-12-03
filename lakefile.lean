import Lake
open Lake DSL

def sqliteLinkArgs : Array String :=
  if System.Platform.isOSX then
    #["-L/opt/homebrew/opt/sqlite/lib", "-Wl,-rpath,/opt/homebrew/opt/sqlite/lib", "-lsqlite3"]
  else
    #["-lsqlite3"]

package «crud-web-app» where
  moreLinkArgs := sqliteLinkArgs

target sqlite_ffi.o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "sqlite_ffi.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "sqlite_ffi.c"
  let weakArgs := #["-I", (← getLeanIncludeDir).toString]
  let traceArgs := #["-O2", "-fPIC", "-Wall", "-Wextra"]
  buildO oFile srcJob weakArgs traceArgs "cc"

extern_lib libsqlite_ffi pkg := do
  let ffiO ← sqlite_ffi.o.fetch
  let name := nameToStaticLib "sqlite_ffi"
  buildStaticLib (pkg.staticLibDir / name) #[ffiO]

lean_lib «App» where

@[default_target]
lean_exe «crud-web-app» where
  root := `Main

lean_exe «crud-tests» where
  root := `Tests.Main
