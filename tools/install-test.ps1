# Installs, updates and removes BloodBind for real, but with its folders pointed inside -Out.
# Only its own startup and uninstall registry entries are touched, and removed again.
param([Parameter(Mandatory)][string]$Exe, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference='Stop'
$cv='HKCU:\Software\Microsoft\Windows\CurrentVersion'
if ((Test-Path "$cv\Uninstall\BloodBind Test") -or (Get-ItemProperty "$cv\Run").'BloodBind Test') { throw 'left over from an earlier test; remove it first.' }
if (Test-Path $Out) { throw "$Out already exists" }
$Out=(New-Item -ItemType Directory $Out).FullName
New-Item -ItemType Directory "$Out\setup","$Out\local","$Out\temp","$Out\roaming\Microsoft\Windows\Start Menu\Programs" | Out-Null
Copy-Item $Exe "$Out\setup\BloodBind-Setup.exe"
'{"next_profile":"F23","profiles":[{"name":"Mine","binds":[{"button":"F13","send":"F20","open":""}]}]}' | Set-Content "$Out\setup\mousedeck.json"
$feed="$Out\feed"; New-Item -ItemType Directory $feed | Out-Null; Copy-Item $Exe "$feed\BloodBind-Setup.exe"
$hash=(Get-FileHash $Exe).Hash.ToLower()
function Release($version,$digest){ @{tag_name="v$version";assets=@(@{name='BloodBind-Setup.exe';digest="sha256:$digest"})} | ConvertTo-Json -Depth 5 | Set-Content "$feed\latest.json" }
Release '0.0.1' $hash
Add-Type @'
using System; using System.Runtime.InteropServices; using System.Threading;
public static class T {
  [DllImport("user32", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32")] public static extern IntPtr GetClassLongPtr(IntPtr h, int i);
  [DllImport("user32")] public static extern bool SetProcessDpiAwarenessContext(IntPtr c);
  public static IntPtr Wait(string c, string t){ for(int i=0;i<100;i++){ var h=FindWindow(c,t); if(h!=IntPtr.Zero) return h; Thread.Sleep(100);} throw new Exception("no window: "+t); }
  public static void Click(IntPtr h,double x,double y){ double s=GetDpiForWindow(h)/96.0; var p=(IntPtr)(((int)(y*s)<<16)|((int)(x*s)&0xFFFF)); PostMessage(h,0x200,IntPtr.Zero,p); Thread.Sleep(60); PostMessage(h,0x201,(IntPtr)1,p); Thread.Sleep(60); PostMessage(h,0x202,IntPtr.Zero,p); Thread.Sleep(350); }
}
'@
[void][T]::SetProcessDpiAwarenessContext([IntPtr](-4))
$old=@{}; foreach($n in 'LOCALAPPDATA','APPDATA','TEMP','TMP','BLOODBIND_TEST','BLOODBIND_TEST_FEED'){ $old[$n]=[Environment]::GetEnvironmentVariable($n) }
function Sandbox { $env:LOCALAPPDATA="$Out\local"; $env:APPDATA="$Out\roaming"; $env:TEMP=$env:TMP="$Out\temp"; $env:BLOODBIND_TEST='1'; $env:BLOODBIND_TEST_FEED='file:///'+$feed.Replace('\','/')+'/' }
function Restore { foreach($n in $old.Keys){ [Environment]::SetEnvironmentVariable($n,$old[$n]) } }
function Launch($file,$a){ Sandbox; try { if($a){ Start-Process $file $a -PassThru }else{ Start-Process $file -PassThru } } finally { Restore } }
$fail=0
function Ours { @(Get-Process BloodBind* -ErrorAction SilentlyContinue | Where-Object Path -like "$Out\*") }
function Check($what,$ok){ if($ok){"ok    $what"}else{"FAIL  $what"; $script:fail++} }
function Until($f){ for($i=0;$i -lt 120;$i++){ if(& $f){return $true}; Start-Sleep -Milliseconds 100 }; $false }
$app="$Out\local\Programs\BloodBind\BloodBind.exe"; $lnk="$Out\roaming\Microsoft\Windows\Start Menu\Programs\BloodBind.lnk"
function Startup { (Get-ItemProperty "$cv\Run").'BloodBind Test' }
try {
  $p=Launch "$Out\setup\BloodBind-Setup.exe"; $h=[T]::Wait('BloodUiWindowClass','Install BloodBind Test'); Start-Sleep -Milliseconds 900
  & "$PSScriptRoot\shot.ps1" -ProcId $p.Id -Out "$Out\install"
  Check 'the window has an icon' ([T]::GetClassLongPtr($h,-14) -ne [IntPtr]::Zero)
  [T]::Click($h,210,378)
  $w=[T]::Wait('BloodUiWindowClass','BloodBind Test'); Start-Sleep -Milliseconds 900
  $q=Ours | Where-Object MainWindowHandle -eq $w; & "$PSScriptRoot\shot.ps1" -ProcId $q.Id -Out "$Out\app"
  Check 'installs, then opens the settings' ($p.HasExited -and $q.Path -eq $app)
  Check 'starts with Windows by default' ((Startup) -eq "`"$app`" --engine")
  Check 'Start menu entry points to it' ((New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath -eq $app)
  Check 'listed under installed apps' ((Get-ItemProperty "$cv\Uninstall\BloodBind Test").UninstallString -eq "`"$app`" --uninstall")
  Check 'the publisher is shown' ((Get-ItemProperty "$cv\Uninstall\BloodBind Test").Publisher -eq '@reality_ckr' -and (Get-Item $app).VersionInfo.CompanyName -eq '@reality_ckr')
  Check 'MouseDeck settings carried over' ((Get-Content "$Out\local\Programs\BloodBind\bloodbind.json" -Raw | ConvertFrom-Json).profiles[0].name -eq 'Mine')
  Check 'one window and one engine' (@(Ours).Count -eq 2)

  # Update while it is running, with the startup switch turned off beforehand.
  Remove-ItemProperty "$cv\Run" 'BloodBind Test'
  '{"next_profile":"F23","profiles":[{"name":"Other","binds":[]}]}' | Set-Content "$Out\setup\mousedeck.json"
  $p=Launch "$Out\setup\BloodBind-Setup.exe"; $h=[T]::Wait('BloodUiWindowClass','Install BloodBind Test'); Start-Sleep -Milliseconds 900
  & "$PSScriptRoot\shot.ps1" -ProcId $p.Id -Out "$Out\update"
  $before=@(Ours).Id; [T]::Click($h,210,378)
  Check 'updating replaces the running copy' (Until { $p.HasExited -and @(Ours | Where-Object Id -notin $before).Count -eq 2 })
  Check 'updating keeps your settings' ((Get-Content "$Out\local\Programs\BloodBind\bloodbind.json" -Raw | ConvertFrom-Json).profiles[0].name -eq 'Mine')
  Check 'updating keeps startup off' (-not (Startup))

  # A newer release appears.
  function Found { $m=[IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting('Local\BloodBindBlock Test'); $v=$m.CreateViewAccessor(0,4096,'Read'); $n=$v.ReadUInt32(60); $v.Dispose(); $m.Dispose(); $n }
  function OpenOffer { [void][T]::PostMessage([T]::Wait('BloodBindHost Test',$null),0x8010,[IntPtr]::Zero,[IntPtr]0x405); $o=[T]::Wait('BloodUiWindowClass','BloodBind update Test'); Start-Sleep -Milliseconds 900; $o }
  function OfferShot($n){ $q=Ours | Where-Object MainWindowTitle -eq 'BloodBind update Test'; & "$PSScriptRoot\shot.ps1" -ProcId $q.Id -Out "$Out\$n" }
  Start-Sleep -Milliseconds 1500; Check 'an older release is not offered' ((Found) -eq 0)
  Release '99.1.2' $hash; [void](Launch $app '--check'); Check 'a newer release is noticed' (Until { (Found) -eq 99*1048576+1024+2 })
  Start-Sleep -Milliseconds 300; $w=[T]::Wait('BloodUiWindowClass','BloodBind Test'); $q=Ours | Where-Object MainWindowHandle -eq $w; & "$PSScriptRoot\shot.ps1" -ProcId $q.Id -Out "$Out\app-update"
  $o=OpenOffer; OfferShot 'offer'; [T]::Click($o,165,374)
  Check 'Later is remembered' (Until { (Get-Content "$Out\local\Programs\BloodBind\skipped-update.txt" -ErrorAction SilentlyContinue) -eq '99.1.2' })
  $before=@(Ours).Id; Release '99.1.2' ('0'*64); $o=OpenOffer; [T]::Click($o,250,374); Start-Sleep -Milliseconds 1500; OfferShot 'damaged'
  Check 'a download that does not match is refused and deleted' (-not (Test-Path "$Out\temp\BloodBind-Update.exe") -and @($before | Where-Object { $_ -notin @(Ours).Id }).Count -eq 0)
  [void][T]::PostMessage($o,0x10,[IntPtr]::Zero,[IntPtr]::Zero); [void](Until { [T]::FindWindow('BloodUiWindowClass','BloodBind update Test') -eq [IntPtr]::Zero })
  # The offer opens for one release, then a newer one comes out: Update must install the newer one.
  Release '99.1.2' ('0'*64); $o=OpenOffer; Release '99.1.3' $hash; [T]::Click($o,250,374)
  Check 'Update installs the newest one and reopens BloodBind' (Until { $now=@(Ours).Id; @($now | Where-Object { $_ -in $before }).Count -eq 0 -and $now.Count -eq 2 -and [T]::FindWindow('BloodUiWindowClass','BloodBind Test') -ne [IntPtr]::Zero })
  Check 'your settings and startup choice are kept' ((Get-Content "$Out\local\Programs\BloodBind\bloodbind.json" -Raw | ConvertFrom-Json).profiles[0].name -eq 'Mine' -and -not (Startup))

  $p=Launch $app '--uninstall'; $d=[T]::Wait('#32770','BloodBind Test'); [void][T]::PostMessage($d,0x111,[IntPtr]6,[IntPtr]::Zero); Start-Sleep -Milliseconds 700
  $d=[T]::Wait('#32770','BloodBind Test'); [void][T]::PostMessage($d,0x111,[IntPtr]2,[IntPtr]::Zero); [void](Until { $p.HasExited })
  Check 'uninstall stops it' (@(Ours).Count -eq 0)
  Check 'uninstall removes files, shortcut and entries' (-not (Test-Path "$Out\local\Programs\BloodBind") -and -not (Test-Path $lnk) -and -not (Test-Path "$cv\Uninstall\BloodBind Test") -and -not (Startup))
} finally {
  Ours | Stop-Process
  if((Startup) -like "*$Out*"){ Remove-ItemProperty "$cv\Run" 'BloodBind Test' }
  if((Get-ItemProperty "$cv\Uninstall\BloodBind Test" -ErrorAction SilentlyContinue).InstallLocation -like "$Out*"){ Remove-Item "$cv\Uninstall\BloodBind Test" }
  if($fail){"$fail FAILED"}else{'done'}
}
