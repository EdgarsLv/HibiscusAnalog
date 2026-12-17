# The two generated PNGs are checked in. To regenerate from a red source,
# run .\tools\New-HibiscusLayers.ps1 -Source .\HibiscusRed.png
param([Parameter(Mandatory)][string]$Source)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$art = Join-Path $PSScriptRoot '..\resources\drawables'

# Derive both layers from the same artwork to keep their edges aligned.
$base = [Drawing.Bitmap]::new((Resolve-Path -LiteralPath $Source).Path)
$mask = [Drawing.Bitmap]::new($base.Width, $base.Height)
try {
    for ($y = 0; $y -lt $base.Height; $y++) {
        for ($x = 0; $x -lt $base.Width; $x++) {
            $pixel = $base.GetPixel($x, $y)
            # Ignore tiny channel differences in the neutral artwork.
            if ($pixel.R - [Math]::Max($pixel.G, $pixel.B) -le 4) { continue }

            # Split the pixel into a neutral underlay and pure red over it.
            # R = alpha * 255 + neutral, where neutral is the contribution
            # of the underlay after blending. Use white for runtime tinting.
            $neutral = [Math]::Round(($pixel.G + $pixel.B) / 2)
            $alpha = $pixel.R - $neutral
            $gray = if ($alpha -eq 255) { 0 } else { [Math]::Round(255 * $neutral / (255 - $alpha)) }
            $base.SetPixel($x, $y, [Drawing.Color]::FromArgb($pixel.A, $gray, $gray, $gray))
            $mask.SetPixel($x, $y, [Drawing.Color]::FromArgb($alpha, 255, 255, 255))
        }
    }

    $base.Save((Join-Path $art 'HibiscusBase.png'), [Drawing.Imaging.ImageFormat]::Png)
    $mask.Save((Join-Path $art 'HibiscusFlowers.png'), [Drawing.Imaging.ImageFormat]::Png)
} finally {
    $mask.Dispose()
    $base.Dispose()
}
