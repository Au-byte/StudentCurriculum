# Shared by the launcher and the optional bring-your-own-Tomcat workflow.
$ErrorActionPreference='Stop'
$sourceRoot=(Resolve-Path -LiteralPath "$PSScriptRoot\..").ProviderPath
$dependencies=@{}
foreach($spec in ([IO.File]::ReadAllText("$sourceRoot\config\dependencies.json")|ConvertFrom-Json)){
    if($spec.id -notin 'jre','tomcat','mysql','jdbc','bcprov' -or $dependencies.ContainsKey($spec.id) -or
       $spec.file -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._+-]+\.(zip|jar)$' -or $spec.sha256 -notmatch '^[0-9a-f]{64}$'){
        throw '组件清单无效，请检查 config/dependencies.json。'
    }
    $dependencies[$spec.id]=$spec
}
if($dependencies.Count -ne 5){throw '组件清单缺少依赖。'}
$cachePath=if($env:SCS_CACHE_DIR){$env:SCS_CACHE_DIR}else{Join-Path $env:LOCALAPPDATA 'StudentCurriculum\cache'}
if($cachePath -notmatch '^[A-Za-z]:[\\/]'){throw 'SCS_CACHE_DIR 应为本地绝对路径。'}
$cachePath=[IO.Path]::GetFullPath($cachePath)

function Assert-SchoolArtifact([string]$Path,$Spec) {
    if(!(Test-Path -LiteralPath $Path -PathType Leaf) -or
       (Get-Item -LiteralPath $Path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint -or
       (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Spec.sha256){
        throw "组件校验未通过。请核对 $Path 和 config/dependencies.json，或换用新的缓存目录。"
    }
}

function Get-SchoolArtifact([string]$Id,[switch]$Offline) {
    $spec=$dependencies[$Id]
    if(!$spec){throw '未知组件。'}
    $file=Join-Path $cachePath $spec.file
    # Existing developer installs may already have the two original libraries.
    if($Id -in 'jdbc','bcprov'){
        $local=Join-Path "$sourceRoot\WebContent\WEB-INF\lib" $spec.file
        if(Test-Path -LiteralPath $local -PathType Leaf){$file=$local}
    }
    if(!(Test-Path -LiteralPath $file)){
        if($Offline){throw "离线缓存缺少 $file。请先联网运行，或放入清单指定的原版文件。"}
        $curl="$env:SystemRoot\System32\curl.exe"
        if(!(Test-Path -LiteralPath $curl -PathType Leaf)){throw '未找到 Windows curl.exe。可按部署文档准备离线缓存。'}
        [void][IO.Directory]::CreateDirectory($cachePath)
        if((Get-Item -LiteralPath $cachePath).Attributes -band [IO.FileAttributes]::ReparsePoint){throw '请使用普通的本地缓存目录。'}
        $temporary=Join-Path $cachePath ([guid]::NewGuid().ToString('N')+'.part')
        try{
            foreach($url in @($spec.url,$spec.fallback)){
                if(!$url){continue}
                if($url -cnotmatch '^https://(cdn\.mysql\.com|dlcdn\.apache\.org|archive\.apache\.org|github\.com|repo\.maven\.apache\.org)/'){
                    throw '不支持的组件来源。'
                }
                Write-Host "  正在下载并校验 $($spec.file) …"
                $display=if([Console]::IsErrorRedirected -or $Quiet){'--silent'}else{'--progress-bar'}
                & $curl -q --fail --show-error $display --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --retry 2 --speed-time 90 --speed-limit 512 --output $temporary $url
                if(!$LASTEXITCODE){
                    Assert-SchoolArtifact $temporary $spec
                    # Another instance may finish the same download first.
                    try{[IO.File]::Move($temporary,$file)}catch [IO.IOException]{if(!(Test-Path -LiteralPath $file)){throw}}
                    break
                }
            }
            if(!(Test-Path -LiteralPath $file)){
                throw "下载失败。可按 config/dependencies.json 下载原版文件并保存到 $file，再重新启动。"
            }
        }finally{
            if(Test-Path -LiteralPath $temporary -PathType Leaf){Remove-Item -LiteralPath $temporary}
        }
    }
    Assert-SchoolArtifact $file $spec
    return $file
}

function Get-SchoolLibraries([switch]$Offline) {
    $jdbc=Get-SchoolArtifact 'jdbc' -Offline:$Offline
    $crypto=Get-SchoolArtifact 'bcprov' -Offline:$Offline
    return [pscustomobject]@{jdbc=$jdbc;crypto=$crypto;classPath="$jdbc;$crypto"}
}

function Expand-SchoolEngine([string]$Destination,[switch]$Offline) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if(Test-Path -LiteralPath $Destination){throw '临时组件目录已存在。'}
    $archives=@{}
    foreach($id in 'jre','tomcat','mysql'){$archives[$id]=Get-SchoolArtifact $id -Offline:$Offline}
    foreach($id in 'jre','tomcat','mysql'){
        Write-Host "  正在配置 $id …"
        $prefix=$dependencies[$id].root
        $target=[IO.Path]::GetFullPath((Join-Path $Destination $id))+'\'
        $zip=[IO.Compression.ZipFile]::OpenRead($archives[$id])
        try{
            foreach($entry in $zip.Entries){
                if(!$entry.Name -or !$entry.FullName.StartsWith($prefix,[StringComparison]::Ordinal)){continue}
                $name=$entry.FullName.Substring($prefix.Length)
                if($id -eq 'tomcat' -and $name -notmatch '^(LICENSE$|NOTICE$|RELEASE-NOTES$|RUNNING\.txt$|conf/|lib/[^/]+\.jar$|bin/(bootstrap|tomcat-juli)\.jar$)'){continue}
                if($id -eq 'mysql' -and ($name -notmatch '^(LICENSE$|README$|docs/|share/|bin/(mysqld|mysqladmin|mysql)\.exe$|bin/[^/]+\.dll$)' -or $name -match '-debug\.dll$')){continue}
                $path=[IO.Path]::GetFullPath((Join-Path $target $name))
                if($name -match '(^/|:|\\|(^|/)\.{1,2}(/|$))' -or !$path.StartsWith($target,[StringComparison]::Ordinal)){
                    throw '组件目录异常。'
                }
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$path,$false)
            }
        }finally{$zip.Dispose()}
    }
}

