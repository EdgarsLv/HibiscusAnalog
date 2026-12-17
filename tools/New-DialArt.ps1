# Regenerate the shared dial details, hands and low-power flower outlines.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot 'DialArt.cs') -ReferencedAssemblies System.Drawing
[DialArt]::Generate((Join-Path $PSScriptRoot '..\resources\drawables'))
