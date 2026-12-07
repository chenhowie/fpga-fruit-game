param(
    [Parameter(Mandatory = $true)]
    [string]$Port,
    [string]$Output = "ov7670-snapshot.bmp"
)

$ErrorActionPreference = "Stop"
$width = 160
$height = 120
[byte[]]$pixels = New-Object byte[] ($width * $height)
$serial = [System.IO.Ports.SerialPort]::new($Port, 115200, "None", 8, "One")
$serial.ReadTimeout = 5000
$serial.WriteTimeout = 2000

try {
    $serial.Open()
    $serial.DiscardInBuffer()
    $serial.Write("c")

    foreach ($expected in @(0x4f, 0x56, 0x37, 0x36)) {
        if ($serial.ReadByte() -ne $expected) {
            throw "Unexpected data. Check the COM port and USB snapshot bitstream."
        }
    }

    $offset = 0
    while ($offset -lt $pixels.Length) {
        $offset += $serial.Read($pixels, $offset, $pixels.Length - $offset)
    }
} catch [System.TimeoutException] {
    throw "No complete snapshot received. Check that LD1 is on, then verify the COM port and USB snapshot bitstream."
} finally {
    $serial.Dispose()
}

Add-Type -AssemblyName System.Drawing
$image = [System.Drawing.Bitmap]::new($width, $height)
try {
    for ($y = 0; $y -lt $height; $y++) {
        for ($x = 0; $x -lt $width; $x++) {
            $value = [int]$pixels[$y * $width + $x]
            $red = [int]((($value -shr 5) -band 7) * 255 / 7)
            $green = [int]((($value -shr 2) -band 7) * 255 / 7)
            $blue = ($value -band 3) * 85
            $image.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($red, $green, $blue))
        }
    }
    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
    $image.Save($path, [System.Drawing.Imaging.ImageFormat]::Bmp)
} finally {
    $image.Dispose()
}
Write-Host "Saved $path"
Invoke-Item -LiteralPath $path
