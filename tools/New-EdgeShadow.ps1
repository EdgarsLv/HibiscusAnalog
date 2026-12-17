# Generate a black alpha gradient for the round dial at its largest resolution.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$size = 466
$width = $size * 0.085
$edgeAlpha = 200
$center = ($size - 1) / 2
$shadow = [Drawing.Bitmap]::new($size, $size)
try {
    for ($y = 0; $y -lt $size; $y++) {
        $dy = $y - $center
        for ($x = 0; $x -lt $size; $x++) {
            $dx = $x - $center
            $inset = $size / 2 - [Math]::Sqrt($dx * $dx + $dy * $dy)
            if ($inset -ge $width) { continue }

            # Fade smoothly to zero at the inner edge of the shadow.
            $t = 1 - [Math]::Max(0.0, $inset) / $width
            $alpha = [Math]::Round($edgeAlpha * $t * $t)
            $shadow.SetPixel($x, $y, [Drawing.Color]::FromArgb($alpha, 0, 0, 0))
        }
    }
    $path = Join-Path $PSScriptRoot '..\resources\drawables\EdgeShadow.png'
    $shadow.Save($path, [Drawing.Imaging.ImageFormat]::Png)
} finally {
    $shadow.Dispose()
}
