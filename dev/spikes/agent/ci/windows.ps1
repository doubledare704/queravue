$ErrorActionPreference = 'Continue'
Write-Host "== OS"; (Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber | Format-List | Out-String)
go build -o bin/afserver.exe ./afunix/server
$sock = Join-Path $env:TEMP 'afspike.sock'
Remove-Item $sock -ErrorAction SilentlyContinue
$srv = Start-Process -FilePath ./bin/afserver.exe -ArgumentList $sock -PassThru -NoNewWindow -RedirectStandardOutput srv.out -RedirectStandardError srv.err
Start-Sleep 2
Write-Host "== Go server"; Get-Content srv.out, srv.err
Write-Host "== socket file"; Get-Item $sock -Force | Format-List FullName, Attributes, LinkType
Push-Location afunix/dart
dart --version
dart pub get
Write-Host "== Dart client"
$p = Start-Process dart -ArgumentList 'run','client.dart',$sock -PassThru -NoNewWindow -RedirectStandardOutput cli.out -RedirectStandardError cli.err
if (-not $p.WaitForExit(60000)) { Write-Host "client timed out"; $p.Kill() }
Get-Content cli.out, cli.err
Pop-Location
Stop-Process $srv -Force
