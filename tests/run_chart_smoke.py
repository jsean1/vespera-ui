#!/usr/bin/env python3
"""Runs the user-owned V15 structural chart harness using official Luau CLI.
Does not emulate native Studio GUI or run network/executor/game logic.
Usage: python tests/run_chart_smoke.py /absolute/path/to/luau
"""
import pathlib, sys, subprocess, tempfile
root=pathlib.Path(__file__).resolve().parents[1]
src=(root/'packages/vespera-ui/src/components/etherealChartSource.luau').read_text()
test=(root/'tests/ethereal_chart_smoke_source.lua').read_text()
test=test.replace('math.clamp=function(x,l,h) return math.min(math.max(x,l),h) end\n','')
test=test.replace('math.atan2=math.atan\n','')
test=test.replace('table.clear=function(t) for k in pairs(t)do t[k]=nil end end\n','')
# Luau supports these built-ins without Lua 5.4 shims. Replace load/io with lexical function.
start=test.index('local source=assert(io.open(')
end=test.index('local count=0',start)
assert src.rstrip().endswith('return M')
source=src.rstrip()[:-len('return M')]+'return M,curve'
test=test[:start]+'local M,curve=(function()\n'+source+'\nend)()\n'+test[end:]
# Native enum values are irrelevant in the structural mock but provide fields used by chart layouts.
test=test.replace('Enum={TextXAlignment={Left=1},','Vector2={new=function(x,y)return {X=x,Y=y} end}\nEnum={TextYAlignment={Center=1},TextXAlignment={Left=1,Center=2,Right=3},')
with tempfile.TemporaryDirectory() as tmp:
 file=pathlib.Path(tmp)/'chart_smoke.luau';file.write_text(test)
 result=subprocess.run([sys.argv[1],str(file)],text=True,capture_output=True)
 print(result.stdout,end="");print(result.stderr,end="",file=sys.stderr)
 raise SystemExit(result.returncode)
