# Makes art/icon.ico, art/icon.png and art/logo.rgba from the two source pictures.
$ErrorActionPreference='Stop'
$art=(Resolve-Path "$PSScriptRoot\..\art").Path
Add-Type -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Private.Windows.GdiPlus,System.Private.Windows.Core -IgnoreWarnings -WarningAction SilentlyContinue -CompilerOptions '/unsafe' @'
using System; using System.IO; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public class Pic { public int W,H; public byte[] P; // BGRA
  public Pic(int w,int h){W=w;H=h;P=new byte[w*h*4];}
  public static Pic Load(string f){ using(var b=new Bitmap(f)){ var p=new Pic(b.Width,b.Height); var d=b.LockBits(new Rectangle(0,0,p.W,p.H),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb); Marshal.Copy(d.Scan0,p.P,0,p.P.Length); b.UnlockBits(d); return p; } }
  public byte[] Png(){ using(var b=new Bitmap(W,H,PixelFormat.Format32bppArgb)){ var d=b.LockBits(new Rectangle(0,0,W,H),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb); Marshal.Copy(P,0,d.Scan0,P.Length); b.UnlockBits(d); var m=new MemoryStream(); b.Save(m,ImageFormat.Png); return m.ToArray(); } }
  int Max(int i){ return Math.Max(P[i*4],Math.Max(P[i*4+1],P[i*4+2])); }
  static bool[] Grow(bool[] a,int W,int H,int r){ var o=new bool[a.Length]; for(int y=0;y<H;y++)for(int x=0;x<W;x++){ int i=y*W+x; if(!a[i])continue; bool edge=x==0||y==0||x==W-1||y==H-1||!a[i-1]||!a[i+1]||!a[i-W]||!a[i+W]; o[i]=true; if(edge) for(int v=-r;v<=r;v++)for(int u=-r;u<=r;u++){ int X=x+u,Y=y+v; if(u*u+v*v<=r*r&&X>=0&&Y>=0&&X<W&&Y<H) o[Y*W+X]=true; } } return o; }
  static bool[] Not(bool[] a){ var o=new bool[a.Length]; for(int i=0;i<a.Length;i++)o[i]=!a[i]; return o; }
  // Everything the dark backdrop can reach from the corner is clear; small dark seams stay solid.
  public void CutOut(int dark,int seam){ var fg=new bool[W*H]; for(int i=0;i<fg.Length;i++) fg[i]=Max(i)>dark;
    fg=Not(Grow(Not(Grow(fg,W,H,seam)),W,H,seam+1));
    var bg=new bool[W*H]; var q=new Stack<int>(); q.Push(0); bg[0]=true; while(q.Count>0){ int i=q.Pop(),x=i%W,y=i/W; if(x>0&&!bg[i-1]&&!fg[i-1]){bg[i-1]=true;q.Push(i-1);} if(x<W-1&&!bg[i+1]&&!fg[i+1]){bg[i+1]=true;q.Push(i+1);} if(y>0&&!bg[i-W]&&!fg[i-W]){bg[i-W]=true;q.Push(i-W);} if(y<H-1&&!bg[i+W]&&!fg[i+W]){bg[i+W]=true;q.Push(i+W);} }
    for(int i=0;i<bg.Length;i++) P[i*4+3]=(byte)(bg[i]?0:255); }
  // For showing on a dark window: brightness becomes opacity, so the backdrop melts away.
  public void Lift(int lo,int hi){ for(int i=0;i<W*H;i++){ int m=Max(i); P[i*4+3]=(byte)Math.Clamp((m-lo)*255/(hi-lo),0,255); } }
  public Rectangle Box(int a){ int l=W,t=H,r=0,b=0; for(int y=0;y<H;y++)for(int x=0;x<W;x++) if(P[(y*W+x)*4+3]>a){ l=Math.Min(l,x);r=Math.Max(r,x+1);t=Math.Min(t,y);b=Math.Max(b,y+1);} return new Rectangle(l,t,r-l,b-t); }
  // Area average, weighted by opacity.
  public Pic Scale(double L,double T,double w,double h,int ow,int oh){ var o=new Pic(ow,oh); for(int y=0;y<oh;y++)for(int x=0;x<ow;x++){ double x0=L+x*w/ow,x1=L+(x+1)*w/ow,y0=T+y*h/oh,y1=T+(y+1)*h/oh,A=0,B=0,G=0,R=0,N=0;
      for(int v=(int)Math.Floor(y0);v<y1;v++)for(int u=(int)Math.Floor(x0);u<x1;u++){ double k=(Math.Min(x1,u+1)-Math.Max(x0,u))*(Math.Min(y1,v+1)-Math.Max(y0,v)); if(k<=0)continue; N+=k; if(u<0||v<0||u>=W||v>=H)continue; int i=(v*W+u)*4; double a=P[i+3]*k; A+=a;B+=P[i]*a;G+=P[i+1]*a;R+=P[i+2]*a; }
      int j=(y*ow+x)*4; if(A>0){o.P[j]=(byte)Math.Round(B/A);o.P[j+1]=(byte)Math.Round(G/A);o.P[j+2]=(byte)Math.Round(R/A);} o.P[j+3]=(byte)Math.Round(A/N); } return o; }
  public byte[] Dib(){ var m=new MemoryStream(); var w=new BinaryWriter(m); w.Write(40);w.Write(W);w.Write(H*2);w.Write((short)1);w.Write((short)32);w.Write(0);w.Write(0);w.Write(0);w.Write(0);w.Write(0);w.Write(0);
    for(int y=H-1;y>=0;y--) w.Write(P,y*W*4,W*4); int row=((W+31)/32)*4; for(int y=H-1;y>=0;y--){ var r=new byte[row]; for(int x=0;x<W;x++) if(P[(y*W+x)*4+3]==0) r[x/8]|=(byte)(0x80>>(x%8)); w.Write(r);} return m.ToArray(); }
  public static void Ico(string f,Pic[] ps){ var w=new BinaryWriter(File.Create(f)); w.Write((short)0);w.Write((short)1);w.Write((short)ps.Length); int at=6+16*ps.Length; var ds=new List<byte[]>(); foreach(var p in ps){ var d=p.W>=256?p.Png():p.Dib(); ds.Add(d); w.Write((byte)p.W);w.Write((byte)p.H);w.Write((short)0);w.Write((short)1);w.Write((short)32);w.Write(d.Length);w.Write(at);at+=d.Length;} foreach(var d in ds)w.Write(d); w.Close(); }
  public byte[] Rgba(){ var o=(byte[])P.Clone(); for(int i=0;i<o.Length;i+=4){ o[i]=P[i+2]; o[i+2]=P[i]; } return o; }
}
'@
$p=[Pic]::Load("$art\icon-source.jpg"); $p.CutOut(38,7); $b=$p.Box(0)
$side=$b.Height*1.02; $l=$b.X+$b.Width/2-$side/2; $t=$b.Y+$b.Height/2-$side/2
[Pic]::Ico("$art\icon.ico",[Pic[]]@(16,20,24,32,40,48,64,128,256 | ForEach-Object { $p.Scale($l,$t,$side,$side,$_,$_) }))
[IO.File]::WriteAllBytes("$art\icon.png",$p.Scale($l,$t,$side,$side,512,512).Png())
$q=[Pic]::Load("$art\logo-source.jpg"); $q.Lift(26,70); $b=$q.Box(200)
$w=480; $h=[int][math]::Round($w*$b.Height/$b.Width); $s=$q.Scale($b.X,$b.Y,$b.Width,$b.Height,$w,$h)
[IO.File]::WriteAllBytes("$art\logo.rgba",$s.Rgba()); [IO.File]::WriteAllBytes("$art\logo.png",$s.Png())
"icon box $($p.Box(0)), logo $w x $h from $b"
# contact sheet for looking at the result on light and dark
$W2=760; $c=New-Object Drawing.Bitmap $W2,330; $g=[Drawing.Graphics]::FromImage($c); $g.Clear([Drawing.Color]::FromArgb(243,243,243)); $g.FillRectangle([Drawing.Brushes]::Black,0,165,$W2,165)
foreach($y in 5,170){ $x=5; foreach($n in 16,20,24,32,48,64,128){ $m=[IO.MemoryStream]::new($p.Scale($l,$t,$side,$side,$n,$n).Png()); $im=[Drawing.Image]::FromStream($m); $g.DrawImage($im,$x,$y,$n,$n); $x+=$n+16 } }
$c.Save("$env:TEMP\bloodbind-sheet.png")
