#!/usr/bin/env python3
"""Compile native source/Studio examples and run the structural chart harness."""
import pathlib, subprocess, sys
root=pathlib.Path(__file__).resolve().parents[1]
tools=pathlib.Path(sys.argv[1]).resolve() if len(sys.argv)>1 else None
if tools is None:
 raise SystemExit("Usage: python scripts/check.py /path/to/luau-tools")
suffix=".exe" if sys.platform=="win32" else ""
compiler=tools/("luau-compile"+suffix)
interpreter=tools/("luau"+suffix)
files=sorted((root/"packages/vespera-ui/src").rglob("*.luau"))+sorted((root/"examples/studio").glob("*.luau"))
files.extend([root/"tests/StudioChartSmoke.client.lua",root/"tests/StudioPerformance.client.lua"])
for file in files:
 result=subprocess.run([str(compiler),"--null",str(file)],capture_output=True,text=True)
 if result.returncode:
  raise SystemExit(f"FAIL {file.relative_to(root)}: {result.stderr}\n{result.stdout}")
 print("PASS",file.relative_to(root))
print(f"PASS {len(files)}/{len(files)} package/example/fixture compile (not Studio runtime)")
subprocess.run([sys.executable,str(root/"tests/run_chart_smoke.py"),str(interpreter)],check=True)
subprocess.run([sys.executable,str(root/"tests/run_performance.py"),str(interpreter)],check=True)
