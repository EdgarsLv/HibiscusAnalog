using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Text.RegularExpressions;

// Run New-DialArt.ps1 after changing the design. Distances use the same
// 416 px dial and 120 unit hand as HibiscusView.
public static class DialArt {
    const int Size = 932; // Draw fine bevels at 2x the largest screen.
    static double Sat(double x) { return Math.Min(1, Math.Max(0, x)); }
    static int Channel(double x) { return (int)Math.Round(255 * Sat(x)); }
    static Color Steel(double brightness, double alpha) {
        return Color.FromArgb(Channel(alpha), Channel(brightness * .97),
            Channel(brightness * .985), Channel(brightness * 1.02));
    }

    // Render one well for all three fields, and a brighter turned steel hub.
    static void Metal(string path, bool hub) {
        int diameter = hub ? 26 : 84;
        int n = diameter * 4;
        using (var b = new Bitmap(n, n)) {
            for (int j = 0; j < n; ++j) for (int i = 0; i < n; ++i) {
                double x = (i + .5 - n / 2) / 4, y = (j + .5 - n / 2) / 4;
                double r = Math.Sqrt(x*x + y*y);
                double a = Math.Atan2(y, x) + 1.0;
                double light = -.5 * Math.Cos(a) + .5;
                double specular = Math.Pow(Math.Cos(a * 2), 8);
                double value;
                if (hub) {
                    if (r > 11) continue;
                    if (r > 10) value = .08;
                    else if (r > 8.5) value = .2 + .85 * light;
                    else if (r > 6) value = .35 + .38 * specular + .27 * Math.Cos(2*a);
                    else if (r > 5) value = .94 - .72 * light;
                    else value = .07;
                } else {
                    if (r > 41) continue;
                    if (r > 39.5) value = 1 - .52 * light;
                    else if (r > 38) value = .13 + .22 * light;
                    else if (r > 34) value = .65 - .28 * light;
                    else value = .956 + .028 * y / 34 - (.1 + .26 * light) * Math.Pow(r / 34, 8);
                }
                b.SetPixel(i, j, Steel(value, 1));
            }
            b.Save(path, ImageFormat.Png);
        }
    }

    // Feathered crystal glint, 48 minute hashes and twelve bevelled batons.
    // The four cardinal batons get their inlays from the runtime accent.
    static void Details(string dir) {
        using (var b = new Bitmap(Size, Size)) {
            for (int j = 0; j < Size; ++j) for (int i = 0; i < Size; ++i) {
                double x = (i + .5 - Size / 2) * 416 / Size;
                double y = (j + .5 - Size / 2) * 416 / Size;
                double r = Math.Sqrt(x*x + y*y);
                if (r > 208) continue;
                double d = .55*x + .835*y + 96;
                double gloss = (.075 * Math.Exp(-d*d / 800) + .038 * Math.Exp(-Math.Pow(d+44,2)/68)) * Sat((208-r)/30);
                Color pixel = Color.FromArgb(Channel(gloss), 226, 238, 255);
                if (r > 177) {
                    double step = Math.PI / 30;
                    double angle = Math.Atan2(x,-y);
                    int index = (int)Math.Round(angle / step);
                    double sin = Math.Sin(index * step), cos = Math.Cos(index * step);
                    double u = x*cos + y*sin, v = x*sin - y*cos;
                    if (index % 5 != 0) {
                        double opacity = Sat(1.16 - Math.Abs(u)) * Sat(3.2 - Math.Abs(v-197));
                        if (opacity > 0) pixel = Steel(x < 0 ? .98 : .03, opacity * .67);
                    } else {
                        double half = index % 15 == 0 ? 4.1 : 2.85;
                        double shadow = Math.Max(Math.Abs(u-1.6*cos-2*sin)-half, Math.Abs(v-192-1.6*sin+2*cos)-9);
                        double edge = Math.Min(half-Math.Abs(u), 9-Math.Abs(v-192));
                        if (shadow < 2) pixel = Steel(0, .54 * Sat((2-shadow)/3));
                        if (edge > -.5) {
                            double lit = (half-Math.Abs(u) < 9-Math.Abs(v-192)) ?
                                -Math.Sign(u)*(.6*cos+.8*sin) : Math.Sign(v-192)*(.8*cos-.6*sin);
                            double face = x < 0 ? .93 : .115;
                            double shade = edge < .4 ? .12 : (edge < 1.45 ? .55 + .45*lit : face);
                            pixel = Steel(shade, Sat(edge+.5));
                        }
                    }
                }
                if (pixel.A != 0) b.SetPixel(i,j,pixel);
            }
            // Compose all fixed details into one texture to stay within the
            // graphics resource pool on devices with a 2 MiB limit.
            using (var dial = new Bitmap(Path.Combine(dir,"EdgeShadow.png"))) {
                using (var g = Graphics.FromImage(dial)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.PixelOffsetMode = PixelOffsetMode.Half;
                    g.DrawImage(b,0,0,dial.Width,dial.Height);
                }
                dial.Save(Path.Combine(dir,"DialDetails.png"),ImageFormat.Png);
            }
        }
    }

