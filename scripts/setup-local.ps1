# First deployment into an unused, loopback-only Tomcat. Never re-initialize on redeploy.
param(
 [Parameter(Mandatory=$true)][string]$MysqlExe,
 [string]$Database='school_course',
 [string]$JavaHome=$env:JAVA_HOME,
 [string]$TomcatHome=$env:CATALINA_HOME,
 [string]$AdminUser='root',
 [string]$AppUser='scs_app',
 [int]$Port=3306,
 [switch]$Demo,
 [switch]$ExistingDatabase
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\database.ps1"
Assert-SchoolName $Database
Assert-SchoolName $AppUser
if($AppUser -eq $AdminUser -or $AppUser -notmatch '^scs_[a-zA-Z0-9_]{1,25}$'){throw 'Use a new scs_ account.'}
if($ExistingDatabase -and $Demo){throw 'A demo import requires a new database.'}
$tc=(Resolve-Path -LiteralPath $TomcatHome).ProviderPath
$server=[xml][IO.File]::ReadAllText("$tc\conf\server.xml")
if($server.Server.Service.Connector.address -ne '127.0.0.1'){throw 'Bind Tomcat HTTP to 127.0.0.1 before setup.'}
foreach($p in @([int]$server.Server.Service.Connector.port,[int]$server.Server.port)){
    if([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $p){throw "Stop Tomcat. Port $p is occupied."}
}
if((Test-Path -LiteralPath "$tc\conf\student-db.json") -or (Invoke-SchoolSql "SELECT COUNT(*) FROM mysql.user WHERE User='$AppUser'") -ne '0'){
    throw 'Application settings or account already exist. To redeploy use deploy-tomcat.ps1.'
}
if(!(Test-Path -LiteralPath "$JavaHome\bin\javac.exe")){throw 'A JDK with javac is required.'}
if(!$ExistingDatabase){
    & "$PSScriptRoot\init-db.ps1" -MysqlExe $MysqlExe -Database $Database -JavaHome $JavaHome -AdminUser $AdminUser -Port $Port -Demo:$Demo
}
if((Invoke-SchoolSql 'SELECT GROUP_CONCAT(版本 ORDER BY 版本) FROM 迁移记录' $Database) -ne '1,2,3,4'){throw 'Complete the upgrade before deploying.'}
if((Invoke-SchoolSql 'SELECT COUNT(*) FROM 管理员 WHERE 在用=1' $Database) -eq '0'){throw 'No active administrator.'}
if((Invoke-SchoolSql 'SELECT COUNT(*) FROM (SELECT 登录密码 FROM 学生 UNION ALL SELECT 登录密码 FROM 教师 UNION ALL SELECT 登录密码 FROM 管理员) x WHERE 登录密码 NOT LIKE ''$argon2id$%''' $Database) -ne '0'){throw 'Password migration is incomplete.'}
Initialize-SchoolAccount $Database $AppUser $tc
# Never let a long-running process inherit the database administrator's credentials.
$env:MYSQL_PWD=$null
$env:SCS_FIRST_PASSWORD=$null
& "$PSScriptRoot\deploy-tomcat.ps1" -JavaHome $JavaHome -TomcatHome $tc
& "$PSScriptRoot\start-tomcat.ps1" -JavaHome $JavaHome -TomcatHome $tc
