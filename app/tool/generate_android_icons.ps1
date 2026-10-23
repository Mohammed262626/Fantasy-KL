# Generates the Android launcher icons, adaptive-icon foregrounds and splash logo
# from the KaMSA branding asset, at every density bucket.
#
# Usage (from the app/ directory):
#   powershell -ExecutionPolicy Bypass -File tool/generate_android_icons.ps1

param(
    [string]$Source = (Join-Path $PSScriptRoot '..\assets\branding\kamsa_logo_dark.png'),
    [string]$Res    = (Join-Path $PSScriptRoot '..\android\app\src\main\res')
)

Add-Type -AssemblyName System.Drawing

$ErrorActionPreference = 'Stop'
$Source = (Resolve-Path $Source).Path
$Res    = (Resolve-Path $Res).Path

$scale = [ordered]@{ 'mdpi' = 1.0; 'hdpi' = 1.5; 'xhdpi' = 2.0; 'xxhdpi' = 3.0; 'xxxhdpi' = 4.0 }
$black = [System.Drawing.Color]::Black
$transparent = [System.Drawing.Color]::Transparent

$src = [System.Drawing.Image]::FromFile($Source)
$ar  = $src.Width / $src.Height

function New-Bitmap([int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    return $bmp
}

function Get-HiQualityGraphics($bmp) {
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode  = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode    = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.SmoothingMode      = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    return $g
}

# Draws the logo centered on a canvas, scaled to $widthFraction of the canvas width.
# Falls back to a height fit if the logo would overflow vertically.
function Draw-Logo($g, [int]$canvasW, [int]$canvasH, [double]$widthFraction) {
    $w = [int][math]::Round($canvasW * $widthFraction)
    $h = [int][math]::Round($w / $ar)
    $maxH = [int][math]::Round($canvasH * 0.94)
    if ($h -gt $maxH) {
        $h = $maxH
        $w = [int][math]::Round($h * $ar)
    }
    $x = [int](($canvasW - $w) / 2)
    $y = [int](($canvasH - $h) / 2)
    $g.DrawImage(
        $src,
        [System.Drawing.Rectangle]::new($x, $y, $w, $h),
        0, 0, $src.Width, $src.Height,
        [System.Drawing.GraphicsUnit]::Pixel
    )
}

function Save-Bitmap($bmp, [string]$path) {
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

foreach ($d in $scale.Keys) {
    $k   = $scale[$d]
    $dir = Join-Path $Res "mipmap-$d"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    # --- Legacy square icon (48dp) ----------------------------------------
    $s = [int](48 * $k)
    $bmp = New-Bitmap $s $s
    $g = Get-HiQualityGraphics $bmp
    $g.Clear($black)
    Draw-Logo $g $s $s 0.90
    $g.Dispose()
    Save-Bitmap $bmp (Join-Path $dir 'ic_launcher.png')

    # --- Round icon (48dp, circular tile) ---------------------------------
    $bmp = New-Bitmap $s $s
    $g = Get-HiQualityGraphics $bmp
    $g.Clear($transparent)
    $clip = New-Object System.Drawing.Drawing2D.GraphicsPath
    $clip.AddEllipse(0, 0, $s, $s)
    $g.SetClip($clip)
    $brush = New-Object System.Drawing.SolidBrush($black)
    $g.FillEllipse($brush, 0, 0, $s, $s)
    Draw-Logo $g $s $s 0.84
    $brush.Dispose()
    $clip.Dispose()
    $g.Dispose()
    Save-Bitmap $bmp (Join-Path $dir 'ic_launcher_round.png')

    # --- Adaptive icon foreground (108dp canvas, safe-zone centered) ------
    # 78% width keeps the whole logo inside the circular mask safe area.
    $f = [int](108 * $k)
    $bmp = New-Bitmap $f $f
    $g = Get-HiQualityGraphics $bmp
    $g.Clear($transparent)
    Draw-Logo $g $f $f 0.78
    $g.Dispose()
    Save-Bitmap $bmp (Join-Path $dir 'ic_launcher_foreground.png')

    # --- Splash / launch logo (160dp wide drawable) -----------------------
    $drawableDir = Join-Path $Res "drawable-$d"
    New-Item -ItemType Directory -Force -Path $drawableDir | Out-Null
    $w = [int](160 * $k)
    $h = [int][math]::Round($w / $ar)
    $bmp = New-Bitmap $w $h
    $g = Get-HiQualityGraphics $bmp
    $g.Clear($transparent)
    $g.DrawImage(
        $src,
        [System.Drawing.Rectangle]::new(0, 0, $w, $h),
        0, 0, $src.Width, $src.Height,
        [System.Drawing.GraphicsUnit]::Pixel
    )
    $g.Dispose()
    Save-Bitmap $bmp (Join-Path $drawableDir 'launch_logo.png')
}

$src.Dispose()
Write-Host "Generated Android branding assets in $Res"
