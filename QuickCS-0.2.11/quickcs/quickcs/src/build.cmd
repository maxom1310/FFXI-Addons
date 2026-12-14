@echo off
setlocal
where cl >nul 2>&1 || (
  echo Open an x86 Visual Studio Native Tools Command Prompt and run this script.
  exit /b 1
)
pushd "%~dp0"
lib /nologo /machine:x86 /def:LuaCore.def /out:LuaCore.lib || goto fail
cl /nologo /O2 /W4 /EHsc /MT /LD QuickCS.cpp LuaCore.lib user32.lib /link /MACHINE:X86 /DEF:QuickCS.def /OUT:..\libs\_quickcs.dll || goto fail
cl /nologo /O2 /W4 /MT /LD qcsice.cpp LuaCore.lib /link /MACHINE:X86 /OUT:..\libs\_qcsice011.dll || goto fail
popd
exit /b 0
:fail
popd
exit /b 1
