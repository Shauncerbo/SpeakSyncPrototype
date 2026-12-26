# Windows-only asset export. The supplied PNG is never overwritten.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.IO;

public static class SpeakSyncExport {
  static int Byte(double n) { return Math.Min(255, Math.Max(0, (int)Math.Round(n))); }

  // Unmatte the studio navy from the original white/teal ink. The source
  // is continuous-tone, so keep intermediate coverage at antialiased edges.
  static Bitmap Extract(Bitmap logo) {
    if (logo.Width != 1254 || logo.Height != 1254)
      throw new ArgumentException("Recheck the source matte and bounds before exporting.");
    var symbol = new Bitmap(684, 606, PixelFormat.Format32bppArgb);
    for (int y=0; y<symbol.Height; y++)
      for (int x=0; x<symbol.Width; x++) {
        var c = logo.GetPixel(x+278,y+367);
        double coverage = Math.Max((c.R-4)/248.0,(c.G-32)/217.0);
        double a = Math.Min(1, Math.Max(0,(coverage-.052)/.943));
        if (a == 0) continue;
        symbol.SetPixel(x,y,Color.FromArgb(Byte(a*255),
          Byte((c.R-4)/a+4),Byte((c.G-32)/a+32),Byte((c.B-62)/a+62)));
      }
    return symbol;
  }

  static void Export(Bitmap bitmap, Rectangle crop, int size, double scale, string path) {
    using (var result = new Bitmap(size,size,PixelFormat.Format32bppArgb))
    using (var g = Graphics.FromImage(result)) {
      g.InterpolationMode = InterpolationMode.HighQualityBicubic;
      g.PixelOffsetMode = PixelOffsetMode.HighQuality;
      float w = (float)(size*scale), h = w*crop.Height/crop.Width;
      g.DrawImage(bitmap,new RectangleF((size-w)/2,(size-h)/2,w,h),crop,GraphicsUnit.Pixel);
      Directory.CreateDirectory(Path.GetDirectoryName(path));
      result.Save(path,ImageFormat.Png);
    }
  }

  public static void Run(string root) {
    var assets = Path.Combine(root,"assets/branding");
    using (var logo = new Bitmap(Path.Combine(assets,"speaksync_logo.png")))
    using (var symbol = Extract(logo)) {
      symbol.Save(Path.Combine(assets,"speaksync_symbol.png"),ImageFormat.Png);
      // Keep every foreground pixel inside the adaptive 66 dp safe circle.
      double radius = 0;
      for (int y=0;y<symbol.Height;y++)
        for (int x=0;x<symbol.Width;x++)
          if (symbol.GetPixel(x,y).A>0)
            radius = Math.Max(radius,Math.Sqrt(Math.Pow(x-342,2)+Math.Pow(y-303,2)));
      double scale = 32.4 * symbol.Width / (108 * radius);
      Console.WriteLine("Adaptive symbol width: {0:F1} dp",108*scale);
      var densities = new [] {"mdpi","hdpi","xhdpi","xxhdpi","xxxhdpi"};
      var sizes = new [] {48,72,96,144,192};
      for(int i=0;i<sizes.Length;i++) {
        var dir = Path.Combine(root,"android/app/src/main/res/mipmap-"+densities[i]);
        Export(logo,new Rectangle(126,144,996,996),sizes[i],1,Path.Combine(dir,"ic_launcher.png"));
        Export(symbol,new Rectangle(0,0,684,606),sizes[i]*108/48,scale,Path.Combine(dir,"ic_launcher_foreground.png"));
      }
    }
  }
}
'@
[SpeakSyncExport]::Run((Resolve-Path "$PSScriptRoot/..").Path)
