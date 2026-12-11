# Client-SunshineFull.ps1 - CLIENT, at logon (task OSYNC-SunshineFull = Client-Install step 0c, System\Client\SunshineFull.vbs,
# the user's highest rights, hidden): Sunshine "in full" for the user who is logged on.
# 21 Nov 2026, the owner: "the microphone works only when the whole Sunshine runs, not the streaming service alone". At boot
# Sunshine runs as the Windows service SunshineService (tools\sunshinesvc.exe starts sunshine.exe as SYSTEM): customers can
# connect from the sign-in screen, but the customer's microphone does not come through. Owner's choice: the service until
# Windows has logged on, then the full Sunshine as the user - the same as opening Sunshine yourself:
#   1 the Sunshine the service runs: the shop's Sunshine 0JAYSHOP (Tools\Sunshine0J) or the PC's own (C:\Users\...\Sunshine) -
#     owner: the PC's own one stays the PC's own one (its settings, its ports)
#   2 a customer streaming right now (its log: a stream started and not ended) - wait until it ends (switching drops it)
#   3 stop the service SunshineService (its sunshine.exe ends with it); it stays Automatic = back at the next boot
#   4 start sunshine.exe from its own folder as this user, elevated, hidden (it puts its panel in the tray itself)
#   5 keep it running: gone = started again after 10 s (like the service did); 10 starts in 10 min = wait 5 min
# Not elevated (a standard user) = nothing changed (the service stays). Log: C:\Users\Public\OSYNC-SunshineFull.log
#   -Check   show what would be done, change nothing
# Settings ClientSunshineFull = on (default) | off | PC names.
param([switch]$Check)
. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'SunshineClient-Lib.ps1')
$ErrorActionPreference = 'Continue'
$logFile = Join-Path $env:PUBLIC 'OSYNC-SunshineFull.log'
function Log([string]$m) { $l = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $env:USERNAME $m"; Write-Output $l; if (-not $Check) { try { Add-Content -LiteralPath $logFile -Value $l -Encoding UTF8 } catch { } } }
if (Test-IsMaster) { Log 'this is the master - nothing to do'; exit 0 }
$on = (Get-Setting 'ClientSunshineFull' 'on').Trim()
if (-not ($on -match '^(?i)(on|yes|1|true)$' -or (@($on -split '[,;\s]+') -contains $env:COMPUTERNAME))) { Log "off (ClientSunshineFull=$on)"; exit 0 }

# one copy per PC (a second logon / the task started twice)
$created = $false
$mutex = New-Object Threading.Mutex($true, 'Global\OSYNC-SunshineFull', [ref]$created)
if (-not $created) { Log 'already running - nothing to do'; exit 0 }

# 1 the service and its Sunshine folder
$svc = Get-CimInstance Win32_Service -Filter "Name='SunshineService'" -ErrorAction SilentlyContinue
if (-not $svc) { Log 'no SunshineService on this PC - nothing to switch'; exit 0 }
$m = [regex]::Match("$($svc.PathName)", '^\s*"?([^"]+?\.exe)')
$dir = if ($m.Success) { Split-Path -Parent $m.Groups[1].Value } else { '' }
if ($dir -and (Split-Path -Leaf $dir) -ieq 'tools') { $dir = Split-Path -Parent $dir }
$exe = if ($dir) { Join-Path $dir 'sunshine.exe' } else { '' }
if (-not $exe -or -not (Test-Path -LiteralPath $exe)) { Log "no sunshine.exe next to the service ($($svc.PathName)) - nothing to switch"; exit 0 }
$kind = if ($dir -ieq (Join-Path $ToolsDir 'Sunshine0J')) { "the shop's Sunshine 0JAYSHOP" } else { "this PC's own Sunshine" }
$inst = @(Get-SunshineInstances | Where-Object { $_.Dir -ieq $dir })[0]
if (-not $inst) { $inst = [pscustomobject]@{ Log = (Join-Path $dir 'config\sunshine.log') } }
$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
function Get-Mine { @(Get-Process -Name sunshine -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -ieq $exe }) }

if ($Check) {
  Log "Sunshine: $kind $exe | service SunshineService $($svc.State) / $($svc.StartMode) | running now: $((Get-Mine).Count) | elevated: $elevated | customer streaming now: $(Test-SunshineStreaming $inst)"
  Log "would: wait for no stream, stop SunshineService, start `"$exe`" hidden as $env:USERNAME, keep it running"
  exit 0
}
if (-not $elevated) { Log "not elevated (not an administrator) - the service stays ($kind)"; exit 0 }

# 2 never cut a customer off: wait while someone streams (the service keeps serving them)
$waited = $false
while ($svc.State -eq 'Running' -and (Test-SunshineStreaming $inst)) {
  if (-not $waited) { Log 'a customer is streaming through the service - switching after the stream ends'; $waited = $true }
  Start-Sleep -Seconds 30
  $svc = Get-CimInstance Win32_Service -Filter "Name='SunshineService'" -ErrorAction SilentlyContinue
}

# 3 the service off for this session (its start type stays: the next boot starts it again)
if ($svc.State -ne 'Stopped') {
  try { Stop-Service -Name SunshineService -Force -ErrorAction Stop; Log "service SunshineService stopped ($kind)" }
  catch { Log "could not stop SunshineService: $($_.Exception.Message) - the service stays"; exit 0 }
}
for ($i = 0; $i -lt 20 -and (Get-Mine).Count; $i++) { Start-Sleep -Seconds 1 }
foreach ($p in Get-Mine) { try { Stop-Process -Id $p.Id -Force -ErrorAction Stop; Log "the service's sunshine.exe (pid $($p.Id)) did not end - closed" } catch { } }

# 4 + 5 the full Sunshine as this user, kept running
$starts = New-Object System.Collections.Generic.List[datetime]
while ($true) {
  # someone chose another Sunshine (the menu card "Sunshine 0JAYSHOP" on a PC with its own one): theirs wins, stop watching
  $other = @(Get-Process -Name sunshine -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -ine $exe })
  if ($other.Count) { Log "another Sunshine runs now ($($other[0].Path)) - not restarting $exe any more"; exit 0 }
  if (-not (Get-Mine).Count) {
    $now = Get-Date
    while ($starts.Count -and $starts[0] -lt $now.AddMinutes(-10)) { $starts.RemoveAt(0) }
    if ($starts.Count -ge 10) { Log 'sunshine.exe ended 10 times in 10 minutes - waiting 5 minutes'; Start-Sleep -Seconds 300; $starts.Clear(); continue }
    try {
      $p = Start-Process -FilePath $exe -WorkingDirectory $dir -WindowStyle Hidden -PassThru -ErrorAction Stop
      $starts.Add($now)
      Log "$(if ($starts.Count -eq 1 -and -not $script:once) { 'started' } else { 'started again' }) full Sunshine as $env:USERNAME (elevated): $exe pid $($p.Id)"
      $script:once = $true
    } catch { Log "could not start $exe : $($_.Exception.Message)"; Start-Sleep -Seconds 60 }
  }
  Start-Sleep -Seconds 10
}
