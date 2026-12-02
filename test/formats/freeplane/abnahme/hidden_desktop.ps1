# Startet Programme auf einem unsichtbaren Desktop (Göran sieht nichts, kein Fokusklau),
# knipst ihre Fenster per PrintWindow und schickt Tasten (z. B. Enter für Dialoge).
# -Title '=Text' = Fenstertitel genau so.
# .\hidden.ps1 -Start "cmdline"      -> PID
# .\hidden.ps1 -Shot <pid> -Out x.png [-Title teil]
# .\hidden.ps1 -List <pid>
param([string]$Start, [int]$Shot, [int]$List, [int]$Key, [int]$Vk = 13, [string]$Out, [string]$Title = '', [string]$Dir = 'P:\tmp\fp')
$src = @'
using System; using System.Runtime.InteropServices; using System.Text; using System.Drawing; using System.Drawing.Imaging; using System.Threading; using System.Collections.Generic;
public static class HiddenDesk2 {
  const string Name = "areole_abnahme";
  [DllImport("user32.dll", SetLastError=true)] static extern IntPtr CreateDesktop(string n, IntPtr d, IntPtr m, int f, uint a, IntPtr s);
  [DllImport("user32.dll", SetLastError=true)] static extern IntPtr OpenDesktop(string n, int f, bool i, uint a);
  [DllImport("user32.dll", SetLastError=true)] static extern bool SetThreadDesktop(IntPtr d);
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr d, EnumProc p, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] struct SI { public int cb; public string r; public string desk; public string title; public int x,y,w,h,cx,cy,fill,flags; public short show, r2; public IntPtr r3, i, o, e; }
  [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr hp, ht; public int pid, tid; }
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inh, uint fl, IntPtr env, string dir, ref SI si, out PI pi);
  static IntPtr Desk() { var d = OpenDesktop(Name, 0, false, 0x10000000); if (d == IntPtr.Zero) d = CreateDesktop(Name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero); return d; }
  public static int Start(string cmd, string dir) {
    Desk(); var si = new SI(); si.cb = Marshal.SizeOf(si); si.desk = "WinSta0\\" + Name; PI pi;
    if (!CreateProcess(null, new StringBuilder(cmd), IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, dir, ref si, out pi)) throw new Exception("CreateProcess " + Marshal.GetLastWin32Error());
    return pi.pid;
  }
  static List<IntPtr> Windows(IntPtr d, HashSet<uint> pids, List<string> titles) {
    var res = new List<IntPtr>();
    EnumDesktopWindows(d, (h, l) => { uint p; GetWindowThreadProcessId(h, out p); var sb = new StringBuilder(512); GetWindowText(h, sb, 512);
      if ((pids.Count == 0 || pids.Contains(p)) && IsWindowVisible(h)) { res.Add(h); titles.Add(p + " | " + sb); } return true; }, IntPtr.Zero);
    return res;
  }
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static string Key(int[] pids, string title, int vk) { string r = "kein Fenster"; var t = new Thread(() => { var d = Desk(); SetThreadDesktop(d); var titles = new List<string>();
      var ws = Windows(d, new HashSet<uint>(Array.ConvertAll(pids, x => (uint)x)), titles);
      for (int k = 0; k < ws.Count; k++) { var tt = titles[k].Substring(titles[k].IndexOf(" | ") + 3); if (title.StartsWith("=") ? tt != title.Substring(1) : titles[k].IndexOf(title, StringComparison.OrdinalIgnoreCase) < 0) continue;
        PostMessage(ws[k], 0x0100, (IntPtr)vk, IntPtr.Zero); Thread.Sleep(50); PostMessage(ws[k], 0x0101, (IntPtr)vk, (IntPtr)unchecked((int)0xC0000001)); r = titles[k]; break; } });
    t.Start(); t.Join(); return r; }
  public static string List(int[] pids) { string outS = ""; var t = new Thread(() => { var d = Desk(); SetThreadDesktop(d); var titles = new List<string>(); Windows(d, new HashSet<uint>(Array.ConvertAll(pids, x => (uint)x)), titles); outS = string.Join("\n", titles); }); t.Start(); t.Join(); return outS; }
  public static string Shot(int[] pids, string path, string title) {
    string result = "kein Fenster";
    var t = new Thread(() => { var d = Desk(); SetThreadDesktop(d); var titles = new List<string>();
      var ws = Windows(d, new HashSet<uint>(Array.ConvertAll(pids, x => (uint)x)), titles);
      for (int k = 0; k < ws.Count; k++) { if (title != "" && titles[k].IndexOf(title, StringComparison.OrdinalIgnoreCase) < 0) continue;
        RECT r; GetWindowRect(ws[k], out r); int w = r.R - r.L, h = r.B - r.T; if (w < 50 || h < 50) continue;
        using (var bmp = new Bitmap(w, h)) { using (var g = Graphics.FromImage(bmp)) { var dc = g.GetHdc(); PrintWindow(ws[k], dc, 2); g.ReleaseHdc(dc); } bmp.Save(path, ImageFormat.Png); }
        result = titles[k] + " " + w + "x" + h; break; } });
    t.Start(); t.Join(); return result;
  }
}
'@
if (-not ([System.Management.Automation.PSTypeName]'HiddenDesk2').Type) { Add-Type -TypeDefinition $src -ReferencedAssemblies System.Drawing }
function Get-Tree([int]$root) { $all = Get-CimInstance Win32_Process; $ids = @($root); $added = $true; while ($added) { $added = $false; foreach ($p in $all) { if ($ids -contains $p.ParentProcessId -and -not ($ids -contains $p.ProcessId)) { $ids += [int]$p.ProcessId; $added = $true } } }; return [int[]]$ids }
if ($Start) { [HiddenDesk2]::Start($Start, $Dir) }
elseif ($Shot) { [HiddenDesk2]::Shot((Get-Tree $Shot), $Out, $Title) }
elseif ($Key) { [HiddenDesk2]::Key((Get-Tree $Key), $Title, $Vk) }
elseif ($List) { [HiddenDesk2]::List((Get-Tree $List)) }
