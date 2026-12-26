# Test a fresh, disposable deployment only. The browser suite changes accounts and records.
param(
 [Parameter(Mandatory=$true)][string]$TomcatHome,
 [string]$JavaHome=$env:JAVA_HOME
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath "$PSScriptRoot\..").ProviderPath
$tc=(Resolve-Path -LiteralPath $TomcatHome).ProviderPath
$settings=Get-Content -LiteralPath "$tc\conf\student-db.json" -Raw | ConvertFrom-Json
if($settings.Database -notmatch '^scs_qa_[0-9_]+$' -or $settings.User -notmatch '^scs_qa[0-9_]+$' -or [int]$settings.Port -lt 1024 -or [int]$settings.Port -gt 65535){throw 'Expected a separate scs_qa_ database, test account and local MySQL port.'}
$connector=([xml][IO.File]::ReadAllText("$tc\conf\server.xml")).Server.Service.Connector
if([int]$connector.port -ne 18080 -or $connector.address -ne '127.0.0.1'){throw 'Requires the separate loopback test server on port 18080.'}
$resource=([xml][IO.File]::ReadAllText("$tc\webapps\StudentCurriculum\META-INF\context.xml")).Context.Resource
if(!$resource.url.StartsWith("jdbc:mysql://127.0.0.1:$([int]$settings.Port)/$($settings.Database)?") -or $resource.username -ne $settings.User){throw 'Wrong application database.'}
$listener=@(Get-NetTCPConnection -State Listen -LocalPort 18080)
if($listener.Count -ne 1 -or $listener[0].LocalAddress -ne '127.0.0.1'){throw 'Unexpected QA listener.'}
$owner=Get-CimInstance Win32_Process -Filter ("ProcessId="+$listener[0].OwningProcess)
if(!$owner.CommandLine.Replace('"','').Contains("-Dcatalina.base=$tc ")){throw 'Test server mismatch.'}
if(!$env:SCS_DEMO_PASSWORD){throw 'Supply SCS_DEMO_PASSWORD for the demo fixture.'}
$env:MYSQL_PWD=$null
$env:SCS_FIRST_PASSWORD=$null
$env:SCS_CHANGED=$null
$env:SCS_TEST_DB=$settings.Database
$env:SCS_QA_USER=$settings.User
$env:SCS_QA_PORT=[string][int]$settings.Port
$env:SCS_TEST_PASSWORD=[guid]::NewGuid().ToString('N')+'#q1'
& node.exe -e "require('playwright')"
if($LASTEXITCODE){throw 'Playwright for Node.js and Microsoft Edge are required.'}
$dir=Join-Path $root ('build\test-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir|Out-Null
. "$PSScriptRoot\dependencies.ps1"
$cp="$tc\lib\servlet-api.jar;$tc\lib\jsp-api.jar;$((Get-SchoolLibraries).classPath)"
$files=@(Get-ChildItem -LiteralPath "$root\src\studentCurriculum" -Filter '*.java' -File | ForEach-Object {$_.FullName})
& "$JavaHome\bin\javac.exe" -encoding UTF-8 -cp $cp -d $dir @files "$root\tests\CoreTest.java"
if($LASTEXITCODE){throw 'Test compilation failed'}
try {
    $env:MYSQL_PWD=[Net.NetworkCredential]::new('',($settings.Key | ConvertTo-SecureString)).Password
    & "$JavaHome\bin\java.exe" '-Dstdout.encoding=UTF-8' '-Dstderr.encoding=UTF-8' -cp "$dir;$cp" studentCurriculum.CoreTest $settings.Database
    if($LASTEXITCODE){throw 'Database regression failed'}
} finally {$env:MYSQL_PWD=$null}
try {
    foreach($file in 'WebTest.cjs','InterfaceTest.cjs','TimetableTest.cjs','WorkflowTest.cjs'){
        & node.exe "$root\tests\$file"
        if($LASTEXITCODE){throw "Browser regression failed: $file"}
    }
} finally {$env:SCS_TEST_PASSWORD=$null}
Write-Host 'Regression passed on the isolated deployment.'
