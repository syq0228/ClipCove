// ClipCove Windows preview. History lives only in the current process.
using System;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.Drawing;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using System.Linq;
using System.IO;
using System.Security.Cryptography;
using System.Reflection;
[assembly: AssemblyVersion("1.0.1.0")]
[assembly: AssemblyInformationalVersion("1.0.1-preview.1")]
[assembly: AssemblyProduct("ClipCove")]
[assembly: AssemblyTitle("ClipCove Windows Preview")]

sealed class Clip : IDisposable {
    public string Text;
    public string[] Files;
    public Bitmap Picture;
    public bool Pinned;
    public string Key;
    public string Title;
    public long Size;
    public override string ToString() { return (Pinned ? "★  " : "    ") + Title; }
    public void Dispose() { if (Picture != null) Picture.Dispose(); }

    public static Clip Read(IDataObject data) {
        if (data == null || data.GetDataPresent("ExcludeClipboardContentFromMonitorProcessing")
            || data.GetDataPresent("CanIncludeInClipboardHistory")
            || data.GetDataPresent("Clipboard Viewer Ignore")) return null;
        if (data.GetDataPresent(DataFormats.FileDrop)) {
            var files = data.GetData(DataFormats.FileDrop) as string[];
            if (files == null || files.Length == 0 || files.Length > 256) return null;
            string paths = string.Join("\n", files);
            if (paths.Length > 262144) return null;
            return new Clip { Files=files, Key="f"+paths, Size=paths.Length*4L,
                Title="文件  "+string.Join("、", files.Select(x => Path.GetFileName(x)).ToArray()) };
        }
        if (data.GetDataPresent(DataFormats.Bitmap)) {
            var image = data.GetData(DataFormats.Bitmap) as Image;
            if (image == null || (long)image.Width*image.Height > 10000000) return null;
            using (var buffer = new MemoryStream())
            using (var sha = SHA256.Create()) {
                image.Save(buffer, System.Drawing.Imaging.ImageFormat.Png);
                buffer.Position=0;
                return new Clip { Picture=new Bitmap(image), Key="i"+Convert.ToBase64String(sha.ComputeHash(buffer)),
                    Size=4L*image.Width*image.Height, Title="图片  "+image.Width+" × "+image.Height };
            }
        }
        var text=data.GetData(DataFormats.UnicodeText) as string;
        if (string.IsNullOrWhiteSpace(text) || text.Length>524288) return null;
        return new Clip { Text=text, Key="t"+text, Size=4L*text.Length,
            Title=text.Substring(0, Math.Min(200,text.Length)).Replace('\r',' ').Replace('\n',' ') };
    }
    public DataObject Export() {
        var d=new DataObject();
        if (Files!=null) {
            var paths=new StringCollection(); paths.AddRange(Files); d.SetFileDropList(paths);
        } else if (Picture!=null) d.SetImage(Picture);
        else d.SetText(Text,TextDataFormat.UnicodeText);
        return d;
    }
}

