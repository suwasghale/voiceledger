# Generates the PNG image assets used by the app (logo + empty-state art)
# in 1x, 2x and 3x sizes, so Flutter can pick the right one for the
# screen density ("resolution-aware assets", see
# https://docs.flutter.dev/ui/assets/assets-and-images#resolution-aware).
#
# Run from the project root:  powershell -File tool\generate_images.ps1
# With -Icons it instead makes the PNG app icons (Android mipmaps for old
# tools, and the 512 x 512 Google Play icon in docs/store/):
#                              powershell -File tool\generate_images.ps1 -Icons
# Uses only .NET System.Drawing, which ships with Windows.
param([switch]$Icons)

Add-Type -AssemblyName System.Drawing

$root = Join-Path $PSScriptRoot '..\assets\images'

function New-RoundedPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function Get-OutPath([string]$name, [int]$scale) {
    $dir = if ($scale -eq 1) { $root } else { Join-Path $root "$scale.0x" }
    New-Item -ItemType Directory -Force $dir | Out-Null
    return Join-Path $dir $name
}

# Draws a white microphone centred at (cx, cy) with total height h.
function Add-Mic($g, [float]$cx, [float]$cy, [float]$h, $color) {
    $brush = New-Object System.Drawing.SolidBrush $color
    $pen = New-Object System.Drawing.Pen $color, ($h * 0.07)
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
    $capW = $h * 0.36; $capH = $h * 0.58
    $cap = New-RoundedPath ($cx - $capW / 2) ($cy - $h / 2) $capW $capH ($capW / 2)
    $g.FillPath($brush, $cap)
    $arcW = $h * 0.6; $arcTop = $cy - $h / 2 + $capH * 0.35
    $g.DrawArc($pen, $cx - $arcW / 2, $arcTop, $arcW, $capH * 0.95, 0, 180)
    $stemTop = $arcTop + $capH * 0.95
    $g.DrawLine($pen, $cx, $stemTop, $cx, $cy + $h / 2 - $h * 0.04)
    $g.DrawLine($pen, $cx - $h * 0.18, $cy + $h / 2 - $h * 0.04, $cx + $h * 0.18, $cy + $h / 2 - $h * 0.04)
}

function New-Logo([int]$scale) {
    $s = 96 * $scale
    $bmp = New-Object System.Drawing.Bitmap $s, $s
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $rect = New-Object System.Drawing.RectangleF 0, 0, $s, $s
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, ([System.Drawing.Color]::FromArgb(255, 20, 150, 120)), ([System.Drawing.Color]::FromArgb(255, 14, 90, 110)), 45
    $g.FillPath($grad, (New-RoundedPath 0 0 $s $s ($s * 0.24)))
    Add-Mic $g ($s / 2) ($s / 2) ($s * 0.56) ([System.Drawing.Color]::White)
    # small amber "coin" badge = money
    $coin = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 193, 7))
    $g.FillEllipse($coin, $s * 0.64, $s * 0.10, $s * 0.24, $s * 0.24)
    $bmp.Save((Get-OutPath 'logo.png' $scale), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
}

function New-EmptyState([int]$scale) {
    $w = 200 * $scale; $h = 160 * $scale; $u = $scale
    $bmp = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $soft = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(60, 20, 150, 120))
    $g.FillEllipse($soft, 40 * $u, 10 * $u, 140 * $u, 140 * $u)
    # receipt with zig-zag bottom
    $paper = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
    $edge = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 14, 90, 110)), (3 * $u)
    $pts = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
    $pts.Add((New-Object System.Drawing.PointF (70 * $u), (25 * $u)))
    $pts.Add((New-Object System.Drawing.PointF (140 * $u), (25 * $u)))
    $pts.Add((New-Object System.Drawing.PointF (140 * $u), (125 * $u)))
    for ($i = 0; $i -lt 7; $i++) {
        $x = 140 - ($i + 0.5) * 10
        $pts.Add((New-Object System.Drawing.PointF ($x * $u), (132 * $u)))
        $pts.Add((New-Object System.Drawing.PointF (($x - 5) * $u), (125 * $u)))
    }
    $pts.Add((New-Object System.Drawing.PointF (70 * $u), (125 * $u)))
    $g.FillPolygon($paper, $pts.ToArray())
    $g.DrawPolygon($edge, $pts.ToArray())
    $line = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(140, 14, 90, 110)), (4 * $u)
    $line.StartCap = 'Round'; $line.EndCap = 'Round'
    foreach ($y in 45, 62, 79) { $g.DrawLine($line, 82 * $u, $y * $u, 128 * $u, $y * $u) }
    # mic bubble
    $bubble = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 20, 150, 120))
    $g.FillEllipse($bubble, 120 * $u, 88 * $u, 46 * $u, 46 * $u)
    Add-Mic $g (143 * $u) (111 * $u) (26 * $u) ([System.Drawing.Color]::White)
    $bmp.Save((Get-OutPath 'empty_receipt.png' $scale), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
}

# The app icon as a PNG of $size x $size pixels. Google Play wants a full
# square (it rounds the corners itself); launcher PNGs get rounded corners.
function New-IconPng([int]$size, [string]$path, [bool]$rounded) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $rect = New-Object System.Drawing.RectangleF 0, 0, $size, $size
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, ([System.Drawing.Color]::FromArgb(255, 20, 150, 122)), ([System.Drawing.Color]::FromArgb(255, 14, 90, 110)), 45
    if ($rounded) { $g.FillPath($grad, (New-RoundedPath 0 0 $size $size ($size * 0.22))) }
    else { $g.FillRectangle($grad, $rect) }
    Add-Mic $g ($size / 2) ($size / 2) ($size * 0.46) ([System.Drawing.Color]::White)
    $coin = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 193, 7))
    $g.FillEllipse($coin, $size * 0.60, $size * 0.20, $size * 0.13, $size * 0.13)
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    '{0}  {1}x{1}' -f $path, $size
}

if ($Icons) {
    $res = Join-Path $PSScriptRoot '..\android\app\src\main\res'
    # Launcher icon sizes per screen density (48 dp).
    $sizes = @{ 'mipmap-mdpi' = 48; 'mipmap-hdpi' = 72; 'mipmap-xhdpi' = 96; 'mipmap-xxhdpi' = 144; 'mipmap-xxxhdpi' = 192 }
    foreach ($dir in $sizes.Keys) { New-IconPng $sizes[$dir] (Join-Path $res "$dir\ic_launcher.png") $true }
    New-IconPng 512 (Join-Path $PSScriptRoot '..\docs\store\icon-512.png') $false
    return
}

foreach ($scale in 1, 2, 3) { New-Logo $scale; New-EmptyState $scale }
Get-ChildItem $root -Recurse -File | ForEach-Object { '{0}  {1:N0} bytes' -f $_.FullName.Substring($root.Length), $_.Length }
