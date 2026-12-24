# Checks the running engine from outside: injects harmless keys (F13-F24) and one side-button press
# that the test profile maps, then watches what comes out. Uses its own copy and settings.
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference='Stop'
if (Get-Process bloodbind-test -ErrorAction SilentlyContinue) { throw 'another test is running' }
$dir = Join-Path ([IO.Path]::GetTempPath()) "bloodbind-live-$PID"; New-Item -ItemType Directory $dir | Out-Null
Copy-Item $Exe "$dir\bloodbind-test.exe"
$all=(New-Object -ComObject Shell.Application).NameSpace('shell:AppsFolder').Items()
$classic,$store='*charmap.exe','Microsoft.WindowsCalculator_*' | ForEach-Object { $like=$_; 'shell:AppsFolder\\'+(($all | Where-Object Path -like $like | Select-Object -First 1).Path -replace '\\','\\') }
@'
{ "next_profile": "F23", "profiles": [
 { "name": "A", "binds": [ {"button":"F13","send":"F20"}, {"button":"Mouse Back","send":"Ctrl+F22"} ] },
 { "name": "B", "binds": [ {"button":"F13","send":"F21"}, {"button":"F14","open":"MARKER"}, {"button":"F15","open":"CLASSIC"}, {"button":"F16","open":"STORE"} ] } ] }
'@.Replace('CLASSIC',$classic).Replace('STORE',$store).Replace('MARKER', "$dir\open me.cmd".Replace('\','\\')) | Set-Content "$dir\bloodbind.json"
Set-Content "$dir\open me.cmd" '@echo opened> "%~dp0opened.txt"'
Add-Type @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Threading; using System.Diagnostics;
public static class Live {
  delegate IntPtr H(int c, IntPtr w, IntPtr l);
  [DllImport("user32")] static extern IntPtr SetWindowsHookEx(int id, H h, IntPtr m, uint t);
  [DllImport("user32")] static extern IntPtr CallNextHookEx(IntPtr h, int c, IntPtr w, IntPtr l);
  [DllImport("kernel32", CharSet=CharSet.Unicode)] static extern IntPtr GetModuleHandle(string n);
  [DllImport("user32")] static extern bool PeekMessage(out M m, IntPtr h, uint a, uint b, uint r);
  [DllImport("user32")] static extern uint SendInput(uint n, ref I i, int s);
  struct M { public IntPtr h; public uint msg; public IntPtr w,l; public uint t; public int x,y; }
  [StructLayout(LayoutKind.Explicit, Size=40)] struct I { [FieldOffset(0)] public uint type; [FieldOffset(8)] public ushort vk; [FieldOffset(12)] public uint kf; [FieldOffset(16)] public uint data; [FieldOffset(20)] public uint mf; }
  public static List<string> Log=new List<string>(); static Stopwatch sw=Stopwatch.StartNew(); static H keep;
  public static void Start(){ keep=(c,w,l)=>{ if(c==0){ int vk=Marshal.ReadInt32(l); bool ours=Marshal.ReadInt64(l,16)==0x4D444B21; if(ours) Log.Add((((int)w==0x100||(int)w==0x104)?"+":"-")+vk.ToString("X2")); } return CallNextHookEx(IntPtr.Zero,c,w,l);}; SetWindowsHookEx(13,keep,GetModuleHandle(null),0); }
  public static void Pump(int ms){ M m; long e=sw.ElapsedMilliseconds+ms; while(sw.ElapsedMilliseconds<e){ PeekMessage(out m,IntPtr.Zero,0,0,1); Thread.Sleep(1);} }
  public static void Key(ushort vk,bool down){ var i=new I{type=1,vk=vk,kf=down?0u:2u}; SendInput(1,ref i,40); Pump(60); }
  public static void Back(bool down){ var i=new I{type=0,data=1,mf=down?0x80u:0x100u}; SendInput(1,ref i,40); Pump(60); }
  public static string Take(){ var s=string.Join(" ",Log); Log.Clear(); return s; }
  public static double Speed(int n){ var i=new I{type=0,mf=1}; var s=Stopwatch.StartNew(); for(int k=0;k<n;k++) SendInput(1,ref i,40); return s.Elapsed.TotalMilliseconds*1000/n; }
}
'@
$env:BLOODBIND_TEST='1' # its own names, so an installed BloodBind is left alone
$fail=0
function Expect($what,$want){ $got=[Live]::Take(); if($got -eq $want){"ok    $what"} else {"FAIL  $what : wanted '$want', got '$got'"; $script:fail++} }
$base=[Live]::Speed(2000)
$p=Start-Process "$dir\bloodbind-test.exe" '--engine' -PassThru; Start-Sleep -Milliseconds 900
try {
  if($p.HasExited){ $fail++; throw "engine exited with $($p.ExitCode)" }
  [Live]::Start(); [Live]::Pump(50)
  [Live]::Key(0x7C,$true);[Live]::Key(0x7C,$false); Expect 'F13 sends F20 in profile A' '+83 -83'
  if($fail){ throw 'stopping before the mouse test' }
  [Live]::Back($true);[Live]::Back($false); Expect 'side button sends Ctrl+F22' '+A2 +85 -85 -A2'
  [Live]::Key(0x86,$true);[Live]::Key(0x86,$false); Expect 'hotkey switches (only the harmless key is sent)' '+E8 -E8'
  & "$PSScriptRoot\shot.ps1" -ProcId $p.Id -Out "$dir\switcher"
  [Live]::Key(0x7C,$true);[Live]::Key(0x7C,$false); Expect 'F13 sends F21 in profile B' '+84 -84'
  [Live]::Key(0x7D,$true);[Live]::Key(0x7D,$false);[Live]::Pump(1500)
  if(Test-Path "$dir\opened.txt"){'ok    a button opens a file'}else{'FAIL  a button opens a file'; $fail++}; [Live]::Take()|Out-Null
  foreach($a in @(0x7E,'charmap','a classic app'),@(0x7F,'CalculatorApp','a Store app')){
    if(Get-Process $a[1] -ErrorAction SilentlyContinue){ "skip  $($a[2]): $($a[1]) is already open"; continue }
    [Live]::Key($a[0],$true);[Live]::Key($a[0],$false); $o=$null; for($i=0;$i -lt 60 -and !$o;$i++){ [Live]::Pump(100); $o=Get-Process $a[1] -ErrorAction SilentlyContinue }
    if($o){"ok    a button opens $($a[2]) from the list"; [Live]::Pump(500); $o | Stop-Process}else{"FAIL  a button opens $($a[2])"; $fail++}
  }
  [Live]::Take()|Out-Null
  [Live]::Key(0x86,$true); for($i=0;$i -lt 2;$i++){[Live]::Pump(380);[Live]::Key(0x86,$true)}; [Live]::Key(0x86,$false); [Live]::Take()|Out-Null
  [Live]::Pump(200); $saved=(Get-Content "$dir\active-profile.txt").Trim()
  if($saved -eq '0'){'ok    holding the hotkey keeps stepping, and the choice is saved'}else{"FAIL  saved profile $saved, wanted 0"; $fail++}
  $with=[Live]::Speed(2000)
  "pointer event cost: {0:n1} us without the engine, {1:n1} us with it" -f $base,$with
  $p.Refresh(); "engine memory: {0:n1} MB, CPU used: {1:n0} ms" -f ($p.PrivateMemorySize64/1MB),$p.TotalProcessorTime.TotalMilliseconds
} finally { if(!$p.HasExited){ Stop-Process -Id $p.Id }; "files: $dir"; if($fail){"$fail FAILED"}else{'all live checks passed'} }