sealed class PanelWindow : Form {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h,int id,uint flags,uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h,int id);
    [DllImport("user32.dll")] static extern bool AddClipboardFormatListener(IntPtr h);
    [DllImport("user32.dll")] static extern bool RemoveClipboardFormatListener(IntPtr h);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    const int Limit=100;
    const long Budget=96L*1024*1024;
    readonly List<Clip> history=new List<Clip>();
    readonly ListBox list=new ListBox();
    readonly TextBox search=new TextBox();
    readonly PictureBox preview=new PictureBox();
    readonly Label status=new Label();
    readonly NotifyIcon tray=new NotifyIcon();
    readonly Timer retry=new Timer { Interval=120 };
    bool paused, quitting, listening, shortcut;
    int attempts;

    Button ActionButton(string label, Action action) {
        var b=new Button {Text=label, AutoSize=true, FlatStyle=FlatStyle.System};
        b.Click+=delegate { action(); }; return b;
    }
    PanelWindow() {
        Text="ClipCove  ·  Windows 预览版";
        Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        Font=new Font("Microsoft YaHei UI",10);
        AutoScaleMode=AutoScaleMode.Dpi;
        StartPosition=FormStartPosition.CenterScreen;
        ClientSize=new Size(580,520); MinimumSize=new Size(510,460);
        BackColor=Color.White; KeyPreview=true;
        var grid=new TableLayoutPanel {Dock=DockStyle.Fill, Padding=new Padding(14), ColumnCount=1, RowCount=6};
        grid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
        foreach (float h in new float[]{34,36,0,106,46,52})
            grid.RowStyles.Add(h==0 ? new RowStyle(SizeType.Percent,100) : new RowStyle(SizeType.Absolute,h));
        grid.Controls.Add(new Label { Text="搜索文字或文件名     ·     Ctrl + Alt + V 呼出", Dock=DockStyle.Fill },0,0);
        search.Dock=DockStyle.Fill;search.AccessibleName="搜索剪贴板历史";
        search.TextChanged+=delegate { RefreshList(); };grid.Controls.Add(search,0,1);
        list.Dock=DockStyle.Fill;list.IntegralHeight=false;list.HorizontalScrollbar=true;
        list.SelectedIndexChanged+=delegate { preview.Image=Selected==null?null:Selected.Picture; };
        list.DoubleClick+=delegate { Restore(); };grid.Controls.Add(list,0,2);
        preview.Dock=DockStyle.Fill;preview.SizeMode=PictureBoxSizeMode.Zoom;grid.Controls.Add(preview,0,3);
        var bar=new FlowLayoutPanel {Dock=DockStyle.Fill};
        var pause=new Button { Text="暂停记录",AutoSize=true };
        pause.Click+=delegate { paused=!paused; retry.Stop(); pause.Text=paused?"继续记录":"暂停记录"; RefreshList(); };
        bar.Controls.AddRange(new Control[]{ActionButton("复制",Restore),ActionButton("置顶 / 取消",Pin),
            ActionButton("删除",DeleteItem), pause,ActionButton("清空",ClearItems)});
        grid.Controls.Add(bar,0,4); status.Dock=DockStyle.Fill; status.ForeColor=Color.FromArgb(38,86,146);
        grid.Controls.Add(status,0,5);Controls.Add(grid);
        retry.Tick+=delegate { retry.Stop(); CaptureLatest(); };
        KeyDown+=delegate(object sender,KeyEventArgs e) {
            if (e.KeyCode==Keys.Escape) Hide();
            else if (e.KeyCode==Keys.Enter) { if(e.Control) Pin(); else Restore(); }
            else if (e.KeyCode==Keys.Delete && list.Focused) DeleteItem();
            else if ((e.KeyCode==Keys.Up || e.KeyCode==Keys.Down) && list.Items.Count>0)
                list.SelectedIndex=Math.Max(0,Math.Min(list.Items.Count-1,list.SelectedIndex+(e.KeyCode==Keys.Up?-1:1)));
            else return;
            e.SuppressKeyPress=true;
        };
    }
    Clip Selected { get { return list.SelectedItem as Clip; } }
    void RefreshList() {
        preview.Image=null;list.BeginUpdate();list.Items.Clear();
        foreach(var c in history.OrderByDescending(x=>x.Pinned))
            if ((c.Text??c.Title).IndexOf(search.Text,StringComparison.OrdinalIgnoreCase)>=0) list.Items.Add(c);
        if(list.Items.Count>0) list.SelectedIndex=0;
        list.EndUpdate();
        status.Text=(!listening?"监听不可用":paused?"已暂停":"记录中")+" · "+history.Count+" 条 · 仅内存保存，退出即清空\n"+
            (shortcut?"回车复制，Esc 隐藏。":"快捷键不可用，请点击托盘图标。")+"复制敏感内容前请暂停。";
    }
    void Add(Clip c) {
        if(c==null)return;
        var old=history.Find(x=>x.Key==c.Key);
        if(old!=null) { c.Pinned=old.Pinned; Remove(old); }
        history.Insert(0,c);
        while(history.Count>Limit || history.Sum(x=>x.Size)>Budget)
            Remove(history.Last(x=>!x.Pinned));
        RefreshList();
    }
    void Remove(Clip c) { preview.Image=null;history.Remove(c);c.Dispose(); }
    void Pin() { if(Selected!=null){ Selected.Pinned=!Selected.Pinned;RefreshList(); } }
    void DeleteItem() { if(Selected!=null){ Remove(Selected);RefreshList(); } }
    void ClearItems() {
        if(MessageBox.Show("清空所有未置顶记录？","ClipCove",MessageBoxButtons.YesNo)!=DialogResult.Yes)return;
        foreach(var c in history.Where(x=>!x.Pinned).ToArray()) Remove(c);
        RefreshList();
    }
    void Restore() {
        var c=Selected;if(c==null)return;
        try {
            if(c.Files!=null && c.Files.Any(x=>!File.Exists(x)&&!Directory.Exists(x))) {
                status.Text="文件已移动或删除，请重新复制。";return;
            }
            Clipboard.SetDataObject(c.Export(),true,5,60); Hide();
        } catch(Exception) { status.Text="暂时无法复制，请重试。"; }
    }
    void CaptureLatest() {
        if(paused || !listening)return;
        try { Add(Clip.Read(Clipboard.GetDataObject())); }
        catch(ExternalException) { if(++attempts<4)retry.Start(); }
        catch(Exception) { status.Text="已跳过无法读取的剪贴板内容。"; }
    }
    void Reveal() { Show();WindowState=FormWindowState.Normal;SetForegroundWindow(Handle);search.Focus();search.SelectAll(); }
    protected override void WndProc(ref Message m) {
        if(m.Msg==0x031D && listening && !paused) { attempts=0;retry.Stop();retry.Start(); }
        if(m.Msg==0x0312 && m.WParam.ToInt32()==1) { if(Visible && ContainsFocus) Hide();else Reveal(); }
        base.WndProc(ref m);
    }
    protected override void OnShown(EventArgs e) {
        base.OnShown(e);
        tray.Icon=Icon;tray.Text="ClipCove · Ctrl + Alt + V";
        tray.ContextMenuStrip=new ContextMenuStrip();
        tray.ContextMenuStrip.Items.Add("打开",null,delegate { Reveal(); });
        tray.ContextMenuStrip.Items.Add("退出并清空历史",null,delegate { quitting=true; Close(); });
        tray.MouseClick+=delegate(object s,MouseEventArgs a){ if(a.Button==MouseButtons.Left)Reveal(); };
        tray.Visible=true;
        listening=AddClipboardFormatListener(Handle);
        shortcut=RegisterHotKey(Handle,1,0x4003,(uint)Keys.V);
        RefreshList();
    }
    protected override void OnFormClosing(FormClosingEventArgs e) {
        if(!quitting && e.CloseReason==CloseReason.UserClosing) {e.Cancel=true;Hide();return;}
        if(listening)RemoveClipboardFormatListener(Handle);
        if(shortcut)UnregisterHotKey(Handle,1);
        retry.Dispose();tray.Dispose();preview.Image=null;
        foreach(var c in history)c.Dispose();
        base.OnFormClosing(e);
    }
    static int Test() {
        using(var w=new PanelWindow()) {
            var d=new DataObject();d.SetText("海湾");w.Add(Clip.Read(d));w.Pin();
            for(int i=0;i<110;i++){d.SetText("item "+i);w.Add(Clip.Read(d));}
            w.Add(Clip.Read(d));
            if(w.history.Count!=100 || w.history.Count(x=>x.Text=="item 109")!=1)return 1;
            w.search.Text="海湾";
            if(w.list.Items.Count!=1 || !w.Selected.Pinned || w.Selected.Export().GetText()!="海湾")return 2;
            w.DeleteItem();if(w.list.Items.Count!=0)return 3;
            using(var bmp=new Bitmap(30,20)) {
                d=new DataObject();d.SetImage(bmp);
                using(var c=Clip.Read(d)) if(c.Export().GetImage().Width!=30)return 4;
            }
            d=new DataObject();d.SetFileDropList(new StringCollection { @"C:\demo.txt" });
            using(var c=Clip.Read(d)) if(c.Export().GetFileDropList()[0]!=@"C:\demo.txt")return 5;
            d.SetData("ExcludeClipboardContentFromMonitorProcessing",true);
            if(Clip.Read(d)!=null)return 6;
        }
        return 0;
    }
    [STAThread] static int Main(string[] args) {
        SetProcessDPIAware(); Application.EnableVisualStyles();
        if(args.Contains("--self-test")) {
            try {return Test();} catch(Exception ex) {File.WriteAllText("test-error.txt",ex.ToString());return 10;}
        }
        bool first;
        using(var mutex=new System.Threading.Mutex(true,@"Local\ClipCove.Windows",out first)) {
            if(!first) { MessageBox.Show("ClipCove 已运行，请点击托盘图标。");return 0; }
            Application.Run(new PanelWindow());
        }
        return 0;
    }
}
