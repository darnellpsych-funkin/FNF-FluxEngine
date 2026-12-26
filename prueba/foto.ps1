param([string]$ruta, [string]$tecla)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$i = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($i)
$g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
$c = New-Object System.Drawing.Bitmap $i, 960, ([int](960 * $b.Height / $b.Width))
$e = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$p = New-Object System.Drawing.Imaging.EncoderParameters 1
$p.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality), 60L
$c.Save($ruta, $e, $p)
if ($tecla) { [System.Windows.Forms.SendKeys]::SendWait($tecla) }
