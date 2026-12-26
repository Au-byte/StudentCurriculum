param(
 [Parameter(Mandatory=$true)][string]$MysqlExe,
 [Parameter(Mandatory=$true)][string]$Database,
 [string]$JavaHome=$env:JAVA_HOME,
 [string]$AdminUser='root',
 [int]$Port=3306,
 [switch]$Demo
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\database.ps1"
Assert-SchoolName $Database
if((Invoke-SchoolSql "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='$Database'") -ne '0'){
    throw 'Database already exists. Initialization never overwrites a database.'
}
$root=(Resolve-Path -LiteralPath "$PSScriptRoot\..").ProviderPath
if($Demo) {
    if(!$env:SCS_DEMO_PASSWORD){
        $env:SCS_DEMO_PASSWORD=[Net.NetworkCredential]::new('',(Read-Host '演示账号初始密码，10 至 128 位' -AsSecureString)).Password
    }
    if(!$env:SCS_DEMO_PASSWORD -or $env:SCS_DEMO_PASSWORD.Trim().Length -lt 10 -or $env:SCS_DEMO_PASSWORD.Length -gt 128){
        throw 'Set SCS_DEMO_PASSWORD (10-128 characters) before installing demo data.'
    }
} else {
    if([string]::IsNullOrWhiteSpace($env:SCS_FIRST_PASSWORD) -or $env:SCS_FIRST_PASSWORD.Length -lt 10 -or $env:SCS_FIRST_PASSWORD.Length -gt 128){
        throw 'Set SCS_FIRST_PASSWORD (10-128 characters) for A001 before creating an empty installation.'
    }
}
. "$PSScriptRoot\dependencies.ps1"
$classpath=(Get-SchoolLibraries).classPath
$folder=Join-Path $root ('build\init-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $folder | Out-Null
$helper=if($Demo){'DemoHashes.java'}else{'MigratePasswords.java'}
& "$JavaHome\bin\javac.exe" -encoding UTF-8 -cp "$classpath" -d $folder "$root\src\studentCurriculum\Passwords.java" "$PSScriptRoot\$helper"
if($LASTEXITCODE){throw 'Admin initialization tool did not compile'}
Invoke-SchoolSql "CREATE DATABASE $Database CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci" | Out-Null
Invoke-SchoolSql -File "$root\db\mysql_init.sql" -Db $Database | Out-Null
if($Demo){
    try {
        Import-SchoolDemo -Db $Database -InputFile "$root\db\demo.sql" -JavaExe "$JavaHome\bin\java.exe" -ClassPath "$folder;$classpath"
    } finally { $env:SCS_DEMO_PASSWORD=$null }
} else {
    Invoke-SchoolSql "INSERT INTO 学期(学年,学期,当前,选课开始,选课截止,退课截止,录分截止) VALUES(YEAR(CURDATE()),IF(MONTH(CURDATE())<=6,1,0),1,CURDATE(),CURDATE()+INTERVAL 30 DAY,CURDATE()+INTERVAL 45 DAY,CURDATE()+INTERVAL 165 DAY)" $Database | Out-Null
    & "$JavaHome\bin\java.exe" -cp "$folder;$classpath" MigratePasswords $Database $Port $AdminUser '--init-admin'
    if($LASTEXITCODE){throw 'Initial admin creation failed. Do not deploy.'}
}
$check=Invoke-SchoolSql 'SELECT (SELECT COUNT(*) FROM 迁移记录)=4 AND (SELECT COUNT(*) FROM 学期 WHERE 当前=1)=1 AND (SELECT COUNT(*) FROM 管理员 WHERE 在用=1)=1 AND NOT EXISTS(SELECT 1 FROM 学生 JOIN 学分汇总 USING(学号) WHERE 已修学分总数<>学分)' $Database
if($check -ne '1'){throw 'Database checks failed.'}
Write-Host "New database verified: $Database"
