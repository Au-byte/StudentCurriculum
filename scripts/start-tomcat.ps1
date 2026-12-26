param([string]$JavaHome=$env:JAVA_HOME,[string]$TomcatHome=$env:CATALINA_HOME)
$ErrorActionPreference='Stop'
$tc=(Resolve-Path -LiteralPath $TomcatHome).ProviderPath
$env:JAVA_HOME=$env:JRE_HOME=$JavaHome
$env:CATALINA_HOME=$env:CATALINA_BASE=$tc
$server=[xml][IO.File]::ReadAllText("$tc\conf\server.xml")
$port=[int]$server.Server.Service.Connector.port
if($server.Server.Service.Connector.address -ne '127.0.0.1'){throw 'This local demo expects HTTP bound to 127.0.0.1.'}
foreach($p in @($port,[int]$server.Server.port)){
    if([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $p){throw "Port $p is occupied."}
}
$settings=Get-Content -LiteralPath "$tc\conf\student-db.json" -Raw | ConvertFrom-Json
$env:MYSQL_PWD=$null
$env:SCS_FIRST_PASSWORD=$null
$env:SCS_DEMO_PASSWORD=$null
$oldCatalinaOpts=$env:CATALINA_OPTS
try {
    $env:CATALINA_OPTS="$oldCatalinaOpts -Dorg.apache.tomcat.util.digester.PROPERTY_SOURCE=org.apache.tomcat.util.digester.EnvironmentPropertySource"
    $env:SCS_JDBC_PASSWORD=[Net.NetworkCredential]::new('',($settings.Key | ConvertTo-SecureString)).Password
    if(!$env:SCS_JDBC_PASSWORD){throw 'Missing application credentials.'}
    Start-Process -FilePath "$tc\bin\catalina.bat" -ArgumentList 'run' -WorkingDirectory "$tc\bin" -WindowStyle Hidden -RedirectStandardOutput "$tc\logs\server.out.log" -RedirectStandardError "$tc\logs\server.err.log"
} finally {
    $env:SCS_JDBC_PASSWORD=$null
    $env:CATALINA_OPTS=$oldCatalinaOpts
}
$url="http://127.0.0.1:$port/StudentCurriculum/"
for($i=0;$i -lt 75;$i++){
    Start-Sleep -Milliseconds 400
    if([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $port) {
        $r=Invoke-WebRequest -UseBasicParsing -Uri $url -TimeoutSec 20
        if ($r.Content.Contains('id="login-name"')){Write-Host "Ready $url";return}
        break
    }
}
throw "Login page did not start. See $tc\logs."
