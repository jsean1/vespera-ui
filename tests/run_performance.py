#!/usr/bin/env python3
"""Paired structural benchmark of exact adapter/search/registry bodies in Luau CLI.
No Roblox native renderer or GPU; timing is CPU-only on the test machine.
"""
import pathlib, sys, subprocess, tempfile
root=pathlib.Path(__file__).resolve().parents[1]
base=root/'tests/baselines'
components=root/'packages/vespera-ui/src/components'
def context(path):
 text=path.read_text();a=text.index('local function set(obj,props)');b=text.index('function Chart.mount',a)
 return text[a:b]
def search(path,optimized):
 text=path.read_text()
 a=text.index('local function oneEdit');b=text.index('-- Metadata-only grouped search.',a)
 helpers=text[a:b]
 a=text.index('local function splitWords');b=text.index('local function displayName',a)
 split=text[a:b]
 a=text.index('local function recordScore');b=text.index('-- Command palette centered',a)
 score=text[a:b]
 if optimized:
  assert 'chars = {}' in split
  split=split.replace('chars = {}','chars = {};charAllocend+=1',1)
 else:
  assert 'local chars = {}' in score
  score=score.replace('local chars = {}','local chars = {};charAllocend+=1',1)
 return 'local charAllocend=0\n'+helpers+split+score
def registry(path):
 text=path.read_text();a=text.index('function Window:DestroySubtree(root)');b=text.index('function Window:Unload()',a)
 return 'local Window={}\n'+text[a:b]+'\nreturn Window'
template=(root/'tests/performance_mock.luau.txt').read_text()
mapping={
 '__BASELINE_CONTEXT__':context(base/'charts-r13.lua'),
 '__OPTIMIZED_CONTEXT__':context(components/'charts.luau'),
 '__BASELINE_SEARCH__':search(base/'search-r13.lua',False),
 '__OPTIMIZED_SEARCH__':search(components/'search.luau',True),
 '__BASELINE_REGISTRY__':(base/'registry-r13.lua').read_text(),
 '__OPTIMIZED_REGISTRY__':registry(components/'window.luau'),
}
for key,value in mapping.items():template=template.replace(key,value)
with tempfile.TemporaryDirectory() as tmp:
 file=pathlib.Path(tmp)/'benchmark.luau';file.write_text(template)
 result=subprocess.run([sys.argv[1],str(file)],text=True,capture_output=True)
 print(result.stdout,end='');print(result.stderr,end='',file=sys.stderr)
 raise SystemExit(result.returncode)
