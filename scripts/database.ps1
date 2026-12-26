# Windows PowerShell 5.1+ and MySQL 8.0. Read admin credentials only from the process environment.
$ErrorActionPreference='Stop'
function Assert-SchoolName([string]$Value) {
    if ($Value -notmatch '^[a-zA-Z][a-zA-Z0-9_]{0,47}$') {throw "Invalid local database or account name"}
}
function Invoke-SchoolSql {
    param([string]$Sql,[string]$Db="",[string]$File="")
    if($Db){Assert-SchoolName $Db}
    Assert-SchoolName $AdminUser
    if($Port -lt 1 -or $Port -gt 65535){throw 'Invalid MySQL port'}
    $info=New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName=(Resolve-Path -LiteralPath $MysqlExe).ProviderPath
    $info.Arguments="--no-defaults --protocol=tcp --host=127.0.0.1 --port=$Port --user=$AdminUser --batch --skip-column-names --raw --default-character-set=utf8mb4 $Db"
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardInput=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    $info.StandardOutputEncoding=[Text.Encoding]::UTF8
    $info.StandardErrorEncoding=[Text.Encoding]::UTF8
    $proc=[Diagnostics.Process]::Start($info)
    try {
        $outTask=$proc.StandardOutput.ReadToEndAsync()
        $errTask=$proc.StandardError.ReadToEndAsync()
        if($File) { $bytes=[IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $File).ProviderPath) }
        else { $bytes=[Text.Encoding]::UTF8.GetBytes($Sql) }
        $proc.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
        $proc.StandardInput.Close()
        $proc.WaitForExit()
        if($proc.ExitCode -ne 0){throw ("MySQL failed: "+$errTask.Result.Trim())}
        return $outTask.Result.Trim()
    }finally{$proc.Dispose()}
}
function Initialize-SchoolAccount {
    param([string]$Database,[string]$AppUser,[string]$TomcatHome)
    Assert-SchoolName $Database
    Assert-SchoolName $AppUser
    if($AppUser -eq $AdminUser -or $AppUser -notmatch '^scs_[a-zA-Z0-9_]{1,25}$'){throw 'Use a dedicated scs_ account'}
    $file=Join-Path $TomcatHome 'conf\student-db.json'
    $exists=Invoke-SchoolSql "SELECT COUNT(*) FROM mysql.user WHERE User='$AppUser'"
    if($exists -ne '0' -or (Test-Path -LiteralPath $file)){throw 'Account or protected configuration already exists. Use deploy-tomcat.ps1 to redeploy.'}
    $secret=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N')+'a!3'
    $grants=foreach($hostName in '127.0.0.1','localhost'){
        $who="'$AppUser'@'$hostName'"
        "CREATE USER $who IDENTIFIED BY '$secret';"
        "GRANT SELECT ON $Database.* TO $who;"
        foreach($table in '学生','教师','课程','开课情况','选课情况','学期','管理员','奖惩记录','补考重修记录','学院','专业') {
            "GRANT INSERT,UPDATE ON $Database.$table TO $who;"
        }
        "GRANT INSERT ON $Database.班级 TO $who;"
        "GRANT INSERT ON $Database.操作日志 TO $who;"
        "GRANT DELETE ON $Database.选课情况 TO $who;"
        "GRANT EXECUTE ON PROCEDURE $Database.更新已修学分 TO $who;"
    }
    Invoke-SchoolSql ($grants -join [Environment]::NewLine) | Out-Null
    $cfg=@{Database=$Database;User=$AppUser;Port=$Port;Key=(ConvertTo-SecureString $secret -AsPlainText -Force | ConvertFrom-SecureString)}
    $cfg | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding ASCII
}

# Only hashes are sent through the SQL pipe. Never persist a generated seed file.
function Import-SchoolDemo {
    param([string]$Db,[string]$InputFile,[string]$JavaExe,[string]$ClassPath)
    Assert-SchoolName $Db
    $sample=[IO.File]::ReadAllText($InputFile,[Text.Encoding]::UTF8)
    $parts=$sample.Split([string[]]@('@SCS_DEMO_HASH'),[StringSplitOptions]::None)
    $total=$parts.Length-1
    if($total -ne 35 -or $sample -match '\$argon2(id|i|d)\$'){throw 'Invalid demo template'}
    if(!$env:SCS_DEMO_PASSWORD -or $env:SCS_DEMO_PASSWORD.Trim().Length -lt 10 -or $env:SCS_DEMO_PASSWORD.Length -gt 128){
        throw 'Use a demo password with 10 to 128 characters.'
    }
    $adminKey=$env:MYSQL_PWD
    try {
        $env:MYSQL_PWD=$null
        $encoded=@(& $JavaExe -Xmx192m -cp $ClassPath DemoHashes $total)
        if($LASTEXITCODE -or $encoded.Count -ne $total){throw 'Failed to initialize the demo accounts.'}
    } finally {$env:MYSQL_PWD=$adminKey}
    $text=[Text.StringBuilder]::new($parts[0])
    for($i=0;$i -lt $total;$i++){
        if($encoded[$i] -notmatch '^\$argon2id\$v=19\$m=19456,t=2,p=1\$[A-Za-z0-9+/]{22}\$[A-Za-z0-9+/]{43}$'){throw 'Unexpected credential encoding.'}
        [void]$text.Append("'").Append($encoded[$i]).Append("'").Append($parts[$i+1])
    }
    Invoke-SchoolSql -Sql $text.ToString() -Db $Db | Out-Null
}
