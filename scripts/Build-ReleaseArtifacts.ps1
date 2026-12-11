<#
.SYNOPSIS
    从私有源码树构建 ITHome WinUI v3（Native AOT + Rust Core）的单架构发布产物
    （绿色便携版 zip + 单文件安装版 setup.exe + MSIX 应用包）。

.DESCRIPTION
    本脚本属于「公开门面仓」的编排层，不持有应用源码。源码由 workflow 或调用方
    通过 -SourceRoot 指向本地只读检出目录（应包含 src/ITHome.App/ITHome.App.csproj）。
#>
[CmdletBinding()]
param(
    [string]$SourceRoot = "",
    [ValidateSet("x64", "ARM64")]
    [string]$Platform = "x64",
    [string]$OutputDir = "release-output",
    [string]$Version = "",
    [string]$CertificatePath = "",
    [string]$CertificatePassword = "",
    [string]$TimestampUrl = "",
    [switch]$SkipPortable,
    [switch]$SkipSetup,
    [switch]$RequireSetup,
    [switch]$SkipMsix
)

$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Resolve-FullPath {
    param([Parameter(Mandatory)][string]$Path, [string]$Base = (Get-Location).Path)
    if ([System.IO.Path]::IsPathRooted($Path)) { return $Path }
    return [System.IO.Path]::GetFullPath((Join-Path $Base $Path))
}

# 按宿主机架构优先定位 signtool.exe（兼容 x64 与原生 ARM64 runner），避免依赖 PATH。
function Find-SignTool {
    $hostArch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "x64" }
    $archOrder = if ($hostArch -eq "arm64") { @("arm64", "x64") } else { @("x64", "arm64") }
    $candidates = @()

    $nugetRoot = Join-Path $env:USERPROFILE ".nuget\packages\microsoft.windows.sdk.buildtools"
    if (Test-Path -LiteralPath $nugetRoot) {
        foreach ($arch in $archOrder) {
            $candidates += Get-ChildItem -LiteralPath $nugetRoot -Directory -ErrorAction SilentlyContinue |
                ForEach-Object { Join-Path $_.FullName "bin" } |
                Where-Object { Test-Path -LiteralPath $_ } |
                ForEach-Object { Get-ChildItem -LiteralPath $_ -Directory -ErrorAction SilentlyContinue } |
                ForEach-Object { Join-Path $_.FullName "$arch\signtool.exe" }
        }
    }

    $kitsRoot = "C:\Program Files (x86)\Windows Kits\10\bin"
    if (Test-Path -LiteralPath $kitsRoot) {
        foreach ($arch in $archOrder) {
            $candidates += Get-ChildItem -LiteralPath $kitsRoot -Directory -ErrorAction SilentlyContinue |
                ForEach-Object { Join-Path $_.FullName "$arch\signtool.exe" }
        }
    }

    $found = @($candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique)
    if ($found.Count -eq 0) { return $null }
    return $found[-1]
}

