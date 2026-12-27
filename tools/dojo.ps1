# Windows PowerShell 5.1. The .cmd entry points set policy only for this process.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path $PSScriptRoot)
$task, $options = $args
$version, $pins = Get-Content tools/godot.lock

function Get-Engine {
    if ($env:GODOT_BIN) {
        return (Get-Command $env:GODOT_BIN -CommandType Application | Select-Object -First 1).Source
    }
    $arch = $env:PROCESSOR_ARCHITEW6432
    if (!$arch) { $arch = $env:PROCESSOR_ARCHITECTURE }
    $platform = switch ($arch) {
        AMD64 { 'win64.exe' }
        ARM64 { 'windows_arm64.exe' }
        default { throw "Unsupported CPU $arch. Set GODOT_BIN to Godot $version." }
    }
    $hash = ($pins | Where-Object { $_.StartsWith("$platform ") }).Split(' ')[1]
    $name = "Godot_v${version}_$platform"
    $dir = Join-Path $PWD ".engine/$name"
    $exe = Join-Path $dir $name
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)) {
        Write-Host "Downloading $name (or set GODOT_BIN to use your own copy)"
        $temp = Join-Path $PWD ".engine/$([guid]::NewGuid())"
        $zip = Join-Path $temp 'archive.zip'
        [void][IO.Directory]::CreateDirectory($temp)
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $url = "https://github.com/godotengine/godot-builds/releases/download/$version/$name.zip"
            (New-Object Net.WebClient).DownloadFile($url, $zip)
            if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $hash) {
                throw 'Godot SHA-256 mismatch'
            }
            Expand-Archive -LiteralPath $zip -DestinationPath "$temp/out"
            [IO.Directory]::Move("$temp/out", $dir)
        } finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }
    return $exe
}

$godot = Get-Engine
$stamp = 'game/.godot/dojo-import'
$revision = "$version $(git rev-parse HEAD:game)"
function Invoke-Check($label, [string[]]$flags) {
    $log = Join-Path $logs "$label.log"
    Write-Host $label
    # Windows PowerShell treats redirected native stderr as error records.
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = 1
    $output = & $godot --path game --headless @flags 2>&1
    $status = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Set-Content -LiteralPath $log -Value $output
    if ($status -ne 0 -or (Select-String -LiteralPath $log -Pattern 'ERROR:|SCRIPT ERROR:|\] FAIL')) {
        Get-Content -LiteralPath $log
        throw "$label failed. Logs kept in $logs"
    }
}

if ($task -eq 'check') {
    $logs = Join-Path ([IO.Path]::GetTempPath()) "plastic-dojo-$([guid]::NewGuid())"
    [void][IO.Directory]::CreateDirectory($logs)
    Write-Host "QA logs in $logs"
    Invoke-Check import @('--import')
    Set-Content $stamp $revision -Encoding Ascii
    Invoke-Check main @('--quit-after', '8')
    $tests = Get-ChildItem game/tests -File -Filter '*_test.gd' | Sort-Object Name
    if (!$tests) { throw 'No test suites found' }
    foreach ($rate in 60,120) {
        foreach ($test in $tests) {
            Invoke-Check "$($test.BaseName)-${rate}hz" @('--fixed-fps', $rate, '--script', "res://tests/$($test.Name)")
        }
    }
    if ($env:KEEP_LOGS -ne '1') { Remove-Item -LiteralPath $logs -Recurse -Force }
    Write-Host '[CHECK] ALL PASSED'
    exit 0
}

$engine = @()
$game = @()
$separator = $false
foreach ($option in $options) {
    if ($separator -or $option -in '--couch','--windowed') { $game += $option }
    elseif ($option -eq '--') { $separator = $true }
    else { $engine += $option }
}

if (!($engine | Where-Object { $_ -in '--import','--version','--help','-h' }) -and
    (!(Test-Path game/.godot/global_script_class_cache.cfg) -or !(Test-Path $stamp) -or
    (Get-Content $stamp -First 1) -ne $revision)) {
    Write-Host 'Importing Plastic Dojo assets...'
    & $godot --path game --headless --import | Out-Host
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    Set-Content $stamp $revision -Encoding Ascii
}
# Pipe to wait for the GUI executable even when started from a console.
& $godot --path game @engine '--' @game | Out-Host
$status = $LASTEXITCODE
if (!$status -and $engine -contains '--import') { Set-Content $stamp $revision -Encoding Ascii }
exit $status
