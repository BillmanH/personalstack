[CmdletBinding()]
param(
    [string]$ModelDirectory = (Join-Path $PSScriptRoot '..\data\colmap\sheet-01\sparse\0'),
    [string]$ImageDirectory = (Join-Path $PSScriptRoot '..\data\images'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\data\colmap\sheet-01\dense'),
    [string]$ColmapPath = 'colmap',
    [ValidateRange(320, 8192)]
    [int]$MaxImageSize = 1600,
    [ValidateRange(6, 13)]
    [int]$PoissonDepth = 10,
    [ValidateRange(1, 64)]
    [int]$Threads = 8,
    [ValidateRange(0, 15)]
    [int]$GpuIndex = 0
)

$ErrorActionPreference = 'Stop'

$colmap = Get-Command $ColmapPath -CommandType Application -ErrorAction SilentlyContinue
if (-not $colmap) {
    throw "COLMAP '$ColmapPath' was not found. Restart your terminal after installation or pass -ColmapPath with the full path to COLMAP.bat."
}
$ModelDirectory = (Resolve-Path -LiteralPath $ModelDirectory).Path
$ImageDirectory = (Resolve-Path -LiteralPath $ImageDirectory).Path
$OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
foreach ($name in @('cameras', 'images', 'points3D')) {
    if (-not (Test-Path -LiteralPath (Join-Path $ModelDirectory "$name.bin") -PathType Leaf) -and
        -not (Test-Path -LiteralPath (Join-Path $ModelDirectory "$name.txt") -PathType Leaf)) {
        throw "The sparse model is missing '$name.bin' or '$name.txt'."
    }
}
if (-not (Test-Path -LiteralPath $ImageDirectory -PathType Container)) {
    throw "Image directory is not a directory: '$ImageDirectory'."
}
if (Test-Path -LiteralPath $OutputDirectory) {
    if (-not (Test-Path -LiteralPath $OutputDirectory -PathType Container)) {
        throw "Output path is not a directory: '$OutputDirectory'."
    }
    if (Get-ChildItem -LiteralPath $OutputDirectory -Force | Select-Object -First 1) {
        throw "Output directory '$OutputDirectory' is not empty. Choose a new directory; existing reconstruction files will not be overwritten."
    }
}
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$logDirectory = Join-Path $OutputDirectory 'logs'
New-Item -ItemType Directory -Path $logDirectory | Out-Null

function Invoke-ColmapStep {
    param(
        [string]$Command,
        [string[]]$Arguments
    )

    $logPath = Join-Path $logDirectory "$Command.log"
    Write-Host "Running $Command headlessly. Log: '$logPath'"
    & $colmap.Source $Command @Arguments *> $logPath
    if ($LASTEXITCODE -ne 0) {
        throw "COLMAP $Command failed with exit code $LASTEXITCODE. See '$logPath'. Partial outputs were retained; use a new output directory before retrying."
    }
}

function Get-PlyCounts {
    param([string]$Path)

    $reader = [IO.File]::OpenText($Path)
    try {
        if ($reader.ReadLine() -ne 'ply') {
            throw "Not a PLY file: '$Path'."
        }
        $vertices = -1L
        $faces = 0L
        for ($lineNumber = 0; $lineNumber -lt 128; $lineNumber++) {
            $line = $reader.ReadLine()
            if ($null -eq $line) {
                break
            }
            if ($line -match '^element vertex (\d+)$') {
                $vertices = [long]$Matches[1]
            }
            if ($line -match '^element face (\d+)$') {
                $faces = [long]$Matches[1]
            }
            if ($line -eq 'end_header') {
                if ($vertices -le 0) {
                    throw "PLY contains no vertices: '$Path'."
                }
                return [PSCustomObject]@{ vertices = $vertices; faces = $faces }
            }
        }
        throw "Missing or invalid PLY header: '$Path'."
    } finally {
        $reader.Dispose()
    }
}

[ordered]@{
    sparse_model = $ModelDirectory
    source_images = $ImageDirectory
    max_image_size = $MaxImageSize
    poisson_depth = $PoissonDepth
    threads = $Threads
    gpu_index = $GpuIndex
    geometric_consistency = $true
    scale = 'Inherited from sparse model; no real-world scaling applied.'
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $OutputDirectory 'settings.json') -Encoding utf8

Invoke-ColmapStep 'image_undistorter' @(
    '--image_path', $ImageDirectory, '--input_path', $ModelDirectory,
    '--output_path', $OutputDirectory, '--output_type', 'COLMAP',
    '--max_image_size', $MaxImageSize, '--num_threads', $Threads
)
Invoke-ColmapStep 'patch_match_stereo' @(
    '--workspace_path', $OutputDirectory,
    '--PatchMatchStereo.gpu_index', $GpuIndex,
    '--PatchMatchStereo.geom_consistency', '1',
    '--PatchMatchStereo.max_image_size', $MaxImageSize,
    '--PatchMatchStereo.num_threads', $Threads,
    '--PatchMatchStereo.cache_size', '4'
)

$fusedPath = Join-Path $OutputDirectory 'fused.ply'
Invoke-ColmapStep 'stereo_fusion' @(
    '--workspace_path', $OutputDirectory, '--input_type', 'geometric',
    '--output_path', $fusedPath,
    '--StereoFusion.num_threads', $Threads,
    '--StereoFusion.max_image_size', $MaxImageSize
)
$cloud = Get-PlyCounts $fusedPath

$meshPath = Join-Path $OutputDirectory 'meshed-poisson.ply'
Invoke-ColmapStep 'poisson_mesher' @(
    '--input_path', $fusedPath, '--output_path', $meshPath,
    '--PoissonMeshing.depth', $PoissonDepth,
    '--PoissonMeshing.num_threads', $Threads
)
$mesh = Get-PlyCounts $meshPath
if ($mesh.faces -le 0) {
    throw "Meshing produced no surface faces. Inspect '$logDirectory' and '$fusedPath'; the mesh is not usable as a surface."
}

[ordered]@{
    status = 'mesh_created_requires_visual_review'
    dense_points = $cloud.vertices
    mesh_vertices = $mesh.vertices
    mesh_faces = $mesh.faces
    mesh_file = $meshPath
    textured = $false
    note = 'Poisson surfaces can bridge gaps or invent unsupported surfaces. Inspect pipe separation, fittings, floaters, and missing areas before use.'
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $OutputDirectory 'result.json') -Encoding utf8

Write-Host "Dense cloud: $($cloud.vertices) points."
Write-Host "Mesh: $($mesh.vertices) vertices, $($mesh.faces) faces."
Write-Host "Blender: File > Import > Stanford PLY (.ply), then select '$meshPath'."
Write-Host 'The mesh is untextured and requires visual review; geometric validity is not a guarantee of scene accuracy.'