# 从 PATH 或标准安装目录定位 Inno Setup 编译器 ISCC.exe
function Find-InnoSetupCompiler {
    $cmd = Get-Command "ISCC.exe" -ErrorAction SilentlyContinue
    if ($cmd -and (Test-Path -LiteralPath $cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { return $c }
    }
    return $null
}

# 校验 PE Debug Directory Type 20 (EX_DLLCHARACTERISTICS) 的 CET 兼容位已清零（Win10 兼容守卫）
function Assert-PeCetCompatDisabled {
    param([Parameter(Mandatory)][string]$ExePath)

    $bytes = [System.IO.File]::ReadAllBytes($ExePath)
    $peOff = [BitConverter]::ToInt32($bytes, 0x3C)
    $numSections = [BitConverter]::ToUInt16($bytes, $peOff + 6)
    $optSize = [BitConverter]::ToUInt16($bytes, $peOff + 20)
    $optOff = $peOff + 24
    $magic = [BitConverter]::ToUInt16($bytes, $optOff)
    $ddBase = if ($magic -eq 0x20b) { $optOff + 112 } else { $optOff + 96 }
    $debugRva = [BitConverter]::ToUInt32($bytes, $ddBase + 6 * 8)
    $debugSize = [BitConverter]::ToUInt32($bytes, $ddBase + 6 * 8 + 4)
    $secOff = $optOff + $optSize

    if ($debugRva -eq 0 -or $debugSize -eq 0) { return }

    $dOff = -1
    for ($i = 0; $i -lt $numSections; $i++) {
        $s = $secOff + $i * 40
        $vsize = [BitConverter]::ToUInt32($bytes, $s + 8)
        $va = [BitConverter]::ToUInt32($bytes, $s + 12)
        $rawSize = [BitConverter]::ToUInt32($bytes, $s + 16)
        $rawPtr = [BitConverter]::ToUInt32($bytes, $s + 20)
        $span = [Math]::Max($vsize, $rawSize)
        if ($debugRva -ge $va -and $debugRva -lt ($va + $span)) {
            $dOff = $rawPtr + ($debugRva - $va)
            break
        }
    }
    if ($dOff -lt 0) { return }

    $cnt = [int]($debugSize / 28)
    for ($i = 0; $i -lt $cnt; $i++) {
        $eOff = $dOff + $i * 28
        $type = [BitConverter]::ToUInt32($bytes, $eOff + 12)
        if ($type -eq 20) {
            $ptrRaw = [BitConverter]::ToUInt32($bytes, $eOff + 24)
            $flags = [BitConverter]::ToUInt32($bytes, $ptrRaw)
            if (($flags -band 1) -ne 0) {
                throw "CET compatibility bit is unexpectedly enabled on $ExePath (flags=0x$($flags.ToString('X')))"
            }
        }
    }
}

# 运行 dotnet 命令并硬断言 0 条 IL2*/IL3* Native AOT / 裁剪警告
function Invoke-DotnetPublishChecked {
    param(
        [Parameter(Mandatory)][string[]]$Arguments,
        [Parameter(Mandatory)][string]$LogPath,
        [Parameter(Mandatory)][string]$StageName
    )

    if (Test-Path -LiteralPath $LogPath) {
        Remove-Item -LiteralPath $LogPath -Force
    }

    $prevNativePref = $PSNativeCommandUseErrorActionPreference
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        & dotnet @Arguments 2>&1 | Tee-Object -FilePath $LogPath
        $exitCode = $LASTEXITCODE
    }
    finally {
        $PSNativeCommandUseErrorActionPreference = $prevNativePref
    }

    if ($exitCode -ne 0) {
        throw "dotnet publish ($StageName) failed with exit code $exitCode"
    }

    $ilWarnings = @(Select-String -Path $LogPath -Pattern 'warning IL[23]\d+' -ErrorAction SilentlyContinue)
    if ($ilWarnings.Count -gt 0) {
        $sample = ($ilWarnings | Select-Object -First 10 | ForEach-Object { $_.Line }) -join "`n"
        throw "Native AOT / trimming gate failed in $StageName ($($ilWarnings.Count) IL2*/IL3* warnings):`n$sample"
    }
    Write-Host "    AOT/trimming gate passed: 0 IL2*/IL3* warnings"
}

# ---------------------------------------------------------------------------
# 路径与版本解析
# ---------------------------------------------------------------------------

if ([string]::IsNullOrWhiteSpace($SourceRoot)) {
    throw "-SourceRoot is required (path to the private source checkout)."
}
$SourceRoot = Resolve-FullPath $SourceRoot
if (-not (Test-Path -LiteralPath $SourceRoot)) {
    throw "SourceRoot does not exist: $SourceRoot"
}

$projectPath = Join-Path $SourceRoot "src\ITHome.App\ITHome.App.csproj"
if (-not (Test-Path -LiteralPath $projectPath)) {
    throw "v3 project not found under SourceRoot: $projectPath"
}

$projectDir = Split-Path -Parent $projectPath
$manifestPath = Join-Path $projectDir "Package.appxmanifest"
if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw "Package.appxmanifest not found: $manifestPath"
}

[xml]$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8
$ns = New-Object System.Xml.XmlNamespaceManager($manifest.NameTable)
$ns.AddNamespace("m", "http://schemas.microsoft.com/appx/manifest/foundation/windows10")
$identity = $manifest.SelectSingleNode("/m:Package/m:Identity", $ns)
if ($null -eq $identity) { throw "Manifest Identity node is missing." }

$packageName = [string]$identity.Name
$manifestVersion = [string]$identity.Version
$publisher = [string]$identity.Publisher
if ([string]::IsNullOrWhiteSpace($Version)) { $Version = $manifestVersion }
if ($Version -notmatch "^\d+\.\d+\.\d+\.\d+$") {
    throw "Version must be four numeric parts: $Version"
}

$runtimeIdentifier = "win-$($Platform.ToLowerInvariant())"
$rustTarget = if ($Platform -eq "ARM64") { "aarch64-pc-windows-msvc" } else { "x86_64-pc-windows-msvc" }
$OutputDir = Resolve-FullPath $OutputDir

