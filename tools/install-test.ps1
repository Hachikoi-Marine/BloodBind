# Installs, updates and removes BloodBind for real, but with its folders pointed inside -Out.
# Only its own startup and uninstall registry entries are touched, and removed again.
param([Parameter(Mandatory)][string]$Exe, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference='Stop'
$cv='HKCU:\Software\Microsoft\Windows\CurrentVersion'
if (Get-Process bloodbind* -ErrorAction SilentlyContinue) { throw 'BloodBind is already running; quit it first.' }
if ((Test-Path "$cv\Uninstall\BloodBind") -or (Get-ItemProperty "$cv\Run").BloodBind) { throw 'BloodBind is installed here; remove it first.' }
if (Test-Path $Out) { throw "$Out already exists" }
$Out=(New-Item -ItemType Directory $Out).FullName
New-Item -ItemType Directory "$Out\setup","$Out\local","$Out\temp","$Out\roaming\Microsoft\Windows\Start Menu\Programs" | Out-Null
Copy-Item $Exe "$Out\setup\BloodBind-Setup.exe"
'{"next_profile":"F23","profiles":[{"name":"Mine","binds":[{"button":"F13","send":"F20","open":""}]}]}' | Set-Content "$Out\setup\mousedeck.json"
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
$old=@{}; foreach($n in 'LOCALAPPDATA','APPDATA','TEMP','TMP','BLOODBIND_TEST'){ $old[$n]=[Environment]::GetEnvironmentVariable($n) }
function Sandbox { $env:LOCALAPPDATA="$Out\local"; $env:APPDATA="$Out\roaming"; $env:TEMP=$env:TMP="$Out\temp"; $env:BLOODBIND_TEST='1' }
function Restore { foreach($n in $old.Keys){ [Environment]::SetEnvironmentVariable($n,$old[$n]) } }
function Launch($file,$a){ Sandbox; try { if($a){ Start-Process $file $a -PassThru }else{ Start-Process $file -PassThru } } finally { Restore } }
$fail=0
function Check($what,$ok){ if($ok){"ok    $what"}else{"FAIL  $what"; $script:fail++} }
function Until($f){ for($i=0;$i -lt 60;$i++){ if(& $f){return $true}; Start-Sleep -Milliseconds 100 }; $false }
$app="$Out\local\Programs\BloodBind\BloodBind.exe"; $lnk="$Out\roaming\Microsoft\Windows\Start Menu\Programs\BloodBind.lnk"
function Startup { (Get-ItemProperty "$cv\Run").BloodBind }
try {
  $p=Launch "$Out\setup\BloodBind-Setup.exe"; $h=[T]::Wait('BloodUiWindowClass','Install BloodBind'); Start-Sleep -Milliseconds 900
  & "$PSScriptRoot\shot.ps1" -ProcId $p.Id -Out "$Out\install"
  Check 'the window has an icon' ([T]::GetClassLongPtr($h,-14) -ne [IntPtr]::Zero)
  [T]::Click($h,210,378)
  $w=[T]::Wait('BloodUiWindowClass','BloodBind'); Start-Sleep -Milliseconds 900
  $q=Get-Process BloodBind | Where-Object MainWindowHandle -eq $w; & "$PSScriptRoot\shot.ps1" -ProcId $q.Id -Out "$Out\app"
  Check 'installs, then opens the settings' ($p.HasExited -and $q.Path -eq $app)
  Check 'starts with Windows by default' ((Startup) -eq "`"$app`" --engine")
  Check 'Start menu entry points to it' ((New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath -eq $app)
  Check 'listed under installed apps' ((Get-ItemProperty "$cv\Uninstall\BloodBind").UninstallString -eq "`"$app`" --uninstall")
  Check 'MouseDeck settings carried over' ((Get-Content "$Out\local\Programs\BloodBind\bloodbind.json" -Raw | ConvertFrom-Json).profiles[0].name -eq 'Mine')
  Check 'one window and one engine' (@(Get-Process BloodBind).Count -eq 2)

  # Update while it is running, with the startup switch turned off beforehand.
  Remove-ItemProperty "$cv\Run" BloodBind
  '{"next_profile":"F23","profiles":[{"name":"Other","binds":[]}]}' | Set-Content "$Out\setup\mousedeck.json"
  $p=Launch "$Out\setup\BloodBind-Setup.exe"; $h=[T]::Wait('BloodUiWindowClass','Install BloodBind'); Start-Sleep -Milliseconds 900
  & "$PSScriptRoot\shot.ps1" -ProcId $p.Id -Out "$Out\update"
  $before=@(Get-Process BloodBind).Id; [T]::Click($h,210,378)
  Check 'updating replaces the running copy' (Until { $p.HasExited -and @(Get-Process BloodBind -ErrorAction SilentlyContinue | Where-Object Id -notin $before).Count -eq 2 })
  Check 'updating keeps your settings' ((Get-Content "$Out\local\Programs\BloodBind\bloodbind.json" -Raw | ConvertFrom-Json).profiles[0].name -eq 'Mine')
  Check 'updating keeps startup off' (-not (Startup))

  $p=Launch $app '--uninstall'; $d=[T]::Wait('#32770','BloodBind'); [void][T]::PostMessage($d,0x111,[IntPtr]6,[IntPtr]::Zero); Start-Sleep -Milliseconds 700
  $d=[T]::Wait('#32770','BloodBind'); [void][T]::PostMessage($d,0x111,[IntPtr]2,[IntPtr]::Zero); [void](Until { $p.HasExited })
  Check 'uninstall stops it' (@(Get-Process BloodBind -ErrorAction SilentlyContinue).Count -eq 0)
  Check 'uninstall removes files, shortcut and entries' (-not (Test-Path "$Out\local\Programs\BloodBind") -and -not (Test-Path $lnk) -and -not (Test-Path "$cv\Uninstall\BloodBind") -and -not (Startup))
} finally {
  Get-Process bloodbind* -ErrorAction SilentlyContinue | Where-Object Path -like "$Out\*" | Stop-Process
  if((Startup) -like "*$Out*"){ Remove-ItemProperty "$cv\Run" BloodBind }
  if((Get-ItemProperty "$cv\Uninstall\BloodBind" -ErrorAction SilentlyContinue).InstallLocation -like "$Out*"){ Remove-Item "$cv\Uninstall\BloodBind" }
  if($fail){"$fail FAILED"}else{'done'}
}
