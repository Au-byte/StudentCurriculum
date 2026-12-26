# Read the actual Git index, including files force-added despite .gitignore.
# No network, database connection or write to the repository.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath "$PSScriptRoot\..").ProviderPath
$git=(Get-Command git.exe -CommandType Application -ErrorAction Stop).Source
$entries=@(& $git -C $root -c core.quotepath=false ls-files --stage)
if($LASTEXITCODE -or !$entries.Count){throw '请在已暂存项目源码的 Git 工作区中运行检查。'}
$issues=[Collections.Generic.List[string]]::new()
$paths=@{}
$utf8=[Text.UTF8Encoding]::new($false,$true)
# This digest covers the reviewed sample with dummy identifiers and telephone numbers.
# Recheck the demo contents before updating it. Git stores db/demo.sql with LF endings.
$demoDigest='95DD80A645B591425DD98588C29C33C5D0185BEA61C60E63305F2C3949A601DD'

function Read-IndexContent([string]$ObjectId){
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$git
    $info.WorkingDirectory=$root
    $info.Arguments='cat-file blob '+$ObjectId
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true
    $process=[Diagnostics.Process]::Start($info)
    $stream=[IO.MemoryStream]::new()
    try{
        $process.StandardOutput.BaseStream.CopyTo($stream)
        $process.WaitForExit()
        if($process.ExitCode){throw '无法读取 Git 索引中的内容。'}
        return ,$stream.ToArray()
    }finally{$process.Dispose();$stream.Dispose()}
}
foreach($record in $entries){
    if($record -notmatch '^100(?:644|755) ([a-f0-9]{40}|[a-f0-9]{64}) 0\s+(.+)$'){
        $issues.Add('存在文件链接、子模块或未解决的合并记录。')
        continue
    }
    $oid,$path=$Matches[1],$Matches[2]
    $paths[$path]=$true
    if($path -notmatch '^((\.gitignore|\.gitattributes|README\.md|LICENSE(?:\.md)?|Start\.cmd|Stop\.cmd|Check\.cmd)|config/(defaults|dependencies)\.json|docs/[\w.-]+\.md|docs/images/(login|dashboard|sections|scheduling|enrollment|timetable|grade-entry|teacher-report)\.webp|db/(demo|mysql_init|migrations/[0-9]+_[a-z_]+)\.sql|scripts/[\w-]+\.(ps1|java)|src/studentCurriculum/\w+\.java|tests/[\w-]+\.(cjs|java|ps1)|WebContent/(index\.jsp|WEB-INF/(screen\.jsp|error\.jsp|web\.xml)|META-INF/context\.xml|assets/[\w-]+\.(css|js|webp|svg)))$'){
        $issues.Add("请检查新增文件类型或位置 $path")
        continue
    }
    $bytes=Read-IndexContent $oid
    if($path -match '\.webp$'){
        $cursor=12
        if($bytes.Length -lt 20 -or [Text.Encoding]::ASCII.GetString($bytes,8,4) -cne 'WEBP'){
            $issues.Add("图片文件格式异常 $path")
            continue
        }
        while($cursor+8 -le $bytes.Length){
            $chunk=[Text.Encoding]::ASCII.GetString($bytes,$cursor,4)
            if($chunk -cnotin 'VP8 ','VP8L','VP8X','ALPH','ICCP'){$issues.Add("请检查图片元数据 $path");break}
            $size=[BitConverter]::ToUInt32($bytes,$cursor+4)
            $cursor+=8+$size+($size%2)
        }
        if($cursor -ne $bytes.Length){$issues.Add("请检查图片附加内容 $path")}
        continue
    }
    $text=$utf8.GetString($bytes)
    if($text -match '(?i)(?:\b[A-Z]:[\\/](?!/)|file:/{3}|[/\\](?:users|home)[/\\][^/\\\s]+|[\w.+-]+@[\w.-]+\.[a-z]{2,}|BEGIN [A-Z ]*PRIVATE KEY|(?:gh[pousr]_|github_pat_)[A-Za-z0-9_]{20,}|\$argon2id\$v=\d+\$m=\d+,[^$]+\$[A-Za-z0-9+/]{22}\$[A-Za-z0-9+/]{43}|(?:password|MYSQL_PWD|SCS_JDBC_PASSWORD)\s*=\s*["''][a-z0-9][^"'']{6,}["''])'){
        $issues.Add("请检查本机路径、邮箱或凭据 $path")
    }
    if($path -ceq 'db/demo.sql'){
        $sha=[Security.Cryptography.SHA256]::Create()
        try{$digest=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')}finally{$sha.Dispose()}
        if($digest -cne $demoDigest -or [regex]::Matches($text,'@SCS_DEMO_HASH').Count -ne 35 -or $text -match '操作日志|IDENTIFIED BY|GRANT |CREATE USER|DEFINER='){
            $issues.Add('演示 SQL 已变化。请人工核对业务数据、演示号码、密码占位符及审计记录。')
        }
    }elseif($text -match '(?<![0-9])[0-9]{17}[0-9Xx](?![0-9])|(?<![0-9])1[3-9][0-9]{9}(?![0-9])|(?<![0-9])0[0-9]{2,3}-[0-9]{7,8}(?![0-9])'){
        $issues.Add("演示数据以外出现疑似证件号或电话 $path")
    }
}
foreach($required in 'README.md','.gitignore','.gitattributes','Start.cmd','Stop.cmd','Check.cmd','db/demo.sql','db/mysql_init.sql','config/defaults.json','config/dependencies.json','scripts/run-local.ps1','scripts/dependencies.ps1','scripts/database.ps1','scripts/DemoHashes.java','src/studentCurriculum/Portal.java','WebContent/WEB-INF/screen.jsp'){
    if(!$paths.ContainsKey($required)){$issues.Add("缺少项目文件 $required")}
}
if($issues.Count){$issues | ForEach-Object { Write-Warning $_ };throw '源码检查未通过。'}
Write-Host "已检查 Git 索引中的 $($entries.Count) 个文件和演示数据摘要。仍需人工检查提交差异和提交身份。"
