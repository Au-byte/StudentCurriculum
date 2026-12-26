param(
 [Parameter(Mandatory=$true)][string]$MysqlExe,
 [Parameter(Mandatory=$true)][string]$Database,
 [Parameter(Mandatory=$true)][string]$BackupDirectory,
 [string]$JavaHome=$env:JAVA_HOME,
 [string]$AdminUser='root',
 [int]$Port=3306
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\database.ps1"
Assert-SchoolName $Database
$root=(Resolve-Path -LiteralPath "$PSScriptRoot\..").ProviderPath
. "$PSScriptRoot\dependencies.ps1"
$classpath=(Get-SchoolLibraries).classPath
$version=Invoke-SchoolSql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$Database' AND table_name='迁移记录'"
if($version -eq '1'){
    $applied=Invoke-SchoolSql 'SELECT GROUP_CONCAT(版本 ORDER BY 版本) FROM 迁移记录' $Database
    if ($applied -ne '1,2,3,4'){throw 'Partly migrated schema. Restore the last verified backup before retrying.'}
    Write-Host 'Schema migrations are already applied. Checking password migration.'
} else {
    $count=Invoke-SchoolSql "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$Database' AND table_type='BASE TABLE'"
    if($count -ne '17'){throw 'Expected the original 17-table course project. Use init-db.ps1 for a fresh installation.'}
    $preflight=@"
SELECT
 (SELECT COUNT(*) FROM (SELECT s.学号,k.课程编号,k.开课学年,k.开课学期 FROM 选课情况 s JOIN 开课情况 k USING(开课编号) GROUP BY s.学号,k.课程编号,k.开课学年,k.开课学期 HAVING COUNT(*)>1) dup)
 +(SELECT COUNT(*) FROM 选课情况 WHERE 成绩<0 OR 成绩>100)
 +(SELECT COUNT(*) FROM 补考重修记录 m LEFT JOIN 选课情况 s USING(学号,开课编号) WHERE s.学号 IS NULL OR m.原成绩 IS NULL OR m.原成绩>=60 OR NOT(m.原成绩<=>s.成绩))
 +(SELECT COUNT(*) FROM (SELECT 身份证号 FROM 学生 WHERE 身份证号 IS NOT NULL GROUP BY 身份证号 HAVING COUNT(*)>1) ids)
 +(SELECT COUNT(*) FROM 课程 c LEFT JOIN 学院 x USING(学院编号) WHERE x.学院编号 IS NULL OR c.学时<=0 OR c.学分<=0)
 +(SELECT COUNT(*) FROM 学生 s JOIN 班级 b USING(班级编号) WHERE NOT(s.专业编号 <=> b.专业编号))
 +(SELECT COUNT(*) FROM 教师 t LEFT JOIN 学院 x USING(学院编号) WHERE x.学院编号 IS NULL);
"@
    if((Invoke-SchoolSql $preflight $Database) -ne '0'){throw 'Inconsistent source data. Review duplicate courses, departments, grades, resits and IDs.'}
}
$folder=Join-Path $root ('build\migration-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $folder | Out-Null
& "$JavaHome\bin\javac.exe" -encoding UTF-8 -cp $classpath -d $folder "$root\src\studentCurriculum\Passwords.java" "$PSScriptRoot\MigratePasswords.java"
if($LASTEXITCODE){throw 'Migration tool did not compile'}
if($version -ne '1'){
    if(!(Test-Path -LiteralPath $BackupDirectory)){New-Item -ItemType Directory -Path $BackupDirectory|Out-Null}
    $backup=Join-Path (Resolve-Path -LiteralPath $BackupDirectory).ProviderPath ($Database+'-'+(Get-Date -Format yyyyMMdd-HHmmss)+'-before.sql')
    if(Test-Path -LiteralPath $backup){throw 'Backup path is occupied.'}
    $dump=Join-Path (Split-Path -Parent $MysqlExe) 'mysqldump.exe'
    & $dump '--no-defaults' '--protocol=tcp' '--host=127.0.0.1' "--port=$Port" "--user=$AdminUser" '--default-character-set=utf8mb4' --single-transaction --quick --routines --events --triggers --hex-blob --skip-lock-tables --no-tablespaces --set-gtid-purged=OFF "--result-file=$backup" $Database
    if($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath $backup -Pattern 'Dump completed' -Quiet)){throw 'Database backup failed'}
    (Get-FileHash -LiteralPath $backup).Hash | Set-Content -LiteralPath "$backup.sha256" -Encoding ASCII
    Write-Host "Verified pre-migration dump $backup"
    foreach($file in (Get-ChildItem -LiteralPath "$root\db\migrations" -File -Filter '*.sql' | Sort-Object Name)){
        Write-Host "Applying $($file.Name)"
        Invoke-SchoolSql -File $file.FullName -Db $Database | Out-Null
    }
}
& "$JavaHome\bin\java.exe" -cp "$folder;$classpath" MigratePasswords $Database $Port $AdminUser
if($LASTEXITCODE){throw 'Password migration did not finish. Do not start the application.'}
$diff=Invoke-SchoolSql "SELECT COUNT(*) FROM 学生 s JOIN 学分汇总 v USING(学号) WHERE s.已修学分总数<>v.学分" $Database
if($diff -ne '0'){throw 'Credit consistency check failed'}
Write-Host "Database verified: $Database"
