param(
 [string]$JavaHome=$env:JAVA_HOME,
 [string]$TomcatHome=$env:CATALINA_HOME,
 [switch]$BuildOnly
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).ProviderPath
$tc=(Resolve-Path -LiteralPath $TomcatHome).ProviderPath
$webapps=(Resolve-Path -LiteralPath "$tc\webapps").ProviderPath
if($webapps -ne "$tc\webapps" -or (Get-Item -LiteralPath $webapps).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unsafe webapps path'}
$javac=Join-Path $JavaHome 'bin\javac.exe'
$src=Join-Path $root 'src\studentCurriculum'
. "$PSScriptRoot\dependencies.ps1"
$libs=Get-SchoolLibraries
$driver=$dependencies.jdbc.file
$compilePath="$tc\lib\servlet-api.jar;$tc\lib\jsp-api.jar;$($libs.classPath)"
$tag=[guid]::NewGuid().ToString('N')
$staging=Join-Path $tc "releases\build-$tag"
$target=Join-Path $webapps 'StudentCurriculum'
$classes=Join-Path $staging 'WEB-INF\classes'
New-Item -ItemType Directory -Path $staging | Out-Null
Copy-SchoolWebSources -Destination $staging -Libraries $libs
New-Item -ItemType Directory -Path $classes | Out-Null
$files=@(Get-ChildItem -LiteralPath $src -Filter '*.java' -File | ForEach-Object {$_.FullName})
& $javac '-J-Duser.language=en' -encoding UTF-8 -source 8 -target 8 '-Xlint:-options' -cp $compilePath -d $classes @files
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath "$classes\studentCurriculum\Portal.class")){throw 'Compile failed. The previous application is untouched.'}
if ($BuildOnly){Copy-Item -LiteralPath $libs.jdbc -Destination "$staging\WEB-INF\lib\$driver";Write-Output $staging;return}
$settings=Get-Content -LiteralPath "$tc\conf\student-db.json" -Raw | ConvertFrom-Json
if ($settings.Database -notmatch '^[a-zA-Z0-9_]+$' -or $settings.User -notmatch '^scs_[a-zA-Z0-9_]+$'){throw 'Unexpected DB settings'}
$context=Join-Path $staging 'META-INF\context.xml'
$xml=[IO.File]::ReadAllText($context).Replace('__DATABASE__',$settings.Database).Replace('__PORT__',[string]$settings.Port).Replace('__USER__',$settings.User)
if(!([xml]$xml).Context.Resource.url -or ([xml]$xml).Context.Resource.password -ne '${SCS_JDBC_PASSWORD}'){throw 'Invalid JDBC resource'}
[IO.File]::WriteAllText($context,$xml,[Text.UTF8Encoding]::new($false))
$server=[xml][IO.File]::ReadAllText("$tc\conf\server.xml")
$ports=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port)
if($ports -contains [int]$server.Server.port){throw 'Stop this Tomcat before swapping deployments.'}
if ((Resolve-Path $staging).ProviderPath -ne "$tc\releases\build-$tag" -or (Get-Item "$tc\releases").Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected staging path'}
if(!(Test-Path -LiteralPath "$tc\lib\$driver")){Copy-Item -LiteralPath $libs.jdbc -Destination "$tc\lib\$driver"}
Assert-SchoolArtifact "$tc\lib\$driver" $dependencies.jdbc
$previous=Join-Path $tc "releases\previous-$tag"
if(Test-Path -LiteralPath $target){
    if ((Resolve-Path -LiteralPath $target).ProviderPath -ne "$tc\webapps\StudentCurriculum" -or (Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected deployment path'}
    Move-Item -LiteralPath $target -Destination $previous
}
try { Move-Item -LiteralPath $staging -Destination $target }
catch {
    if ((Test-Path -LiteralPath $previous) -and !(Test-Path -LiteralPath $target)) { Move-Item -LiteralPath $previous -Destination $target }
    throw
}
Write-Host "Deployed StudentCurriculum to $tc"
if(Test-Path -LiteralPath $previous){Write-Host "Previous deployment retained in $previous"}
