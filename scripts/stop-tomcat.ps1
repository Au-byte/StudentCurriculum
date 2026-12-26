param([string]$JavaHome=$env:JAVA_HOME,[string]$TomcatHome=$env:CATALINA_HOME)
$ErrorActionPreference='Stop'
$tc=(Resolve-Path -LiteralPath $TomcatHome).ProviderPath
$env:JAVA_HOME=$env:JRE_HOME=$JavaHome
$env:CATALINA_HOME=$env:CATALINA_BASE=$tc
$port=[int]([xml][IO.File]::ReadAllText("$tc\conf\server.xml")).Server.port
if(!([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $port)){return}
$owner=Get-CimInstance Win32_Process -Filter "Name='java.exe'" | Where-Object { $_.CommandLine.Replace('"','').Contains("-Dcatalina.base=$tc ") }
if(@($owner).Count -ne 1){throw 'This Tomcat process could not be identified.'}
$proc=Get-Process -Id $owner.ProcessId
& "$tc\bin\catalina.bat" stop | Out-Null
if($LASTEXITCODE -ne 0 -or !$proc.WaitForExit(30000)){throw 'Tomcat shutdown failed'}
Write-Host "Stopped $tc"
