# StudentCurriculum source launcher. Compatible with Windows PowerShell 5.1.
[CmdletBinding()]
param(
 [ValidateSet('start','stop','check')][string]$Action='start',
 [switch]$Offline,
 [switch]$NoBrowser,
 [switch]$Quiet
)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.Encoding]::UTF8
if($PSVersionTable.PSEdition -eq 'Desktop'){
    $env:PSModulePath="$PSHOME\Modules"
    foreach($module in @('Microsoft.PowerShell.Utility','Microsoft.PowerShell.Management','Microsoft.PowerShell.Security','CimCmdlets','NetTCPIP')){
        Import-Module "$PSHOME\Modules\$module\$module.psd1" -ErrorAction Stop
    }
}
$utf8=[Text.UTF8Encoding]::new($false)
$base=(Resolve-Path -LiteralPath "$PSScriptRoot\..").ProviderPath
$marker='StudentCurriculum.Source.v1'
$database='course_demo'
$dbUser='scs_demo'
$adminUser='root'
foreach($key in @('JAVA_HOME','JRE_HOME','CATALINA_BASE','CATALINA_HOME','CATALINA_OPTS','CLASSPATH','JAVA_TOOL_OPTIONS','_JAVA_OPTIONS','JAVA_OPTS','JDK_JAVA_OPTIONS','MYSQL_PWD','MYSQL_HOME','MYSQL_TCP_PORT','MYSQL_HOST','SCS_JDBC_PASSWORD','SCS_DEMO_PASSWORD','SCS_FIRST_PASSWORD')){
    [Environment]::SetEnvironmentVariable($key,$null,'Process')
}
if(![Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64'){
    throw '请从 Windows 10 / 11 x64 的文件资源管理器启动 64 位版本。'
}
if(!$env:LOCALAPPDATA -or $env:LOCALAPPDATA -notmatch '^[a-zA-Z]:[\\/]'){throw '未找到可用的本地应用数据目录。'}
$configPath="$base\config\local.json"
if(!(Test-Path -LiteralPath $configPath -PathType Leaf)){$configPath="$base\config\defaults.json"}
try{$config=[IO.File]::ReadAllText($configPath)|ConvertFrom-Json}
catch{throw "无法读取配置 $configPath。可参考 config/defaults.json。"}
if(@($config.PSObject.Properties.Name|Where-Object {$_ -notin 'instance','webPort','mysqlPort','shutdownPort','openBrowser'}).Count){throw '不支持的配置项，请参考 config/defaults.json。'}
if($config.instance -isnot [string] -or $config.instance -cnotmatch '^[a-z][a-z0-9_-]{0,23}$' -or $config.instance -match '^(con|nul|aux|prn|com\d|lpt\d)$'){throw '实例名必须以小写英文字母开头，最多 24 个字符。'}
$wanted=@($config.webPort,$config.mysqlPort,$config.shutdownPort)
if(@($wanted|Where-Object {$_ -notmatch '^\d{4,5}$' -or [int]$_ -lt 1024 -or [int]$_ -gt 65535}).Count -or @($wanted|Sort-Object -Unique).Count -ne 3 -or $config.openBrowser -isnot [bool]){
    throw 'config/local.json 必须包含三个不同的端口（1024 到 65535）和布尔类型的 openBrowser。'
}
$homeDir=[IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA ('StudentCurriculum\instances\'+$config.instance)))

# MySQL 8 can truncate a Windows data path at the first character outside ASCII.
# The alternate path contains no account name or literal SID. No credentials leave this PC.
$alternate=($homeDir -match '[^\x20-\x7e]|;')
try{[void][IO.Path]::GetFullPath("$homeDir\engine\tomcat\work\build-0123456789ab\StudentCurriculum\org\apache\jsp\WEB_002dINF\screen_jsp.class")}
catch [IO.PathTooLongException]{$alternate=$true}
if($alternate){
    if(!$env:ProgramData -or $env:ProgramData -notmatch '^[a-zA-Z]:\\' -or $env:ProgramData -match '[^\x20-\x7e]|;' -or !(Test-Path -LiteralPath $env:ProgramData -PathType Container)){
        throw 'Windows 数据目录不可用。请检查 ProgramData 或使用支持英文路径的 Windows 账号。'
    }
    $key=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value+'|'+$config.instance
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$suffix=[BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($key))).Replace('-','').Substring(0,24)}finally{$sha.Dispose()}
    $homeDir=[IO.Path]::GetFullPath((Join-Path $env:ProgramData ('StudentCurriculum-'+$suffix)))
}
$engine="$homeDir\engine"
$tc="$engine\tomcat"
$jre="$engine\jre"
$javaExe="$jre\bin\java.exe"
$mysqlExe="$engine\mysql\bin\mysql.exe"
$mysqld="$engine\mysql\bin\mysqld.exe"
$mysqladmin="$engine\mysql\bin\mysqladmin.exe"
$helpers="$homeDir\tools"
$logs="$homeDir\logs"
$meta="$homeDir\instance.json"
$ini="$homeDir\my.ini"
$env:MYSQL_TEST_LOGIN_FILE="$homeDir\no-login-paths.cnf"
$env:PATH="$jre\bin;$env:SystemRoot\system32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
$createdDb=$false
$createdWeb=$false
$lock=$null
function Write-Step([string]$Text) { Write-Host ('  '+$Text) -ForegroundColor Cyan }
function Assert-OrdinaryFolder([string]$Dir) {
    if(!(Test-Path -LiteralPath $Dir -PathType Container) -or ((Get-Item -LiteralPath $Dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)){
        throw '运行目录缺失或为链接。请检查本地目录，系统不会改写其他位置。'
    }
}
function Protect-LocalValue([string]$Value) {
    return (ConvertTo-SecureString $Value -AsPlainText -Force | ConvertFrom-SecureString)
}
function Read-LocalValue([string]$Cipher) {
    try {return [Net.NetworkCredential]::new('',($Cipher|ConvertTo-SecureString)).Password}
    catch {throw '无法解密当前实例的凭据。请使用初始化时的 Windows 账号。'}
}
function Save-Instance {
    $newFile="$homeDir\state-"+[guid]::NewGuid().ToString('N')+'.tmp'
    [IO.File]::WriteAllText($newFile,($state|ConvertTo-Json -Depth 4),$utf8)
    if(Test-Path -LiteralPath $meta){[IO.File]::Replace($newFile,$meta,[System.Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($newFile,$meta)}
}
function Get-BuildStamp {
    # Changes to the Java sources and web resources require recompilation.
    # No live database, credentials or machine path is included in this fingerprint.
    $names=@('scripts/DemoHashes.java')
    foreach($file in Get-ChildItem -LiteralPath "$base\src\studentCurriculum" -Filter '*.java' -File){
        $names+='src/studentCurriculum/'+$file.Name
    }
    foreach($file in Get-SchoolWebSources){$names+='WebContent/'+$file}
    foreach($name in 'src/studentCurriculum/Portal.java','WebContent/assets/portal.css','WebContent/assets/portal.js','WebContent/assets/login-theme.js','WebContent/assets/lake-morning.webp','WebContent/assets/lake-evening.webp','WebContent/assets/lake-morning-tall.webp','WebContent/assets/lake-evening-tall.webp'){
        if($name -notin $names){throw "项目文件缺失 $name"}
    }
    $lines=foreach($name in ($names|Sort-Object)){
        $path=Join-Path $base $name
        if((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint){throw "不支持的文件链接 $name"}
        $name+' '+(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    }
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return [BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes(($lines -join '|')))).Replace('-','')}
    finally{$sha.Dispose()}
}
function Get-InstalledLibraries {
    $jdbc=Join-Path "$engine\lib" $dependencies.jdbc.file
    $crypto=Join-Path "$engine\lib" $dependencies.bcprov.file
    Assert-SchoolArtifact $jdbc $dependencies.jdbc
    Assert-SchoolArtifact $crypto $dependencies.bcprov
    return [pscustomobject]@{jdbc=$jdbc;crypto=$crypto}
}
function Test-SchoolLayout {
    foreach($file in 'db/mysql_init.sql','db/demo.sql','scripts/database.ps1','scripts/DemoHashes.java'){
        if(!(Test-Path -LiteralPath (Join-Path $base $file) -PathType Leaf)){throw "项目文件缺失 $file"}
    }
    $demo=[IO.File]::ReadAllText("$base\db\demo.sql")
    if([regex]::Matches($demo,'@SCS_DEMO_HASH').Count -ne 35 -or $demo -match '\$argon2(id|i|d)\$|CREATE USER|GRANT |IDENTIFIED BY|操作日志'){
        throw '演示数据模板不完整或含有不应导入的账号记录。'
    }
}
function Open-PrivateHome {
    $parent=Split-Path -Parent $homeDir
    $vendor=Split-Path -Parent $parent
    foreach($dir in @($vendor,$parent)){
        if(!(Test-Path -LiteralPath $dir)){[void][IO.Directory]::CreateDirectory($dir)}
        Assert-OrdinaryFolder $dir
    }
    $self=[Security.Principal.WindowsIdentity]::GetCurrent().User
    $permitted=@($self.Value,'S-1-5-18','S-1-5-32-544')
    if(!(Test-Path -LiteralPath $homeDir)){
        $acl=[Security.AccessControl.DirectorySecurity]::new()
        $acl.SetAccessRuleProtection($true,$false)
        $acl.SetOwner($self)
        foreach($id in $permitted){
            $sid=[Security.Principal.SecurityIdentifier]::new($id)
            $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
        }
        if($PSVersionTable.PSEdition -eq 'Desktop'){
            [void][IO.Directory]::CreateDirectory($homeDir,$acl)
        }else{
            [IO.FileSystemAclExtensions]::Create([IO.DirectoryInfo]::new($homeDir),$acl)
        }
    }
    Assert-OrdinaryFolder $homeDir
    $currentAcl=Get-Acl -LiteralPath $homeDir
    if(!$currentAcl.AreAccessRulesProtected -or $currentAcl.GetOwner([Security.Principal.SecurityIdentifier]).Value -ne $self.Value){
        throw '实例目录不属于当前用户，已停止。请另选 config/local.json 中的 instance 名称。'
    }
    foreach($ace in $currentAcl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])){
        if($ace.AccessControlType -eq 'Allow' -and $ace.IdentityReference.Value -notin $permitted){throw '为保护本地数据，请将实例目录设为仅本用户和系统管理员可访问。'}
    }
    try{$script:lock=[IO.File]::Open("$homeDir\launcher.lock",'OpenOrCreate','ReadWrite','None')}
    catch{throw '已有启动或停止操作正在进行。请稍后重试。'}
}
function Test-Listening([int]$Number) {
    return ([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $Number)
}
function Find-FreePort([int]$Preferred,[int[]]$Reserved) {
    for($j=0;$j -lt 65;$j++){
        $n=if(!$j -or ($Preferred+$j) -le 65535){$Preferred+$j}else{18088+$j}
        if($n -in $Reserved -or (Test-Listening $n)){continue}
        $probe=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$n)
        try{$probe.ExclusiveAddressUse=$true;$probe.Start();return $n}catch{continue}finally{$probe.Stop()}
    }
    throw '找不到空闲端口。请在 config/local.json 中更换首选端口。'
}
function Test-Owner([int]$Number,[string]$Exe,[string]$Argument) {
    if(!(Test-Listening $Number)){return $false}
    $listeners=@(Get-NetTCPConnection -LocalPort $Number -State Listen -ErrorAction Stop)
    if($listeners.Count -ne 1 -or $listeners[0].LocalAddress -ne '127.0.0.1'){return $false}
    $owner=Get-CimInstance Win32_Process -Filter ('ProcessId='+$listeners[0].OwningProcess)
    if(!$owner -or $owner.ExecutablePath -ine $Exe -or !$owner.CommandLine){return $false}
    return $owner.CommandLine.Replace('"','').Contains($Argument)
}
function Test-OurDb {return (Test-Owner $state.mysql $mysqld '--defaults-file=my.ini')}
function Test-OurWeb {
    return ((Test-Owner $state.http $javaExe "-Dcatalina.base=$tc ") -and (Test-Owner $state.shutdown $javaExe "-Dcatalina.base=$tc "))
}
function Set-FreePorts {
    $script:hasDb=Test-OurDb
    $script:hasWeb=Test-OurWeb
    if($hasWeb -and !$hasDb){throw '本实例的网页服务仍在运行，数据库已停止。请先执行 Stop.cmd 再启动。'}
    if($hasWeb){return}
    # Do not adopt a different app's port. Even subsequent starts can select a new free port.
    $state.http=Find-FreePort ([int]$config.webPort) @([int]$state.mysql)
    if(!$hasDb){$state.mysql=Find-FreePort ([int]$config.mysqlPort) @([int]$state.http)}
    $state.shutdown=Find-FreePort ([int]$config.shutdownPort) @([int]$state.mysql,[int]$state.http)
    Save-Instance
}

function Initialize-Engine {
    if(!(Test-Path -LiteralPath $engine)){
        if($state.phase -ne 'new'){throw '已有实例缺少运行组件，请保留数据并检查环境目录。'}
        Write-Step '首次启动，正在准备本地运行组件…'
        $stage=Join-Path $homeDir ('unpack-'+[guid]::NewGuid().ToString('N').Substring(0,8))
        $libs=Get-SchoolLibraries -Offline:$Offline
        Expand-SchoolEngine -Destination $stage -Offline:$Offline
        [void][IO.Directory]::CreateDirectory("$stage\lib")
        foreach($jar in $libs.jdbc,$libs.crypto){
            [IO.File]::Copy($jar,(Join-Path "$stage\lib" ([IO.Path]::GetFileName($jar))))
        }
        if([IO.Path]::GetFullPath($stage) -cne $stage -or (Resolve-Path -LiteralPath $stage).ProviderPath -cne $stage -or [IO.Path]::GetFullPath($engine) -cne "$homeDir\engine"){throw '环境目录异常。'}
        [IO.Directory]::Move($stage,$engine)
    }
    foreach($dir in @($engine,$tc,$jre,"$engine\mysql")){Assert-OrdinaryFolder $dir}
    foreach($dir in @("$engine\mysql\lib\plugin","$tc\logs","$tc\work","$tc\temp","$tc\apps",$logs,$helpers)){
        [void][IO.Directory]::CreateDirectory($dir)
        Assert-OrdinaryFolder $dir
    }
    foreach($exe in @($mysqld,$mysqlExe,$mysqladmin,$javaExe,"$tc\bin\bootstrap.jar","$tc\lib\ecj-4.20.jar")){
        if(!(Test-Path -LiteralPath $exe -PathType Leaf)){throw "运行组件不完整，缺少 $([IO.Path]::GetFileName($exe))。"}
    }
    & $mysqlExe '--no-defaults' '--version' |Out-Null
    if($LASTEXITCODE){throw 'MySQL 无法加载。请检查 Windows x64 和 Visual C++ 运行库。'}
}
function Install-WebFiles {
    $libs=Get-InstalledLibraries
    $driver=Join-Path "$tc\lib" $dependencies.jdbc.file
    if(!(Test-Path -LiteralPath $driver)){[IO.File]::Copy($libs.jdbc,$driver)}
    Assert-SchoolArtifact $driver $dependencies.jdbc
    if($state.build -eq $buildStamp -and (Test-Path -LiteralPath "$classes\studentCurriculum\Portal.class") -and
       (Test-Path -LiteralPath "$helpers\DemoHashes.class") -and (Test-Path -LiteralPath "$web\WEB-INF\screen.jsp")){
        Assert-SchoolArtifact (Join-Path "$web\WEB-INF\lib" $dependencies.bcprov.file) $dependencies.bcprov
        return
    }
    Write-Step '正在编译项目源码…'
    [void][IO.Directory]::CreateDirectory($classes)
    foreach($dir in "$tc\apps\$buildId",$web,$classes){Assert-OrdinaryFolder $dir}
    $sources=@(Get-ChildItem -LiteralPath "$base\src\studentCurriculum" -Filter '*.java' -File|ForEach-Object {$_.FullName})
    Copy-SchoolWebSources -Destination $web -Libraries $libs
    # Tomcat includes Eclipse JDT, so no pre-installed system compiler is required.
    $lib=Join-Path "$web\WEB-INF\lib" $dependencies.bcprov.file
    $cp="$tc\lib\servlet-api.jar;$tc\lib\jsp-api.jar;$lib"
    $compiler=@('-Xmx256m','-Dfile.encoding=UTF-8','-cp',"$tc\lib\ecj-4.20.jar",'org.eclipse.jdt.internal.compiler.batch.Main','-1.8','-proc:none','-warn:none','-encoding','UTF-8')
    & $javaExe @compiler -cp $cp -d $classes @sources
    if($LASTEXITCODE -or !(Test-Path -LiteralPath "$classes\studentCurriculum\Portal.class")){throw '项目编译失败，请检查上面的编译提示。'}
    & $javaExe @compiler -cp "$classes;$lib" -d $helpers "$base\scripts\DemoHashes.java"
    if($LASTEXITCODE -or !(Test-Path -LiteralPath "$helpers\DemoHashes.class")){throw '初始化工具编译失败。'}
    $state.build=$buildStamp
    Save-Instance
}
function Write-LocalSettings {
    if(!$hasDb){
        $my=@"
[mysqld]
port=$($state.mysql)
bind-address=127.0.0.1
mysqlx=OFF
secure-file-priv=NULL
pid-file=course.pid
character-set-server=utf8mb4
collation-server=utf8mb4_unicode_ci
innodb-buffer-pool-size=64M
max_connections=80
skip-log-bin
default-time-zone=+08:00
"@
        [IO.File]::WriteAllText($ini,$my,[Text.Encoding]::ASCII)
    }
    $xml=@"
<?xml version="1.0" encoding="UTF-8"?>
<Server address="127.0.0.1" port="$($state.shutdown)" shutdown="$($state.stopToken)">
  <Service name="Catalina">
    <Connector address="127.0.0.1" port="$($state.http)" protocol="HTTP/1.1"
        connectionTimeout="20000" URIEncoding="UTF-8" maxThreads="60" />
    <Engine name="Catalina" defaultHost="localhost">
      <Host name="localhost" appBase="apps/$buildId" workDir="work/build-$buildId" unpackWARs="false" autoDeploy="false">
        <Valve className="org.apache.catalina.valves.ErrorReportValve" showReport="false" showServerInfo="false"/>
      </Host>
    </Engine>
  </Service>
</Server>
"@
    [IO.File]::WriteAllText("$tc\conf\server.xml",$xml,$utf8)
    $ctx=[IO.File]::ReadAllText("$base\WebContent\META-INF\context.xml").Replace('__DATABASE__',$database).Replace('__PORT__',[string]$state.mysql).Replace('__USER__',$dbUser)
    $ctx=$ctx.Replace('<Context ',('<Context sessionCookieName="SCSDEMO'+$state.id+'" '))
    if(!([xml]$ctx).Context.Resource.url.StartsWith("jdbc:mysql://127.0.0.1:$($state.mysql)/$database?")){throw '数据源配置异常。'}
    [IO.File]::WriteAllText("$web\META-INF\context.xml",$ctx,$utf8)
}
function Initialize-Storage {
    if($state.phase -ne 'new'){
        Assert-OrdinaryFolder "$homeDir\data"
        if(!(Test-Path -LiteralPath "$homeDir\data\auto.cnf")){throw '已安装实例缺少数据文件，已停止以保护原有数据。'}
        return
    }
    if(Test-Path -LiteralPath "$homeDir\data"){throw '发现已有数据目录，已停止以避免覆盖。请查看 docs/deployment.md。'}
    Write-Step '正在创建独立的 MySQL 数据目录…'
    [void][IO.Directory]::CreateDirectory("$homeDir\data")
    # A newly initialized, offline server gets a temporary password from MySQL.
    # Its console is discarded. No server password is read from existing logs or config.
    $setup=[Diagnostics.ProcessStartInfo]::new()
    $setup.FileName=$mysqld
    $setup.WorkingDirectory=$homeDir
    $setup.Arguments='--no-defaults "--datadir='+$homeDir+'\data" --initialize --console --skip-networking --mysqlx=OFF --skip-log-bin'
    $setup.UseShellExecute=$false
    $setup.CreateNoWindow=$true
    $setup.RedirectStandardError=$true
    $setup.RedirectStandardOutput=$true
    $process=[Diagnostics.Process]::Start($setup)
    try{
        $outTask=$process.StandardOutput.ReadToEndAsync()
        $errTask=$process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        if($process.ExitCode -ne 0){
            $reason=($errTask.Result -split '\r?\n'|Where-Object {$_ -match '\[ERROR\]' -and $_ -notmatch 'password'}|Select-Object -First 1)
            throw "无法初始化 MySQL（进程代码 $($process.ExitCode)），请检查磁盘空间及运行库。$reason"
        }
    }finally{$process.Dispose()}
    if(!(Test-Path -LiteralPath "$homeDir\data\auto.cnf")){throw 'MySQL 初始目录未就绪。'}
    $state.phase='initialized'
    Save-Instance
}
function Start-DemoDatabase {
    if($hasDb){return}
    Write-Step "启动本地数据库  127.0.0.1:$($state.mysql)"
    $params='--defaults-file=my.ini "--datadir='+$homeDir+'\data" --log-error=demo.err'
    $bootstrap=$null
    if($state.phase -eq 'initialized'){
        # Bootstrap only this newly created private directory. Never apply to an existing installation.
        $initial=Read-LocalValue $state.admin
        if($initial -notmatch '^[a-f0-9]{48}Aa!8$'){throw '初始化配置无效。'}
        $leaf='setup-'+$state.id+'.sql'
        $bootstrap=Join-Path "$homeDir\data" $leaf
        if(Test-Path -LiteralPath $bootstrap){throw '上次初始化未正常结束，请检查说明。'}
        [IO.File]::WriteAllText($bootstrap,("ALTER USER 'root'@'localhost' IDENTIFIED BY '"+$initial+"';"+[Environment]::NewLine),[Text.Encoding]::ASCII)
        $params+=' "--init-file='+$bootstrap+'"'
    }
    try{
        $proc=Start-Process -FilePath $mysqld -WorkingDirectory $homeDir -ArgumentList $params -WindowStyle Hidden -PassThru
        $script:createdDb=$true
        for($i=0;$i -lt 150;$i++){
            if($proc.HasExited){throw "数据库进程已退出，请查看 $homeDir\data\demo.err"}
            if(Test-Listening $state.mysql){
                if(!(Test-OurDb)){throw '数据库端口被其他应用占用，没有连接或关闭该应用。'}
                return
            }
            Start-Sleep -Milliseconds 400
        }
        throw "数据库启动超时，请查看 $homeDir\data\demo.err"
    } finally{
        if($bootstrap -and (Test-Path -LiteralPath $bootstrap -PathType Leaf) -and [IO.Path]::GetFullPath($bootstrap) -ceq "$homeDir\data\setup-$($state.id).sql"){
            Remove-Item -LiteralPath $bootstrap -ErrorAction Stop
        }
    }
}

function Assert-SchoolServer {
    $idLine=Get-Content -LiteralPath "$homeDir\data\auto.cnf" -Encoding ASCII|Where-Object {$_ -match '^server-uuid='}
    if(!$idLine -or $idLine -notmatch '^server-uuid=([a-fA-F0-9-]{36})$'){throw '无法确认本地实例标识。'}
    $instanceId=$Matches[1]
    $actual=Invoke-SchoolSql "SELECT CONCAT(@@server_uuid,'/',@@port)"
    if($actual -ne "$instanceId/$($state.mysql)"){throw '数据库与实例标识不匹配，已停止。'}
}
function Initialize-SchoolData {
    $env:MYSQL_PWD=Read-LocalValue $state.admin
    try{
        Assert-SchoolServer
        if($state.phase -eq 'initialized'){$state.phase='database';Save-Instance}
        $install=($state.phase -eq 'database')
        if($install){
            Write-Step '正在导入演示课表，并为账号生成独立的密码记录…'
            $exists=Invoke-SchoolSql "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='$database'"
            if($exists -eq '0'){
                Invoke-SchoolSql "CREATE DATABASE $database CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci" |Out-Null
                Invoke-SchoolSql -File "$base\db\mysql_init.sql" -Db $database |Out-Null
            }
            if((Invoke-SchoolSql 'SELECT GROUP_CONCAT(版本 ORDER BY 版本) FROM 迁移记录' $database) -ne '1,2,3,4'){throw '上次初始化不完整，已保留现有数据。'}
            if((Invoke-SchoolSql 'SELECT (SELECT COUNT(*) FROM 管理员)+(SELECT COUNT(*) FROM 学生)+(SELECT COUNT(*) FROM 教师)+(SELECT COUNT(*) FROM 学期)' $database) -eq '0'){
                $env:SCS_DEMO_PASSWORD=Read-LocalValue $state.first
                try{
                    Import-SchoolDemo -Db $database -InputFile "$base\db\demo.sql" -JavaExe $javaExe -ClassPath "$helpers;$classes;$web\WEB-INF\lib\$($dependencies.bcprov.file)"
                } finally {$env:SCS_DEMO_PASSWORD=$null}
            }
            $initCounts=Invoke-SchoolSql @'
SELECT CONCAT_WS('/',(SELECT COUNT(*) FROM 学生),(SELECT COUNT(*) FROM 教师),(SELECT COUNT(*) FROM 管理员),
 (SELECT COUNT(*) FROM 课程),(SELECT COUNT(*) FROM 开课情况 WHERE 周几 IS NOT NULL),
 (SELECT COUNT(*) FROM 选课情况),(SELECT COUNT(成绩) FROM 选课情况),
 (SELECT COUNT(*) FROM 操作日志),(SELECT COUNT(*) FROM 学生 JOIN 学分汇总 USING(学号) WHERE 已修学分总数<>学分),
 (SELECT COUNT(DISTINCT 身份证号) FROM 学生 WHERE CHAR_LENGTH(身份证号)=18),
 (SELECT COUNT(电话) FROM 教师 WHERE CHAR_LENGTH(电话)>0),(SELECT COUNT(联系电话) FROM 学院 WHERE CHAR_LENGTH(联系电话)>0),
 (SELECT COUNT(DISTINCT 登录密码) FROM (SELECT 登录密码 FROM 学生 UNION ALL SELECT 登录密码 FROM 教师 UNION ALL SELECT 登录密码 FROM 管理员) s
 WHERE 登录密码 LIKE '$argon2id$%'))
'@ $database
            if($initCounts -ne '24/10/1/12/14/108/96/0/0/24/10/3/35'){throw '演示数据计数校验未通过，已停止启动。'}
            if(!(Test-Path -LiteralPath "$tc\conf\student-db.json")){
                Initialize-SchoolAccount $database $dbUser $tc
            }
        }
        $cred=[IO.File]::ReadAllText("$tc\conf\student-db.json")|ConvertFrom-Json
        if($cred.User -ne $dbUser -or $cred.Database -ne $database){throw '现有应用配置与数据库不匹配。'}
        if([int]$cred.Port -ne [int]$state.mysql){
            $cred.Port=[int]$state.mysql
            [IO.File]::WriteAllText("$tc\conf\student-db.json",($cred|ConvertTo-Json),$utf8)
        }
        $env:MYSQL_PWD=Read-LocalValue $cred.Key
        $adminUser=$dbUser
        if((Invoke-SchoolSql 'SELECT COUNT(*) FROM 迁移记录' $database) -ne '4'){throw '应用数据库访问检查失败。'}
        if($install){$state.phase='ready';Save-Instance}
    } finally{$env:MYSQL_PWD=$null}
}
function Get-Url {return "http://127.0.0.1:$($state.http)/StudentCurriculum/"}
function Test-LoginPage {
    try{
        $r=Invoke-WebRequest -UseBasicParsing -Uri (Get-Url) -MaximumRedirection 0 -TimeoutSec 8
        return ($r.StatusCode -eq 200 -and $r.Content.Contains('id="login-name"') -and $r.Content.Contains('id="portal-title"'))
    }catch{return $false}
}
function Start-SchoolWeb {
    if($hasWeb){
        if(!(Test-LoginPage)){throw '本实例正在运行，登录页暂时不可用。请用 Stop.cmd 后重试。'}
        return
    }
    Write-Step '启动 Tomcat，检查登录页面…'
    $cfg=[IO.File]::ReadAllText("$tc\conf\student-db.json")|ConvertFrom-Json
    $argsList=@('-Xms48m','-Xmx384m','-Dfile.encoding=UTF-8','-Duser.timezone=Asia/Shanghai',
        ('"-Djava.util.logging.config.file='+$tc+'\conf\logging.properties"'),
        '-Djava.util.logging.manager=org.apache.juli.ClassLoaderLogManager',
        '-Dorg.apache.tomcat.util.digester.PROPERTY_SOURCE=org.apache.tomcat.util.digester.EnvironmentPropertySource',
        '--add-opens=java.base/java.lang=ALL-UNNAMED','--add-opens=java.base/java.io=ALL-UNNAMED',
        '--add-opens=java.base/java.util=ALL-UNNAMED','--add-opens=java.base/java.util.concurrent=ALL-UNNAMED',
        '--add-opens=java.rmi/sun.rmi.transport=ALL-UNNAMED',
        ('"-Dcatalina.base='+$tc+'"'),('"-Dcatalina.home='+$tc+'"'),('"-Djava.io.tmpdir='+$tc+'\temp"'),
        '-cp',('"'+$tc+'\bin\bootstrap.jar;'+$tc+'\bin\tomcat-juli.jar"'),'org.apache.catalina.startup.Bootstrap','start')
    try {
        $env:SCS_JDBC_PASSWORD=Read-LocalValue $cfg.Key
        $proc=Start-Process -FilePath $javaExe -WorkingDirectory "$tc\bin" -ArgumentList $argsList -WindowStyle Hidden -PassThru -RedirectStandardOutput "$logs\web.out.log" -RedirectStandardError "$logs\web.err.log"
        $script:createdWeb=$true
    }finally{$env:SCS_JDBC_PASSWORD=$null}
    for($i=0;$i -lt 130;$i++){
        if($proc.HasExited){break}
        if((Test-Listening $state.http) -and (Test-Listening $state.shutdown) -and (Test-LoginPage)){
            if(!(Test-OurWeb)){throw '网页进程不是本实例，已停止。'}
            return
        }
        Start-Sleep -Milliseconds 400
    }
    throw "网页未能启动，请查看 $logs\web.err.log"
}
function Stop-SchoolWeb {
    if(!(Test-OurWeb)){
        if((Test-Owner $state.http $javaExe "-Dcatalina.base=$tc ") -or (Test-Owner $state.shutdown $javaExe "-Dcatalina.base=$tc ")){
            throw '网页服务只启动了一部分，未关闭数据库。请稍后再试。'
        }
        return
    }
    Write-Step '正在关闭网页服务…'
    $proc=Get-Process -Id (Get-NetTCPConnection -State Listen -LocalPort $state.http).OwningProcess
    $socket=[Net.Sockets.TcpClient]::new()
    try{
        $socket.Connect('127.0.0.1',[int]$state.shutdown)
        $bytes=[Text.Encoding]::ASCII.GetBytes($state.stopToken)
        $socket.GetStream().Write($bytes,0,$bytes.Length)
    }finally{$socket.Dispose()}
    if(!$proc.WaitForExit(30000)){throw '网页服务正在退出，请稍后再试。'}
}
function Stop-SchoolDatabase {
    if(!(Test-OurDb)){return}
    Write-Step '正在保存数据并正常关闭 MySQL…'
    $proc=Get-Process -Id (Get-NetTCPConnection -State Listen -LocalPort $state.mysql).OwningProcess
    try {
        $env:MYSQL_PWD=Read-LocalValue $state.admin
        Assert-SchoolServer
        & $mysqladmin --no-defaults --protocol=tcp --host=127.0.0.1 "--port=$($state.mysql)" --user=root shutdown
        if($LASTEXITCODE -or !$proc.WaitForExit(45000)){throw '数据库仍在退出，请稍后重试。'}
    }finally{$env:MYSQL_PWD=$null}
}

function Show-Ready {
    $url=Get-Url
    Write-Host ''
    Write-Host "  学生选课管理系统已就绪    $url" -ForegroundColor Green
    Write-Host "  本地演示    学生 202406060103    教师 T0007    管理员 A001"
    if(!$Quiet -and ![Console]::IsOutputRedirected){
        Write-Host ('  本实例初始密码    '+(Read-LocalValue $state.first)) -ForegroundColor Yellow
        Write-Host '  仅未改密的演示账号可使用。首次登录需要修改，之后使用各自的新密码。'
    }
    Write-Host '  关闭本窗口不影响运行。使用结束请双击 Stop.cmd。'
    if($config.openBrowser -and !$NoBrowser -and !$Quiet -and ![Console]::IsOutputRedirected){
        try{Start-Process -FilePath $url}catch{Write-Host '  请复制上方地址到浏览器。'}
    }
}
try{
    Write-Host ''
    Write-Host '  学生选课管理系统    本地运行助手' -ForegroundColor White
    Write-Host ''
    if($alternate){Write-Host "  为兼容系统路径，使用当前用户的专属实例目录    $homeDir"}
    if($Action -eq 'stop' -and !(Test-Path -LiteralPath $meta)){
        Write-Host '  当前实例尚未安装，无需停止。';return
    }
    if($Action -ne 'stop'){
        . "$PSScriptRoot\dependencies.ps1"
        Test-SchoolLayout
        $buildStamp=Get-BuildStamp
        $buildId=$buildStamp.Substring(0,12)
        $web="$tc\apps\$buildId\StudentCurriculum"
        $classes="$web\WEB-INF\classes"
        $runtimeId=(@('jre','tomcat','mysql','jdbc','bcprov')|ForEach-Object {$dependencies[$_].sha256}) -join ':'
    }
    if($Action -eq 'check' -and !(Test-Path -LiteralPath $meta)){
        Write-Host '  已检查源码和初始化模板。尚未创建实例。' -ForegroundColor Green
        Write-Host "  组件缓存    $cachePath"
        foreach($name in 'jre','tomcat','mysql','jdbc','bcprov'){
            $spec=$dependencies[$name]
            $file=Join-Path $cachePath $spec.file
            if($name -in 'jdbc','bcprov' -and (Test-Path -LiteralPath "$base\WebContent\WEB-INF\lib\$($spec.file)")){
                $file="$base\WebContent\WEB-INF\lib\$($spec.file)"
            }
            if(Test-Path -LiteralPath $file){
                Assert-SchoolArtifact $file $spec
                Write-Host "  已校验    $($spec.file)"
            }else{
                Write-Host "  首次启动时下载    $($spec.file)"
                if($Offline){throw "离线缓存缺少 $($spec.file)"}
            }
        }
        Write-Host '  使用 Start.cmd 初始化并启动。'
        return
    }
    Open-PrivateHome
    if(Test-Path -LiteralPath $meta){
        $state=[IO.File]::ReadAllText($meta)|ConvertFrom-Json
        if($state.kind -ne $marker -or $state.id -notmatch '^[0-9a-f]{12}$' -or $state.phase -notin 'new','initialized','database','ready' -or $state.stopToken -notmatch '^[a-f0-9]{32}$'){
            throw '未识别的实例，请保留现有目录并核对 config/local.json。'
        }
        if($Action -ne 'stop' -and $state.runtime -ne $runtimeId){throw '组件版本已变更。请保留旧数据，在 config/local.json 中使用新的实例名。'}
        foreach($location in @($engine,$tc,"$homeDir\data",$logs,$helpers)){
            if(Test-Path -LiteralPath $location){Assert-OrdinaryFolder $location}
        }
    }else{
        if($Action -ne 'start' -or @(Get-ChildItem -LiteralPath $homeDir -Force|Where-Object {$_.Name -ne 'launcher.lock'}).Count){throw '目录非空且缺少实例配置，不会覆盖已有文件。'}
        $privateKey=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N').Substring(0,16)+'Aa!8'
        $intro='Go-'+[guid]::NewGuid().ToString('N').Substring(0,12)
        $state=[pscustomobject]@{
            kind=$marker;id=[guid]::NewGuid().ToString('N').Substring(0,12);phase='new';build=''
            admin=(Protect-LocalValue $privateKey);first=(Protect-LocalValue $intro);stopToken=[guid]::NewGuid().ToString('N')
            http=[int]$config.webPort;mysql=[int]$config.mysqlPort;shutdown=[int]$config.shutdownPort;runtime=$runtimeId
        }
        $privateKey=$intro=$null
        Save-Instance
    }
    . "$PSScriptRoot\database.ps1"
    $port=[int]$state.mysql
    if($Action -eq 'stop'){
        Stop-SchoolWeb
        Stop-SchoolDatabase
        Write-Host '  本实例已停止，原有数据已保留。' -ForegroundColor Green
        return
    }
    if($Action -eq 'check'){
        if($state.phase -eq 'ready'){$null=Get-InstalledLibraries}
        $webRunning=Test-OurWeb
        $dbRunning=Test-OurDb
        Write-Host "  项目检查通过    实例 $($config.instance)    安装状态 $($state.phase)"
        Write-Host "  数据目录    $homeDir\data"
        if($state.build -ne $buildStamp){Write-Host '  应用源码有变化，关闭后重新启动即可编译。' -ForegroundColor Yellow}
        if($dbRunning){
            $env:MYSQL_PWD=Read-LocalValue $state.admin
            try{
                Assert-SchoolServer
                $result=Invoke-SchoolSql 'SELECT CONCAT_WS("/",(SELECT COUNT(*) FROM 学生),(SELECT COUNT(*) FROM 教师),(SELECT COUNT(*) FROM 开课情况),(SELECT COUNT(*) FROM 选课情况))' $database
                Write-Host "  MySQL 正常    端口 $port    学生/教师/教学班/选课  $result"
            }finally{$env:MYSQL_PWD=$null}
        }
        if($webRunning -and $dbRunning -and (Test-LoginPage)){
            Write-Host "  网页服务正常    $(Get-Url)" -ForegroundColor Green
        }elseif(!$webRunning -and !$dbRunning -and $state.phase -eq 'ready'){
            Write-Host '  服务已停止。双击 Start.cmd 可重新启动。'
        }else{throw '实例尚未就绪，请执行 Start.cmd 并查看提示。'}
        return
    }
    Set-FreePorts
    $port=[int]$state.mysql
    if($hasWeb -and $state.build -ne $buildStamp){throw '源码发生变化，请先运行 Stop.cmd，然后重新运行 Start.cmd。'}
    if(!$hasWeb){
        Initialize-Engine
        Install-WebFiles
        Write-LocalSettings
        Initialize-Storage
    }
    Start-DemoDatabase
    Initialize-SchoolData
    Start-SchoolWeb
    Show-Ready
}catch{
    $reason=$_.Exception.Message
    if($createdWeb -or $createdDb){
        try{
            if($createdWeb){Stop-SchoolWeb}
            if($createdDb){Stop-SchoolDatabase}
        }catch{Write-Host '  如有服务仍在运行，请保留目录并使用 Stop.cmd 安全停止。' -ForegroundColor Yellow}
    }
    Write-Host "  未完成    $reason" -ForegroundColor Red
    Write-Host "  实例目录    $homeDir"
    Write-Host '  请查看 docs/deployment.md。已有数据目录会保留。'
    exit 1
}finally{
    $env:MYSQL_PWD=$env:SCS_DEMO_PASSWORD=$env:SCS_JDBC_PASSWORD=$null
    if($null -ne $lock){$lock.Dispose()}
}