$summary = [ordered]@{
    SourceRoot  = $SourceRoot
    Platform    = $Platform
    RuntimeId   = $runtimeIdentifier
    RustTarget  = $rustTarget
    Version     = $Version
    PackageName = $packageName
    Publisher   = $publisher
    OutputDir   = $OutputDir
    Portable    = ""
    Setup       = ""
    Msix        = ""
    MsixSigned  = $false
}
$summary.GetEnumerator() | ForEach-Object { "{0,-12} {1}" -f $_.Key, $_.Value }

if (Test-Path -LiteralPath $OutputDir) {
    Write-Step "Cleaning output directory"
    Get-ChildItem -LiteralPath $OutputDir -Recurse -Force -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Attributes = "Normal" }
    Remove-Item -LiteralPath $OutputDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$artifactBase = "ITHomeWinUI-$Version-windows-$Platform"
$rustBuiltInPortable = $false

# ---------------------------------------------------------------------------
# 绿色便携版 + 单文件安装版：Native AOT publish -> 校验 -> 剥离 PDB -> zip / setup
# ---------------------------------------------------------------------------

if (-not $SkipPortable) {
    Write-Step "Publishing Native AOT portable build ($Platform / $runtimeIdentifier / $rustTarget)"
    $stageRoot = Join-Path $OutputDir "stage-portable"
    $portableDir = Join-Path $stageRoot "ITHomeWinUI"
    $portableLog = Join-Path $OutputDir "publish-portable-$Platform.log"
    New-Item -ItemType Directory -Force -Path $portableDir | Out-Null

    $publishArgs = @(
        "publish", $projectPath,
        "-c", "Release",
        "-r", $runtimeIdentifier,
        "-p:Platform=$Platform",
        "-p:Version=$Version",
        "-p:AssemblyVersion=$Version",
        "-p:FileVersion=$Version",
        "-p:PublishAot=true",
        "-p:DebugType=none",
        "-p:DebugSymbols=false",
        "-o", $portableDir
    )
    Invoke-DotnetPublishChecked -Arguments $publishArgs -LogPath $portableLog -StageName "portable-$Platform"
    Remove-Item -LiteralPath $portableLog -Force -ErrorAction SilentlyContinue
    $rustBuiltInPortable = $true

    Write-Step "Verifying v3 portable runtime files and Assets"
    $requiredFiles = @(
        "ITHomeWinUI.exe",
        "ITHomeWinUI.exe.manifest",
        "ithome_core.dll",
        "Microsoft.Graphics.Canvas.dll",
        "Microsoft.WindowsAppRuntime.Insights.Resource.dll"
    )
    foreach ($relFile in $requiredFiles) {
        $full = Join-Path $portableDir $relFile
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
            throw "Portable build is missing required file: $relFile ($portableDir)"
        }
    }

    $requiredAssetDirs = @(
        "Assets\ArticleGrade",
        "Assets\ArticleTemplate",
        "Assets\ArticleTemplate\emotion",
        "Assets\ArticleTemplate\grade",
        "Assets\Avatar",
        "Assets\Emotion",
        "Assets\Fonts",
        "Assets\Hls",
        "Assets\Nav",
        "Assets\News",
        "Assets\Quan",
        "Assets\VideoOverlay"
    )
    foreach ($relDir in $requiredAssetDirs) {
        $fullDir = Join-Path $portableDir $relDir
        $fileCount = @(Get-ChildItem -LiteralPath $fullDir -Recurse -File -ErrorAction SilentlyContinue).Count
        if ($fileCount -eq 0) {
            throw "Portable build is missing required asset directory or files: $relDir"
        }
    }

    # 断言 Release Rust DLL 哈希完全一致（杜绝静默回退到 Debug DLL）
    $expectedRustDll = Join-Path $SourceRoot "rust-core\target\$rustTarget\release\ithome_core.dll"
    if (-not (Test-Path -LiteralPath $expectedRustDll -PathType Leaf)) {
        throw "Release Rust DLL not found at expected path: $expectedRustDll"
    }
    $actualRustHash = (Get-FileHash -LiteralPath (Join-Path $portableDir "ithome_core.dll") -Algorithm SHA256).Hash
    $expectedRustHash = (Get-FileHash -LiteralPath $expectedRustDll -Algorithm SHA256).Hash
    if ($actualRustHash -ne $expectedRustHash) {
        throw "ithome_core.dll in portable package does not match Release Rust build."
    }

    # 断言 PE CETCompat 位已清零
    Assert-PeCetCompatDisabled -ExePath (Join-Path $portableDir "ITHomeWinUI.exe")
    Write-Host "    runtime files, 10 asset groups, Release Rust DLL & CETCompat=0 verified."

    # SEC-02：兜底清扫并硬断言 0 调试符号
    Write-Step "Stripping debug symbols (SEC-02)"
    $pdbFiles = @(Get-ChildItem -LiteralPath $portableDir -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in @('.pdb', '.pdbx', '.mdb') })
    if ($pdbFiles.Count -gt 0) {
        $pdbFiles | ForEach-Object { Write-Host "    removing: $($_.Name) ($([math]::Round($_.Length/1KB)) KB)" }
        $pdbFiles | Remove-Item -Force
    }
    else {
        Write-Host "    no debug symbol files found"
    }

    $remaining = @(Get-ChildItem -LiteralPath $portableDir -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in @('.pdb', '.pdbx', '.mdb') })
    if ($remaining.Count -gt 0) {
        throw "Debug symbols still present in portable package: $($remaining.Name -join ', ')"
    }

    Write-Step "Compressing portable package"
    $zipPath = Join-Path $OutputDir "$artifactBase-portable.zip"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory(
        $stageRoot, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
    $summary.Portable = $zipPath
    Write-Host ("    {0} ({1:N1} MB)" -f (Split-Path -Leaf $zipPath), ((Get-Item $zipPath).Length / 1MB))

    if (-not $SkipSetup) {
        $iscc = Find-InnoSetupCompiler
        if ($iscc) {
            Write-Step "Building single-file setup installer ($Platform)"
            $issPath = Join-Path $OutputDir "installer-$Platform.iss"
            $archAllowed = if ($Platform -eq "ARM64") { "arm64" } else { "x64compatible" }
            $iconFile = Join-Path $portableDir "Assets\appicon.ico"
            $iconDirective = if (Test-Path -LiteralPath $iconFile) { "SetupIconFile=$iconFile" } else { "" }

            # AppId 与 DefaultDirName 严格延续 v2，保障 v2 Setup 用户原位无感升级；
            # InstallDelete 在写入新版前清理旧版 v2 遗留的托管 *.dll / *.deps.json（不动 unins000.* 及用户数据）。
            $issContent = @"
[Setup]
AppId={{8E6B3A92-4C1F-4A9E-9D72-6A15E9C21B40}
AppName=IT之家
AppVersion=$Version
AppPublisher=ITHome Community
DefaultDirName={autopf}\ITHomeWinUI
DefaultGroupName=IT之家
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=$archAllowed
ArchitecturesInstallIn64BitMode=$archAllowed
OutputDir=$OutputDir
OutputBaseFilename=$artifactBase-setup
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=yes
UninstallDisplayIcon={app}\ITHomeWinUI.exe
$iconDirective

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式(&D)"; GroupDescription: "附加任务:"

[InstallDelete]
Type: files; Name: "{app}\*.dll"
Type: files; Name: "{app}\*.pdb"
Type: files; Name: "{app}\*.deps.json"
Type: files; Name: "{app}\*.runtimeconfig.json"

[Files]
Source: "$portableDir\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\IT之家"; Filename: "{app}\ITHomeWinUI.exe"
Name: "{autodesktop}\IT之家"; Filename: "{app}\ITHomeWinUI.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\ITHomeWinUI.exe"; Description: "启动 IT之家"; Flags: nowait postinstall skipifsilent
"@
            Set-Content -LiteralPath $issPath -Value $issContent -Encoding UTF8
            & $iscc "/Q" $issPath
            if ($LASTEXITCODE -ne 0) {
                throw "ISCC.exe failed with exit code $LASTEXITCODE"
            }
            Remove-Item -LiteralPath $issPath -Force -ErrorAction SilentlyContinue
            $setupPath = Join-Path $OutputDir "$artifactBase-setup.exe"
            if (-not (Test-Path -LiteralPath $setupPath)) {
                throw "Setup installer was not generated: $setupPath"
            }
            $summary.Setup = $setupPath
            Write-Host ("    {0} ({1:N1} MB)" -f (Split-Path -Leaf $setupPath), ((Get-Item $setupPath).Length / 1MB))
        }
        elseif ($RequireSetup) {
            throw "Inno Setup (ISCC.exe) is required (-RequireSetup) but was not found on this machine."
        }
        else {
            Write-Warning "Inno Setup (ISCC.exe) not found on this machine; skipping *-setup.exe generation."
        }
    }

    Remove-Item -LiteralPath $stageRoot -Recurse -Force
}

# ---------------------------------------------------------------------------
# MSIX：Native AOT dotnet publish + GenerateAppxPackageOnBuild -> 校验 -> 签名
# ---------------------------------------------------------------------------

if (-not $SkipMsix) {
    Write-Step "Building Native AOT MSIX package ($Platform)"
    $appPackages = Join-Path $projectDir "AppPackages"
    $msixLog = Join-Path $OutputDir "publish-msix-$Platform.log"
    if (Test-Path -LiteralPath $appPackages) {
        Get-ChildItem -LiteralPath $appPackages -Recurse -Force -ErrorAction SilentlyContinue |
            ForEach-Object { $_.Attributes = "Normal" }
        Remove-Item -LiteralPath $appPackages -Recurse -Force
    }

    $msixArgs = @(
        "publish", $projectPath,
        "-c", "Release",
        "-r", $runtimeIdentifier,
        "-p:Platform=$Platform",
        "-p:Version=$Version",
        "-p:AssemblyVersion=$Version",
        "-p:FileVersion=$Version",
        "-p:PublishAot=true",
        "-p:WindowsPackageType=MSIX",
        "-p:GenerateAppxPackageOnBuild=true",
        "-p:AppxPackageSigningEnabled=false",
        "-p:DebugType=none",
        "-p:DebugSymbols=false"
    )
    if ($rustBuiltInPortable) {
        $msixArgs += "-p:SkipRustBuild=true"
    }

    Invoke-DotnetPublishChecked -Arguments $msixArgs -LogPath $msixLog -StageName "msix-$Platform"
    Remove-Item -LiteralPath $msixLog -Force -ErrorAction SilentlyContinue

    $packages = @(Get-ChildItem -LiteralPath $appPackages -Recurse -Filter "*.msix" -ErrorAction SilentlyContinue |
        Where-Object {
            $_.FullName -notmatch "\\Dependencies\\" -and
            ($_.Name -like "ITHomeWinUI_*.msix" -or $_.Name -like "ITHome.App_*.msix")
        })
    if ($packages.Count -eq 0) { throw "MSIX package was not generated under $appPackages" }

    $msixPath = Join-Path $OutputDir "$artifactBase.msix"
    Copy-Item -LiteralPath $packages[0].FullName -Destination $msixPath -Force

    # 校验 MSIX 内部契约（SEC-02 0 PDB、Native AOT 0 System.*.dll、核心文件与 Identity/Application 对齐）
    Write-Step "Verifying MSIX payload and manifest identity"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $msixArchive = [System.IO.Compression.ZipFile]::OpenRead($msixPath)
    try {
        $entries = @($msixArchive.Entries | ForEach-Object { $_.FullName })
        $msixPdbs = @($entries | Where-Object { $_ -match '\.(pdb|pdbx|mdb)$' })
        if ($msixPdbs.Count -gt 0) {
            throw "SEC-02 violation: MSIX contains debug symbols: $($msixPdbs -join ', ')"
        }
        $managedSysDlls = @($entries | Where-Object { $_ -like 'System.*.dll' })
        if ($managedSysDlls.Count -gt 0) {
            throw "MSIX appears to contain managed System.*.dll instead of Native AOT binary ($($managedSysDlls.Count) files)."
        }
        foreach ($reqEntry in @("AppxManifest.xml", "resources.pri", "ITHomeWinUI.exe", "ithome_core.dll", "Microsoft.Graphics.Canvas.dll")) {
            if ($entries -notcontains $reqEntry) {
                throw "MSIX is missing required entry: $reqEntry"
            }
        }
        $manifestEntry = $msixArchive.GetEntry("AppxManifest.xml")
        $reader = New-Object System.IO.StreamReader($manifestEntry.Open())
        $packagedManifestXml = [xml]$reader.ReadToEnd()
        $reader.Close()

        $pns = New-Object System.Xml.XmlNamespaceManager($packagedManifestXml.NameTable)
        $pns.AddNamespace("m", "http://schemas.microsoft.com/appx/manifest/foundation/windows10")
        $pkgId = $packagedManifestXml.SelectSingleNode("/m:Package/m:Identity", $pns)
        $pkgApp = $packagedManifestXml.SelectSingleNode("/m:Package/m:Applications/m:Application", $pns)
        if ($pkgId.Name -ne $packageName -or $pkgId.Publisher -ne $publisher) {
            throw "MSIX Identity mismatch: Name=$($pkgId.Name), Publisher=$($pkgId.Publisher)"
        }
        if ($pkgApp.Id -ne "App" -or $pkgApp.Executable -ne "ITHomeWinUI.exe") {
            throw "MSIX Application mismatch: Id=$($pkgApp.Id), Executable=$($pkgApp.Executable)"
        }
        Write-Host "    MSIX verified: $($entries.Count) entries, 0 PDB, 0 System.*.dll, Identity=$($pkgId.Name) / $($pkgId.Version)."
    }
    finally {
        $msixArchive.Dispose()
    }

    if (-not [string]::IsNullOrWhiteSpace($CertificatePath)) {
        Write-Step "Signing MSIX"
        $CertificatePath = Resolve-FullPath $CertificatePath
        if (-not (Test-Path -LiteralPath $CertificatePath)) {
            throw "Certificate not found: $CertificatePath"
        }

        if ([string]::IsNullOrWhiteSpace($CertificatePassword)) {
            $CertificatePassword = $env:SIGNING_CERT_PASSWORD
        }
        if ([string]::IsNullOrWhiteSpace($CertificatePassword)) {
            throw "No certificate password supplied. Pass -CertificatePassword or set SIGNING_CERT_PASSWORD."
        }

        $signTool = Find-SignTool
        if (-not $signTool) {
            throw "signtool.exe not found. Install the Windows SDK or Microsoft.Windows.SDK.BuildTools."
        }
        Write-Host "    signtool: $signTool"

        $signArgs = @("sign", "/fd", "SHA256", "/f", $CertificatePath)
        if (-not [string]::IsNullOrWhiteSpace($CertificatePassword)) {
            $signArgs += @("/p", $CertificatePassword)
        }
        if (-not [string]::IsNullOrWhiteSpace($TimestampUrl)) {
            $signArgs += @("/tr", $TimestampUrl, "/td", "SHA256")
        }
        $signArgs += $msixPath

        & $signTool @signArgs
        if ($LASTEXITCODE -ne 0) { throw "signtool sign failed with exit code $LASTEXITCODE" }

        $signature = Get-AuthenticodeSignature -LiteralPath $msixPath
        $signerSubject = $signature.SignerCertificate.Subject
        if ($signerSubject -ne $publisher) {
            throw "Signer subject mismatch. Manifest Publisher='$publisher' but certificate Subject='$signerSubject'."
        }

        $chain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
        [void]$chain.Build($signature.SignerCertificate)
        $fatalStatuses = @($chain.ChainStatus | Where-Object { $_.Status -ne 'UntrustedRoot' })
        if ($fatalStatuses.Count -gt 0) {
            $details = ($fatalStatuses | ForEach-Object { "$($_.Status): $($_.StatusInformation.Trim())" }) -join "; "
            throw "MSIX signature is not valid: $details"
        }

        if ($chain.ChainStatus -match 'UntrustedRoot') {
            Write-Warning "Signature is cryptographically valid but the certificate is not trusted on this machine; users must trust the published certificate before installing."
        }
        $summary.MsixSigned = $true
        Write-Host "    signature valid, subject: $signerSubject"
    }
    else {
        Write-Warning "No certificate supplied; MSIX is UNSIGNED and cannot be installed until signed."
    }

    $summary.Msix = $msixPath
    Write-Host ("    {0} ({1:N1} MB)" -f (Split-Path -Leaf $msixPath), ((Get-Item $msixPath).Length / 1MB))
}

Write-Step "Release artifacts"
Get-ChildItem -LiteralPath $OutputDir -File | ForEach-Object {
    [pscustomobject]@{
        File   = $_.Name
        SizeMB = [math]::Round($_.Length / 1MB, 1)
        SHA256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
} | Format-Table -AutoSize

# 供 workflow 读取的机器可读摘要
$resultPath = Join-Path $OutputDir "release-summary.json"
[pscustomobject]@{
    version    = $Version
    platform   = $Platform
    publisher  = $publisher
    portable   = if ($summary.Portable) { Split-Path -Leaf $summary.Portable } else { "" }
    setup      = if ($summary.Setup) { Split-Path -Leaf $summary.Setup } else { "" }
    msix       = if ($summary.Msix) { Split-Path -Leaf $summary.Msix } else { "" }
    msixSigned = $summary.MsixSigned
} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $resultPath -Encoding UTF8

Write-Host ""
Write-Host "Summary written to $resultPath" -ForegroundColor Green
