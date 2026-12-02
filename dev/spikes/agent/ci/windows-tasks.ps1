$ErrorActionPreference = 'Continue'
go build -o bin/kr.exe ./kr
go build -o bin/envdump.exe ./envdump
$bin = (Resolve-Path bin).Path
$out = Join-Path $env:TEMP 'spike-task'
New-Item -ItemType Directory -Force $out | Out-Null
Write-Host "== whoami"; whoami; query user 2>&1
& "$bin\kr.exe" set
& "$bin\kr.exe" get
function Run-Task($name, $cmdline, $file) {
  Remove-Item $file -ErrorAction SilentlyContinue
  schtasks /Create /TN $name /SC ONLOGON /TR "cmd /c $cmdline > $file 2>&1" /RL LIMITED /IT /F
  schtasks /Run /TN $name
  for ($i = 0; $i -lt 30 -and -not (Test-Path $file); $i++) { Start-Sleep 1 }
  Start-Sleep 3
  Write-Host "--- $name"; schtasks /Query /TN $name /V /FO LIST | Select-String 'Last Result|Run As|Logon Mode|Status'
  if (Test-Path $file) { Get-Content $file } else { Write-Host "no output file" }
  schtasks /Delete /TN $name /F
}
Run-Task 'com.queravue.spike.kr' "`"$bin\kr.exe`" get 10s" "$out\kr.txt"
Run-Task 'com.queravue.spike.env' "`"$bin\envdump.exe`"" "$out\env.txt"
$toast = @'
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
$xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
$xml.GetElementsByTagName('text')[0].AppendChild($xml.CreateTextNode('Queravue spike')) | Out-Null
$xml.GetElementsByTagName('text')[1].AppendChild($xml.CreateTextNode('toast from logon task')) | Out-Null
$toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
$n = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe')
$n.Show($toast)
"toast Show() returned, setting=" + $n.Setting
'@
Set-Content "$out\toast.ps1" $toast
Run-Task 'com.queravue.spike.toast' "powershell -NoProfile -ExecutionPolicy Bypass -File $out\toast.ps1" "$out\toast.txt"
& "$bin\kr.exe" del
