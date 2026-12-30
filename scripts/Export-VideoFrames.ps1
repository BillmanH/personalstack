[CmdletBinding()]
param(
    [string]$InputVideo = (Join-Path $PSScriptRoot '..\data\video\basement_pipes.mp4'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\data\images'),
    [string]$ReviewDirectory = (Join-Path $PSScriptRoot '..\data\frame-review'),
    [ValidateRange(0.1, 30)]
    [double]$FramesPerSecond = 2
)

$ErrorActionPreference = 'Stop'

foreach ($command in @('ffmpeg', 'ffprobe')) {
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
        throw "Required command '$command' was not found. Install FFmpeg and add it to PATH."
    }
}

$fontPath = Join-Path $env:WINDIR 'Fonts\arial.ttf'
if (-not (Test-Path -LiteralPath $fontPath -PathType Leaf)) {
    throw "Contact-sheet font was not found: '$fontPath'."
}
$filterFontPath = $fontPath.Replace('\', '/').Replace(':', '\:')

$InputVideo = (Resolve-Path -LiteralPath $InputVideo).Path
$OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
$ReviewDirectory = [IO.Path]::GetFullPath($ReviewDirectory)
$separator = [IO.Path]::DirectorySeparatorChar
$imageRoot = $OutputDirectory.TrimEnd($separator)
$reviewRoot = $ReviewDirectory.TrimEnd($separator)
if ($imageRoot -eq $reviewRoot -or
    $imageRoot.StartsWith("$reviewRoot$separator", [StringComparison]::OrdinalIgnoreCase) -or
    $reviewRoot.StartsWith("$imageRoot$separator", [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Image and review directories must be separate, non-nested directories.'
}

foreach ($directory in @($OutputDirectory, $ReviewDirectory)) {
    if (Test-Path -LiteralPath $directory) {
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
            throw "Output path is not a directory: '$directory'."
        }
        if (Get-ChildItem -LiteralPath $directory -Force | Select-Object -First 1) {
            throw "Output directory '$directory' is not empty. Choose a new directory; existing files will not be overwritten."
        }
    }
}

$probeOutput = & ffprobe -v error -select_streams v:0 `
    -show_entries stream=width,height:format=duration -of json $InputVideo
if ($LASTEXITCODE -ne 0) {
    throw "ffprobe failed with exit code $LASTEXITCODE."
}
$probe = ($probeOutput -join "`n") | ConvertFrom-Json
if (-not $probe.streams -or -not $probe.format.duration) {
    throw 'The input must contain a video stream and a known duration.'
}

foreach ($directory in @($OutputDirectory, $ReviewDirectory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}

$culture = [Globalization.CultureInfo]::InvariantCulture
$rate = $FramesPerSecond.ToString($culture)
$imagePattern = Join-Path $OutputDirectory 'frame_%06d.png'
$extractionLog = Join-Path $ReviewDirectory 'extraction.log'

Write-Host "Extracting full-resolution frames at $rate fps into '$OutputDirectory'..."
& ffmpeg -hide_banner -nostdin -n -xerror -i $InputVideo -map 0:v:0 `
    -vf "fps=fps=${rate}:start_time=0:round=near" -fps_mode passthrough `
    -start_number 1 $imagePattern 2> $extractionLog
if ($LASTEXITCODE -ne 0) {
    throw "Frame extraction failed. See '$extractionLog'. Partial output has been retained for inspection; use empty directories before retrying."
}

$frames = @(Get-ChildItem -LiteralPath $OutputDirectory -Filter 'frame_*.png' | Sort-Object Name)
if ($frames.Count -eq 0) {
    throw "FFmpeg produced no frames. See '$extractionLog'."
}

$imageProbeOutput = & ffprobe -v error -select_streams v:0 `
    -show_entries stream=width,height -of json $frames[0].FullName
if ($LASTEXITCODE -ne 0) {
    throw "Extracted image inspection failed with exit code $LASTEXITCODE."
}
$imageProbe = ($imageProbeOutput -join "`n") | ConvertFrom-Json

$manifest = for ($index = 0; $index -lt $frames.Count; $index++) {
    [PSCustomObject]@{
        filename = $frames[$index].Name
        sample_time_seconds = ($index / $FramesPerSecond).ToString('0.000000', $culture)
    }
}
$manifest | Export-Csv -LiteralPath (Join-Path $ReviewDirectory 'frames.csv') `
    -NoTypeInformation -Encoding utf8

[ordered]@{
    source_video = $InputVideo
    source_duration_seconds = [double]::Parse($probe.format.duration, $culture)
    source_width = $probe.streams[0].width
    source_height = $probe.streams[0].height
    image_width = $imageProbe.streams[0].width
    image_height = $imageProbe.streams[0].height
    orientation_note = 'FFmpeg applies source display rotation automatically; upright image dimensions may be swapped relative to encoded source dimensions.'
    frames_per_second = $FramesPerSecond
    frame_count = $frames.Count
    image_directory = $OutputDirectory
    sampling_filter = "fps=fps=${rate}:start_time=0:round=near"
    timestamp_note = 'Times are positions on the sampled video timeline, not exact original-frame presentation timestamps. FFmpeg may drop or duplicate source frames to produce this cadence.'
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $ReviewDirectory 'extraction.json') -Encoding utf8

$contactLog = Join-Path $ReviewDirectory 'contact-sheets.log'
$contactPattern = Join-Path $ReviewDirectory 'contact_%03d.jpg'
$contactFilter = "scale=320:-1,drawtext=fontfile='${filterFontPath}':text='%{pts\:hms}':fontsize=18:fontcolor=white:box=1:boxcolor=black@0.7:x=8:y=8,tile=5x5:padding=4:margin=4"

Write-Host 'Creating timestamped contact sheets (25 frames per sheet)...'
& ffmpeg -hide_banner -nostdin -n -xerror -framerate $rate -start_number 1 `
    -i $imagePattern -vf $contactFilter -fps_mode passthrough -q:v 2 `
    $contactPattern 2> $contactLog
if ($LASTEXITCODE -ne 0) {
    throw "Frames were extracted, but contact-sheet generation failed. See '$contactLog'."
}

$sheets = @(Get-ChildItem -LiteralPath $ReviewDirectory -Filter 'contact_*.jpg')
$expectedSheets = [int][Math]::Ceiling($frames.Count / 25.0)
if ($sheets.Count -ne $expectedSheets) {
    throw "Expected $expectedSheets contact sheets, but found $($sheets.Count). See '$contactLog'."
}

Write-Host "Extracted $($frames.Count) PNG frames and $($sheets.Count) contact sheets."
Write-Host "Sampling manifest, settings, and logs: '$ReviewDirectory'."