function Get-SchoolWebSources {
    # Do not publish IDE settings, local data, arbitrary files or additional JARs into webapps.
    $paths=@('index.jsp','META-INF/context.xml','WEB-INF/web.xml','WEB-INF/screen.jsp','WEB-INF/error.jsp')
    foreach($asset in Get-ChildItem -LiteralPath "$sourceRoot\WebContent\assets" -File){
        if($asset.Name -cmatch '^[a-zA-Z0-9_-]+\.(js|css|webp|svg|png|jpg)$'){$paths+='assets/'+$asset.Name}
    }
    foreach($path in $paths){
        $file=Join-Path "$sourceRoot\WebContent" $path
        if(!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-Item -LiteralPath $file).Attributes -band [IO.FileAttributes]::ReparsePoint){throw "页面文件缺失或为链接 $path"}
        $path
    }
}

function Copy-SchoolWebSources([string]$Destination,$Libraries) {
    foreach($relative in Get-SchoolWebSources){
        $target=Join-Path $Destination $relative
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        [IO.File]::Copy((Join-Path "$sourceRoot\WebContent" $relative),$target,$true)
    }
    [void][IO.Directory]::CreateDirectory("$Destination\WEB-INF\lib")
    [IO.File]::Copy($Libraries.crypto,(Join-Path "$Destination\WEB-INF\lib" $dependencies.bcprov.file),$true)
}