    // Trace only bright petal boundaries. Skip the central stamens behind
    // the pivot and use a thin contour to limit always-on pixel coverage.
    static void Outline(string dir) {
        using (var mask = new Bitmap(Path.Combine(dir,"HibiscusFlowers.png")))
        using (var b = new Bitmap(mask.Width,mask.Height)) {
            for (int y=1; y<b.Height-1; y++) for (int x=1; x<b.Width-1; x++) {
                if (Math.Abs(y-b.Height/2)<25 || mask.GetPixel(x,y).A < 80) continue;
                if (mask.GetPixel(x-1,y).A < 80 || mask.GetPixel(x+1,y).A < 80 ||
                    mask.GetPixel(x,y-1).A < 80 || mask.GetPixel(x,y+1).A < 80)
                    b.SetPixel(x,y,Color.White);
            }
            b.Save(Path.Combine(dir,"FlowerOutline.png"),ImageFormat.Png);
        }
    }
    // Each hand is drawn at twice its design size. Rotate its soft shadow
    // separately so the light direction stays fixed as the hands move.
    static PointF[] Points(string path) {
        var pairs = Regex.Matches(path, @"(-?[\d.]+),(-?[\d.]+)");
        var points = new PointF[pairs.Count];
        for (int i=0;i<points.Length;i++) {
            var p = pairs[i].Groups;
            points[i] = new PointF(float.Parse(p[1].Value,CultureInfo.InvariantCulture),
                                   float.Parse(p[2].Value,CultureInfo.InvariantCulture));
        }
        return points;
    }
    static void Hand(string dir, string style, string outer, string inner, string core) {
        using (var b = new Bitmap(72, 376))
        using (var shadow = new Bitmap(b.Width,b.Height)) {
            using (var g = Graphics.FromImage(b))
            using (var steel = new LinearGradientBrush(new Point(-10,0), new Point(10,0),
                                                      Color.White,Color.Black)) {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.TranslateTransform(36,256);
                g.ScaleTransform(2,2);
                steel.InterpolationColors = new ColorBlend {
                    Colors = new [] {Color.Gray,Color.White,Color.White,Color.LightSteelBlue,Color.WhiteSmoke},
                    Positions = new [] {0f,.26f,.48f,.54f,1f}
                };
                g.FillPolygon(Brushes.Black,Points(outer));
                g.FillPolygon(steel,Points(inner));
                if (style == "Skeleton") {
                    using (var rim = new Pen(Color.Black,2)) g.DrawPolygon(rim,Points(core));
                    g.CompositingMode = CompositingMode.SourceCopy;
                    g.FillPolygon(Brushes.Transparent,Points(core));
                } else {
                    g.FillPolygon(Brushes.Black,Points(core));
                }
            }
            // Separable Gaussian convolution of the silhouette only.
            var temp = new double[b.Width,b.Height];
            double sum=0;
            var kernel = new double[21];
            for(int k=-10;k<=10;k++) sum += kernel[k+10] = Math.Exp(-k*k/27.0);
            for(int y=0;y<b.Height;y++) for(int x=0;x<b.Width;x++)
                for(int k=-10;k<=10;k++) if (x+k>=0 && x+k<b.Width)
                    temp[x,y] += b.GetPixel(x+k,y).A * kernel[k+10]/sum;
            for(int y=0;y<b.Height;y++) for(int x=0;x<b.Width;x++) {
                double alpha=0;
                for(int k=-10;k<=10;k++) if (y+k>=0 && y+k<b.Height)
                    alpha += temp[x,y+k] * kernel[k+10]/sum;
                shadow.SetPixel(x,y,Color.FromArgb((int)(alpha*.51),0,0,0));
            }
            b.Save(Path.Combine(dir,style+"Hand.png"),ImageFormat.Png);
            shadow.Save(Path.Combine(dir,style+"Shadow.png"),ImageFormat.Png);
        }
    }

    // Narrow shadow for the seconds needle at the 416 px reference size.
    static void NeedleShadow(string path) {
        using (var b = new Bitmap(12, 204)) {
            for (int y=0; y<b.Height; ++y) for (int x=0; x<b.Width; ++x) {
                double d = x + .5 - 6;
                double opacity = .28 * Math.Exp(-d*d/4) * Sat(Math.Min(y,203-y)/4.0);
                b.SetPixel(x,y,Steel(0, opacity));
            }
            b.Save(path,ImageFormat.Png);
        }
    }

    public static void Generate(string dir) {
        NeedleShadow(Path.Combine(dir,"NeedleShadow.png"));
        Details(dir);
        Metal(Path.Combine(dir,"MetricWell.png"),false);
        Metal(Path.Combine(dir,"CenterCap.png"),true);
        Outline(dir);
        var svg = File.ReadAllText(Path.Combine(dir,"garmin_lance_clock_hand.svg"));
        var paths = Regex.Matches(svg,"<path d=\"([^\"]+)\"");
        Hand(dir,"Classic",paths[0].Groups[1].Value,paths[1].Groups[1].Value,paths[2].Groups[1].Value);
        Hand(dir,"Skeleton",
            "0,-120 10,-94 7,-16 6,17 0,28 -6,17 -7,-16 -10,-94",
            "0,-116 8.5,-94 5.5,-16 4.5,17 0,25 -4.5,17 -5.5,-16 -8.5,-94",
            "0,-104 4.5,-91 2.5,-20 0,-12 -2.5,-20 -4.5,-91");
        Hand(dir,"Modern",
            "-5,-120 5,-120 7,-3 5,15 -5,15 -7,-3",
            "-3.6,-118 3.6,-118 5.5,-3 3.5,13 -3.5,13 -5.5,-3",
            "-2.4,-83 2.4,-83 3.6,11 -3.6,11");
    }
}
