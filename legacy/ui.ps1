$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
try {
Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Text.RegularExpressions;

public static class MaskMapBuilder {
  static string[] paths = new string[3];
  static Label[] boxes = new Label[3];
  static PictureBox[] thumbs = new PictureBox[3];
  static PictureBox outputPreview;
  static ComboBox previewMode;
  static Bitmap rgbPreview,alphaPreview;
  static ToolTip tips;
  static Label outputTile;
  static Button saveButton;
  static string outputPath;
  static string sessionFolder;
  static Point dragStart;
  static bool dragArmed;
  static readonly string[] textureNames = {"Metallic","Ambient Occlusion","Roughness"};
  static Form form;
  static Label status;
  static byte[] ReadPixels(Bitmap source) {
    int w = source.Width, h = source.Height;
    using (Bitmap copy = new Bitmap(w,h,PixelFormat.Format32bppArgb)) {
      using (Graphics g = Graphics.FromImage(copy)) {
        g.CompositingMode = System.Drawing.Drawing2D.CompositingMode.SourceCopy;
        g.DrawImageUnscaled(source,0,0);
      }
      BitmapData d = copy.LockBits(new Rectangle(0,0,w,h),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
      try {
        byte[] bytes = new byte[checked(w*h*4)];
        for(int y=0;y<h;y++) Marshal.Copy(IntPtr.Add(d.Scan0,y*d.Stride),bytes,y*w*4,w*4);
        return bytes;
      } finally { copy.UnlockBits(d); }
    }
  }
  static byte Gray(byte[] a,int i) {
    return (byte)((299*a[i+2]+587*a[i+1]+114*a[i]+500)/1000);
  }
  static void SwapPicture(PictureBox box,Image next) {
    Image old=box.Image;box.Image=next;if(old!=null)old.Dispose();
  }
  static Bitmap Thumbnail(Bitmap source) {
    double ratio=Math.Min(220.0/source.Width,150.0/source.Height);
    int w=Math.Max(1,(int)Math.Round(source.Width*ratio)),h=Math.Max(1,(int)Math.Round(source.Height*ratio));
    Bitmap thumb=new Bitmap(w,h);using(Graphics g=Graphics.FromImage(thumb)) {
      g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
      g.DrawImage(source,0,0,w,h);
    }
    return thumb;
  }
  static void ClearPreview() {
    outputPreview.Image=null;
    if(rgbPreview!=null)rgbPreview.Dispose();
    if(alphaPreview!=null)alphaPreview.Dispose();
    rgbPreview=null;alphaPreview=null;previewMode.Enabled=false;
  }
  static void BuildPreviews(byte[] pixels,int w,int h) {
    ClearPreview();
    double ratio=Math.Min(240.0/w,154.0/h);
    int tw=Math.Max(1,(int)Math.Round(w*ratio)),th=Math.Max(1,(int)Math.Round(h*ratio));
    rgbPreview=new Bitmap(tw,th);alphaPreview=new Bitmap(tw,th);
    for(int y=0;y<th;y++)for(int x=0;x<tw;x++) {
      int i=((y*h/th)*w+x*w/tw)*4;
      rgbPreview.SetPixel(x,y,Color.FromArgb(pixels[i+2],pixels[i+1],pixels[i]));
      int a=pixels[i+3];alphaPreview.SetPixel(x,y,Color.FromArgb(a,a,a));
    }
    previewMode.Enabled=true;previewMode.SelectedIndex=0;outputPreview.Image=rgbPreview;
  }
  static string OutputName() {
    foreach(string path in paths) {
      if(String.IsNullOrEmpty(path))continue;
      string name=Path.GetFileNameWithoutExtension(path);
      name=Regex.Replace(name,@"(^|[ _.\-])(?:ambient[ _.\-]*occlusion|metallic|metalness|metal|roughness|rough|rgh|smoothness|occlusion|ao|maskmap)(?=$|[ _.\-])","$1",RegexOptions.IgnoreCase);
      name=Regex.Replace(name,@"(?:AmbientOcclusion|Metallic|Metalness|Roughness|Smoothness|Occlusion)$","",RegexOptions.IgnoreCase);
      name=Regex.Replace(name,@"[ _.\-]{2,}","_").Trim(' ','_','-','.');
      if(!String.IsNullOrWhiteSpace(name)) {
        if(name.Length>110)name=name.Substring(0,110).TrimEnd(' ','_','-','.');
        return name+"_MaskMap.png";
      }
    }
    return "MaskMap.png";
  }
  static void Pack(string destination) {
    int w=1024,h=1024;
    bool hasSize=false;
    byte[][] maps=new byte[3][];
    for(int map=0;map<3;map++) {
      if(String.IsNullOrEmpty(paths[map]))continue;
      using(Bitmap source=new Bitmap(paths[map])) {
        if(!hasSize) {w=source.Width;h=source.Height;hasSize=true;}
        if(source.Width!=w || source.Height!=h)throw new Exception("Provided textures must have the same dimensions.");
        maps[map]=ReadPixels(source);
      }
    }
    byte[] pixels=new byte[checked(w*h*4)];
    for(int i=0;i<pixels.Length;i+=4) {
      pixels[i]=255;
      pixels[i+1]=maps[1]==null?(byte)255:Gray(maps[1],i);
      pixels[i+2]=maps[0]==null?(byte)0:Gray(maps[0],i);
      pixels[i+3]=maps[2]==null?(byte)128:(byte)(255-Gray(maps[2],i));
    }
      using(Bitmap output=new Bitmap(w,h,PixelFormat.Format32bppArgb)) {
        BitmapData d=output.LockBits(new Rectangle(0,0,w,h),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb);
        try { for(int y=0;y<h;y++) Marshal.Copy(pixels,y*w*4,IntPtr.Add(d.Scan0,y*d.Stride),w*4); }
        finally { output.UnlockBits(d); }
        output.Save(destination,ImageFormat.Png);
        BuildPreviews(pixels,w,h);
      }
      status.Text="Generated "+w+" x "+h+" PNG. Drag the file below into a folder.";
  }
  static readonly string[] emptyText={"Optional - default metallic 0","Optional - default AO 1","Optional - default roughness 0.5"};
  static void InvalidateOutput() {
    outputPath=null;outputTile.Text="Generated PNG will appear here";outputTile.Cursor=Cursors.Default;outputTile.Enabled=false;outputPreview.Cursor=Cursors.Default;saveButton.Enabled=false;ClearPreview();
    status.Text="Missing maps use defaults. Generate whenever ready.";
  }
  static void ClearInput(int i) {
    paths[i]=null;SwapPicture(thumbs[i],null);tips.SetToolTip(boxes[i],"");tips.SetToolTip(thumbs[i],"");boxes[i].Text=emptyText[i];boxes[i].ForeColor=Color.DimGray;InvalidateOutput();
  }
  static void SetInput(int i,string path) {
    if(!File.Exists(path)) {MessageBox.Show(form,"Select an existing image file.");return;}
    try {
      using(Bitmap test=new Bitmap(path)) { if(test.Width<1 || test.Height<1) throw new Exception("Empty image."); SwapPicture(thumbs[i],Thumbnail(test)); }
    } catch(Exception) {MessageBox.Show(form,"This file is not a supported image.","Invalid image",MessageBoxButtons.OK,MessageBoxIcon.Warning);return;}
    paths[i]=path;
    boxes[i].Text=Path.GetFileName(path);tips.SetToolTip(boxes[i],path);tips.SetToolTip(thumbs[i],path);
    boxes[i].ForeColor=Color.FromArgb(25,45,60);
    InvalidateOutput();
  }
  static void Browse(int i) {
    using(OpenFileDialog d=new OpenFileDialog()) {
      d.Title="Select "+textureNames[i]+" texture";
      d.Filter="Image files|*.png;*.jpg;*.jpeg;*.bmp;*.tif;*.tiff;*.gif|All files|*.*";
      if(d.ShowDialog(form)==DialogResult.OK) SetInput(i,d.FileName);
    }
  }
  static void AddDropTarget(Control control,int i) {
    control.AllowDrop=true;
    control.DragEnter+=delegate(object sender,DragEventArgs e) {
      e.Effect=DragDropEffects.None;
      if(e.Data.GetDataPresent(DataFormats.FileDrop)) {
        string[] files=e.Data.GetData(DataFormats.FileDrop) as string[];
        if(files!=null && files.Length==1 && File.Exists(files[0])) e.Effect=DragDropEffects.Copy;
      }
      if(e.Effect==DragDropEffects.Copy) boxes[i].BackColor=Color.FromArgb(211,238,255);
    };
    control.DragLeave+=delegate {boxes[i].BackColor=Color.White;};
    control.DragDrop+=delegate(object sender,DragEventArgs e) {
      boxes[i].BackColor=Color.White;
      if(e.Data.GetDataPresent(DataFormats.FileDrop)) {
        string[] files=e.Data.GetData(DataFormats.FileDrop) as string[];
        if(files!=null && files.Length==1) SetInput(i,files[0]);
      }
    };
  }
  static void Generate(object sender,EventArgs e) {
    try {
      form.UseWaitCursor=true;status.Text="Packing textures...";status.Refresh();
      string dir=Path.Combine(sessionFolder,Guid.NewGuid().ToString("N"));
      Directory.CreateDirectory(dir);
      string destination=Path.Combine(dir,OutputName());
      Pack(destination);
      outputPath=destination;
      outputTile.Text=Path.GetFileName(destination);tips.SetToolTip(outputTile,outputTile.Text);outputPreview.Cursor=Cursors.Hand;
      outputTile.Enabled=true;outputTile.Cursor=Cursors.Hand;saveButton.Enabled=true;
    } catch(Exception ex) {
      InvalidateOutput();
      status.Text="Export failed.";MessageBox.Show(form,ex.Message,"Export failed",MessageBoxButtons.OK,MessageBoxIcon.Error);
    } finally {form.UseWaitCursor=false;}
  }
  static void SaveOutput(object sender,EventArgs e) {
    if(String.IsNullOrEmpty(outputPath)||!File.Exists(outputPath))return;
    using(SaveFileDialog d=new SaveFileDialog()) {
      d.Filter="PNG image|*.png";d.DefaultExt="png";d.AddExtension=true;d.FileName=Path.GetFileName(outputPath);
      if(d.ShowDialog(form)!=DialogResult.OK)return;
      foreach(string p in paths) if(!String.IsNullOrEmpty(p) && String.Equals(Path.GetFullPath(p),Path.GetFullPath(d.FileName),StringComparison.OrdinalIgnoreCase)) {MessageBox.Show(form,"Choose a destination different from your input textures.");return;}
      try {File.Copy(outputPath,d.FileName,true);status.Text="Saved: "+Path.GetFileName(d.FileName);}
      catch(Exception ex){MessageBox.Show(form,ex.Message,"Save failed");}
    }
  }
  static void DragOutput(object sender,MouseEventArgs e) {
    if(!dragArmed || (e.Button & MouseButtons.Left)==0 || String.IsNullOrEmpty(outputPath) || !File.Exists(outputPath)) return;
    Size threshold=SystemInformation.DragSize;
    if(Math.Abs(e.X-dragStart.X)<threshold.Width/2 && Math.Abs(e.Y-dragStart.Y)<threshold.Height/2)return;
    dragArmed=false;
    DataObject data=new DataObject(DataFormats.FileDrop,new string[]{outputPath});
    DragDropEffects result=((Control)sender).DoDragDrop(data,DragDropEffects.Copy);
    if(result==DragDropEffects.Copy)status.Text="Copied "+Path.GetFileName(outputPath)+". You can drag it again.";
  }
  static void AddDragSource(Control c) {
    c.MouseDown+=delegate(object sender,MouseEventArgs e){dragArmed=e.Button==MouseButtons.Left;dragStart=e.Location;};
    c.MouseMove+=DragOutput;c.MouseUp+=delegate {dragArmed=false;};
  }
  public static void Run() {
    Application.EnableVisualStyles();
    Application.SetCompatibleTextRenderingDefault(false);
    tips=new ToolTip();
    form=new Form();form.Text="HDRP Mask Map Builder";form.ClientSize=new Size(810,585);form.StartPosition=FormStartPosition.CenterScreen;form.FormBorderStyle=FormBorderStyle.FixedDialog;form.MaximizeBox=false;form.AutoScaleMode=AutoScaleMode.Dpi;
    form.Font=new Font("Segoe UI",10);
    Label header=new Label();header.Text="HDRP Mask Map Builder";header.Font=new Font("Segoe UI",18,FontStyle.Bold);header.SetBounds(22,15,760,40);form.Controls.Add(header);
    sessionFolder=Path.Combine(Path.GetTempPath(),"HDRP_MaskMap_"+Guid.NewGuid().ToString("N"));
    string[] names={"Metallic  /  Red","Ambient Occlusion  /  Green","Roughness  /  Inverted Alpha"};
    for(int i=0;i<3;i++) {
      int index=i,x=24+i*258;
      Label l=new Label();l.Text=names[i];l.Font=new Font("Segoe UI",10,FontStyle.Bold);l.SetBounds(x,65,246,23);form.Controls.Add(l);
      PictureBox thumb=new PictureBox();thumb.SizeMode=PictureBoxSizeMode.Zoom;thumb.BackColor=Color.FromArgb(235,238,242);thumb.BorderStyle=BorderStyle.FixedSingle;thumb.SetBounds(x,91,246,155);thumbs[i]=thumb;form.Controls.Add(thumb);
      thumb.Click+=delegate {Browse(index);};
      Label b=new Label();b.Text=emptyText[i];b.TextAlign=ContentAlignment.MiddleLeft;b.Padding=new Padding(6,0,0,0);b.AutoEllipsis=true;b.BorderStyle=BorderStyle.FixedSingle;b.BackColor=Color.White;b.ForeColor=Color.DimGray;b.SetBounds(x,251,246,30);boxes[i]=b;form.Controls.Add(b);AddDropTarget(b,i);AddDropTarget(l,i);AddDropTarget(thumb,i);
      Button browse=new Button();browse.Text="Browse...";browse.SetBounds(x,287,160,30);browse.Click+=delegate {Browse(index);};form.Controls.Add(browse);
      Button clear=new Button();clear.Text="Clear";clear.SetBounds(x+168,287,78,30);clear.Click+=delegate{ClearInput(index);};form.Controls.Add(clear);
    }
    Button generate=new Button();generate.Text="Generate Mask Map PNG";generate.SetBounds(24,330,762,38);generate.Click+=Generate;form.Controls.Add(generate);form.AcceptButton=generate;
    outputPreview=new PictureBox();outputPreview.SizeMode=PictureBoxSizeMode.Zoom;outputPreview.BackColor=Color.FromArgb(235,238,242);outputPreview.BorderStyle=BorderStyle.FixedSingle;outputPreview.SetBounds(24,384,246,154);form.Controls.Add(outputPreview);AddDragSource(outputPreview);
    Label outLabel=new Label();outLabel.Text="OUTPUT PREVIEW";outLabel.Font=new Font("Segoe UI",11,FontStyle.Bold);outLabel.SetBounds(286,384,500,25);form.Controls.Add(outLabel);
    outputTile=new Label();outputTile.Text="Generated PNG will appear here";outputTile.TextAlign=ContentAlignment.MiddleLeft;outputTile.Padding=new Padding(8,0,0,0);outputTile.AutoEllipsis=true;outputTile.Font=new Font("Segoe UI",11,FontStyle.Bold);outputTile.BackColor=Color.FromArgb(220,238,248);outputTile.BorderStyle=BorderStyle.FixedSingle;outputTile.SetBounds(286,412,500,38);outputTile.Enabled=false;form.Controls.Add(outputTile);AddDragSource(outputTile);
    previewMode=new ComboBox();previewMode.DropDownStyle=ComboBoxStyle.DropDownList;previewMode.Items.AddRange(new object[]{"RGB channels","Alpha / Smoothness"});previewMode.SelectedIndex=0;previewMode.Enabled=false;previewMode.SetBounds(286,458,220,32);previewMode.SelectedIndexChanged+=delegate {outputPreview.Image=previewMode.SelectedIndex==1?alphaPreview:rgbPreview;};form.Controls.Add(previewMode);
    saveButton=new Button();saveButton.Text="Save As...";saveButton.SetBounds(518,457,268,32);saveButton.Enabled=false;saveButton.Click+=SaveOutput;form.Controls.Add(saveButton);
    Label hint=new Label();hint.Text="Drag the preview or filename into File Explorer.";hint.SetBounds(286,500,500,35);form.Controls.Add(hint);
    status=new Label();status.Text="All maps optional. Drop files onto thumbnails or use Browse.";status.SetBounds(24,550,762,30);status.AutoEllipsis=true;form.Controls.Add(status);
    try {Application.Run(form);} finally {try {if(Directory.Exists(sessionFolder))Directory.Delete(sessionFolder,true);}catch{}}
  }
}
'@
[MaskMapBuilder]::Run()
} catch {
[System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'HDRP Mask Map Builder',0,16) | Out-Null
}
