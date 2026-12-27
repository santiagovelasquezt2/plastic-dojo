# Windows PowerShell 5.1, called by play.cmd and Git Bash.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path $PSScriptRoot)

function Get-Godot {
    if ($env:GODOT_BIN) {
        return (Get-Command $env:GODOT_BIN -CommandType Application | Select-Object -First 1).Source
    }
    $arch = $env:PROCESSOR_ARCHITEW6432
    if (!$arch) { $arch = $env:PROCESSOR_ARCHITECTURE }
    $platform = switch ($arch) {
        AMD64 { 'win64' }
        ARM64 { 'windows_arm64' }
        default { throw "Unsupported CPU $arch. Set GODOT_BIN." }
    }
    $version = '4.8-stable'
    $name = "Godot_v${version}_$platform"
    $archive = "$name.exe.zip"
    $cache = Join-Path $env:LOCALAPPDATA 'plastic-dojo'
    $dir = Join-Path $cache $name
    $exe = Join-Path $dir "${name}_console.exe"
    if (Test-Path -LiteralPath $exe -PathType Leaf) { return $exe }

    $stage = Join-Path $cache ([guid]::NewGuid().ToString())
    [void][IO.Directory]::CreateDirectory($stage)
    try {
        Write-Host "Downloading $archive"
        $zip = Join-Path $stage $archive
        $url = "https://github.com/godotengine/godot-builds/releases/download/$version/$archive"
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        (New-Object Net.WebClient).DownloadFile($url, $zip)
        $digest = (Get-FileHash -LiteralPath $zip -Algorithm SHA512).Hash
        if ((Get-Content tools/godot.sha512) -notcontains "$digest  $archive") {
            throw "SHA-512 mismatch for $archive. Refusing to extract."
        }
        Write-Host "Verified SHA-512. Extracting to $cache"
        Expand-Archive -LiteralPath $zip -DestinationPath "$stage/out"
        [IO.Directory]::Move("$stage/out", $dir)
    } finally {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
    return $exe
}

$godot = Get-Godot
$engine = @()
$game = @()
$separator = $false
foreach ($option in $args) {
    if ($separator -or $option -in '--couch','--windowed') { $game += $option }
    elseif ($option -eq '--') { $separator = $true }
    else { $engine += $option }
}

$stamp = 'game/.godot/plastic-dojo-import'
$revision = 'unpacked'
if ((Test-Path .git) -and (Get-Command git.exe -ErrorAction SilentlyContinue)) {
    $tree = git.exe rev-parse --verify HEAD:game 2>$null
    if ($LASTEXITCODE -eq 0) { $revision = $tree }
}
$importOnly = $engine -contains '--import'
if ($importOnly -or !(Test-Path game/.godot/imported -PathType Container) -or
    !(Get-Item game/.godot/global_script_class_cache.cfg -ErrorAction SilentlyContinue).Length -or
    !(Test-Path $stamp) -or (Get-Content $stamp -First 1) -ne $revision) {
    Write-Host 'Importing Plastic Dojo...'
    if (Test-Path $stamp) { Remove-Item $stamp }
    $flags = @('--headless','--import')
    if ($importOnly) { $flags = $engine }
    # PowerShell 5.1 wraps redirected native stderr in error records.
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = 1
    $output = & $godot --path game @flags 2>&1
    $status = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($status -ne 0 -or ($output -match 'ERROR:')) {
        $output | Out-Host
        exit 1
    }
    Set-Content $stamp $revision -Encoding Ascii
    if ($importOnly) { $output | Out-Host; exit 0 }
}

& $godot --path game @engine '--' @game
exit $LASTEXITCODE
