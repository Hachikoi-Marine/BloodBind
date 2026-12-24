# Drives the settings window with clicks posted to it and harmless F13/F14 key presses,
# in its own folder, and saves a picture of each step.
param([Parameter(Mandatory)][string]$Exe, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference='Stop'
if (Get-Process bloodbind-test -ErrorAction SilentlyContinue) { throw 'another test is running' }
New-Item -ItemType Directory $Out -Force | Out-Null
Copy-Item $Exe "$Out\bloodbind-test.exe" -Force; Remove-Item "$Out\bloodbind.json","$Out\active-profile.txt" -ErrorAction SilentlyContinue
Add-Type @'
using System; using System.Runtime.InteropServices; using System.Threading;
public static class U {
  [DllImport("user32", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public struct R { public int l,t,r,b; }
  [DllImport("user32")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int w, int g, uint f);
  public static string Size(IntPtr h){ R r; GetClientRect(h,out r); double s=GetDpiForWindow(h)/96.0; return Math.Round(r.r/s)+"x"+Math.Round(r.b/s); }
  public static void Shrink(IntPtr h){ SetWindowPos(h,IntPtr.Zero,0,0,300,200,0x16); Thread.Sleep(400); }
  [DllImport("user32")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32")] public static extern bool SetProcessDpiAwarenessContext(IntPtr c);
  [DllImport("user32")] static extern uint SendInput(uint n, ref I i, int s);
  [StructLayout(LayoutKind.Explicit, Size=40)] struct I { [FieldOffset(0)] public uint type; [FieldOffset(8)] public ushort vk; [FieldOffset(12)] public uint kf; }
  public static void Key(ushort vk,bool down){ var i=new I{type=1,vk=vk,kf=down?0u:2u}; SendInput(1,ref i,40); Thread.Sleep(80); }
  public static void Type(IntPtr h,string s){ foreach(char c in s){ PostMessage(h,0x102,(IntPtr)c,(IntPtr)1); Thread.Sleep(25); } Thread.Sleep(250); }
  public static void Click(IntPtr h,double x,double y){ double s=GetDpiForWindow(h)/96.0; var p=(IntPtr)(((int)(y*s)<<16)|((int)(x*s)&0xFFFF)); PostMessage(h,0x200,IntPtr.Zero,p); Thread.Sleep(60); PostMessage(h,0x201,(IntPtr)1,p); Thread.Sleep(60); PostMessage(h,0x202,IntPtr.Zero,p); Thread.Sleep(350); }
}
'@
[void][U]::SetProcessDpiAwarenessContext([IntPtr](-4))
$env:BLOODBIND_TEST='1' # its own names, so an installed BloodBind is left alone
$p=Start-Process "$Out\bloodbind-test.exe" --portable -PassThru
try {
  $h=[IntPtr]::Zero; for($i=0;$i -lt 60 -and $h -eq [IntPtr]::Zero;$i++){ Start-Sleep -Milliseconds 100; $h=[U]::FindWindow('BloodUiWindowClass','BloodBind Test') }
  if($h -eq [IntPtr]::Zero){ throw "no window (exited: $($p.HasExited) $($p.ExitCode))" }
  Start-Sleep -Milliseconds 700
  function Shot($n){ & "$PSScriptRoot\shot.ps1" -ProcId $p.Id -Out "$Out\$n" }
  function Json { Get-Content "$Out\bloodbind.json" -Raw | ConvertFrom-Json }
  if([U]::GetForegroundWindow() -ne $h){ [void][U]::SetForegroundWindow($h); Start-Sleep -Milliseconds 200 }
  $front=[U]::GetForegroundWindow() -eq $h; "window in front: $front, dpi $([U]::GetDpiForWindow($h))"
  $fail=0
  function Check($what,$ok){ if($ok){"ok    $what"}else{"FAIL  $what"; $script:fail++} }
  Shot '1-start'
  $r=New-Object U+R; [void][U]::GetWindowRect($h,[ref]$r)
  [U]::Shrink($h); $n=[U]::Size($h); Shot '1a-smallest'; Check "smallest size ($n)" ($n -eq '820x360')
  [U]::Click($h,125,265); $n=[U]::Size($h); Check "the extra-buttons keyboard makes room for itself ($n)" ($n -eq '978x644'); Shot '1a-keyboard'
  [U]::Click($h,90,265); $n=[U]::Size($h); Shot '1a-hidden'; Check "hiding it gives the space back ($n)" ($n -eq '978x360'); [void][U]::SetWindowPos($h,[IntPtr]::Zero,0,0,$r.r-$r.l,$r.b-$r.t,0x16); Start-Sleep -Milliseconds 300
  $run='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  function Startup { (Get-ItemProperty $run -ErrorAction SilentlyContinue).'BloodBind Test' }
    [U]::Click($h,925,266); Shot '1b-startup'; Check 'startup switch on' ((Startup) -eq "`"$Out\bloodbind-test.exe`" --engine")
    [U]::Click($h,925,266); Check 'startup switch off again' (-not (Startup))
  if(!$front){ throw 'the window is not in front, so no keys were sent; run this again without touching the PC' }
  [U]::Click($h,453,185); [U]::Key(0xA2,$true);[U]::Key(0xA0,$true);[U]::Key(0x7D,$true);[U]::Key(0x7D,$false);[U]::Key(0xA0,$false);[U]::Key(0xA2,$false)
  Shot '2-dialog'; [U]::Click($h,651,293)
  $b=(Json).profiles[0].binds; Check 'captured combination is saved' ($b.button -eq 'Mouse Back' -and $b.send -eq 'Ctrl+Shift+F14')
  [U]::Click($h,453,185); [U]::Click($h,453,105); Shot '3-app'
  # Search the installed apps for Character Map, which every Windows has, and pick it.
  $app=(New-Object -ComObject Shell.Application).NameSpace('shell:AppsFolder').Items() | Where-Object Path -like '*charmap.exe' | Select-Object -First 1
  [U]::Click($h,440,132); [U]::Type($h,$app.Name.ToUpper()); Shot '3-search'; [U]::Click($h,480,186); Shot '3-picked'; [U]::Click($h,651,314)
  $b=(Json).profiles[0].binds; Check 'an app found by name is saved' ($b.open -eq "shell:AppsFolder\$($app.Path)" -and $b.name -eq $app.Name -and $b.send -eq '')
  [U]::Click($h,453,185); Start-Sleep -Milliseconds 300; Shot '3-reopened'
  [U]::Click($h,440,132); [U]::Type($h,'zzqx'); Shot '3-none'
  [U]::Click($h,638,132); Start-Sleep -Milliseconds 1200; $d=[U]::FindWindow('#32770','Choose what to open'); Check 'Browse opens the file picker' ($d -ne [IntPtr]::Zero)
  [void][U]::PostMessage($d,0x111,[IntPtr]2,[IntPtr]::Zero); Start-Sleep -Milliseconds 500; [U]::Click($h,584,314)
  [U]::Click($h,904,104); [U]::Key(0x4A,$true);[U]::Key(0x4A,$false); Start-Sleep -Milliseconds 200; Shot '4-hotkey-letter'
  [U]::Key(0x86,$true);[U]::Key(0x86,$false); Start-Sleep -Milliseconds 200; Shot '5-hotkey'
  [U]::Click($h,651,272); Check 'profile hotkey is saved' ((Json).next_profile -eq 'F23')
  [U]::Click($h,125,265); Start-Sleep -Milliseconds 300
  [U]::Key(0x7C,$true); Start-Sleep -Milliseconds 200; Shot '6-keyboard-lit'; [U]::Key(0x7C,$false)
  [U]::Key(0x86,$true);[U]::Key(0x86,$false); Start-Sleep -Milliseconds 300; Shot '7-switched'
  [U]::Click($h,302,45); $n=(Json).profiles.name -join ','; Check "Add profile ($n)" ($n -eq 'Default,Editing,Media,Profile 4')
  [U]::Click($h,307,103); $n=(Json).profiles.name -join ','; Check "Delete profile ($n)" ($n -eq 'Default,Editing,Media')
  [U]::Click($h,918,45); Shot '8-paused'
  Start-Process "$Out\bloodbind-test.exe"; Start-Sleep -Milliseconds 800
  Check 'opening it twice keeps one window and one engine' ((Get-Process bloodbind-test).Count -eq 2)
  [void][U]::PostMessage($h,0x10,[IntPtr]::Zero,[IntPtr]::Zero); Start-Sleep -Milliseconds 900
  Check 'closing the window leaves only the engine' ($p.HasExited -and @(Get-Process bloodbind-test).Count -eq 1)
  if($fail){"$fail FAILED"}else{'all window checks passed'}
  Get-Process bloodbind-test | ForEach-Object { "  pid $($_.Id): $([int]($_.PrivateMemorySize64/1MB)) MB" }
} finally { if((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run').'BloodBind Test' -like "*$Out*"){ Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'BloodBind Test' }; Get-Process bloodbind-test -ErrorAction SilentlyContinue | Where-Object Path -eq "$Out\bloodbind-test.exe" | Stop-Process }
