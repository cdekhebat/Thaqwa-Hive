Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$source = [System.Drawing.Image]::FromFile((Join-Path $root 'assets/branding/thaqwa_malaysia.png'))
try {
    # Crop the supplied symbol, keeping the original artwork and transparency.
    $crop = [System.Drawing.Rectangle]::new(190, 500, 290, 370)
    $targets = @{
        'web/favicon.png' = 48
        'web/thaqwa-favicon.png' = 48
        'web/icons/Icon-192.png' = 192
        'web/icons/Icon-512.png' = 512
        'web/icons/Icon-maskable-192.png' = 192
        'web/icons/Icon-maskable-512.png' = 512
        'android/app/src/main/res/mipmap-mdpi/ic_launcher.png' = 48
        'android/app/src/main/res/mipmap-hdpi/ic_launcher.png' = 72
        'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png' = 96
        'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png' = 144
        'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png' = 192
        'android/app/src/main/res/drawable-nodpi/launch_logo.png' = 288
    }
    foreach ($entry in $targets.GetEnumerator()) {
        $size = $entry.Value
        $image = [System.Drawing.Bitmap]::new($size, $size)
        $graphics = [System.Drawing.Graphics]::FromImage($image)
        try {
            $graphics.Clear([System.Drawing.Color]::White)
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $scale = ($size * 0.68) / [Math]::Max($crop.Width, $crop.Height)
            $width = [int]($crop.Width * $scale)
            $height = [int]($crop.Height * $scale)
            $destination = [System.Drawing.Rectangle]::new([int](($size - $width) / 2), [int](($size - $height) / 2), $width, $height)
            $graphics.DrawImage($source, $destination, $crop.X, $crop.Y, $crop.Width, $crop.Height, [System.Drawing.GraphicsUnit]::Pixel)
            $image.Save((Join-Path $root $entry.Key), [System.Drawing.Imaging.ImageFormat]::Png)
        } finally {
            $graphics.Dispose()
            $image.Dispose()
        }
    }
} finally {
    $source.Dispose()
}
