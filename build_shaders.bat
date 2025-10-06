@echo off

set SHDC="bin/sokol-shdc.exe"
set SHADER_LANG="glsl430:hlsl5:metal_macos"
set FORMAT="sokol_odin"

echo Building shaders...
%SHDC% -i sprite.glsl -o sprite.glsl.odin -l %SHADER_LANG% -f %FORMAT%
echo Done.
