using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace EncounterCoordinator.ClipboardTools
{
    // Exercise the real watcher and encoders with temporary screenshots and
    // an in-process sink. No system clipboard reads or writes.
    internal static class ClipboardTests
    {
        static void Check(bool ok, string message)
        {
            if (!ok) throw new InvalidOperationException(message);
        }

        static Bitmap Screen(int w, int h, int missing = -1)
        {
            var screen = new Bitmap(w, h);
            double s = Math.Min(w / 784.0, h / 504.0);
            double x = w / 2.0 - 360 * s, y = h / 2.0 - 220 * s;
            int left = (int)Math.Round(x), top = (int)Math.Round(y);
            int width = (int)Math.Round(720 * s), height = (int)Math.Round(440 * s);
            int[] offsets = { 0, 16, 32, 676, 692, 708 };
            using (Graphics g = Graphics.FromImage(screen))
            {
                g.Clear(Color.Black);
                g.FillRectangle(Brushes.SteelBlue, left, top, width, height);
                for (int i = 0; i < 12; i++)
                {
                    if (i == missing) continue;
                    char id = (i < 6 ? "TGPPTG" : "GPTTPG")[i % 6];
                    int rgb = id == 'T' ? 0x10daca : id == 'G' ? 0xffad1a : 0xae4fff;
                    using (var brush = new SolidBrush(Color.FromArgb(255, Color.FromArgb(rgb))))
                        g.FillRectangle(brush, (float)(x + offsets[i % 6] * s),
                            (float)(y + (i < 6 ? -20 : 448) * s), (float)(12 * s), (float)(12 * s));
                }
            }
            screen.SetPixel(left, top, Color.White);
            screen.SetPixel(left + width - 1, top + height - 1, Color.Orange);
            return screen;
        }

        static void CheckCrop(Bitmap crop, Size size, bool exact)
        {
            Check(crop != null && crop.Size == size, "Missing or incorrectly sized crop, expected " + size);
            Check(crop.PixelFormat == PixelFormat.Format24bppRgb, "Expected opaque RGB crop");
            if (exact)
            {
                Check(crop.GetPixel(0, 0).ToArgb() == Color.White.ToArgb(), "Wrong first pixel");
                Check(crop.GetPixel(size.Width - 1, size.Height - 1).ToArgb() == Color.Orange.ToArgb(),
                    "Wrong last pixel");
                Check(crop.GetPixel(size.Width / 2, size.Height / 2).ToArgb() == Color.SteelBlue.ToArgb(),
                    "Wrong map center");
            }
        }

        static void CheckSink(Bitmap crop)
        {
            int calls = 0;
            MapClipboard.Send(crop, delegate(IDataObject data)
            {
                calls++;
                Check(data.GetFormats(false).Length == 2 && !data.GetDataPresent(DataFormats.FileDrop),
                    "Unexpected data accompanying map");
                var bitmap = data.GetData(DataFormats.Bitmap, false) as Bitmap;
                var stream = data.GetData("PNG", false) as MemoryStream;
                Check(bitmap != null && bitmap.Size == crop.Size, "Expected cropped bitmap");
                Check(stream != null && stream.Position == 0, "Expected readable PNG");
                using (var png = new Bitmap(stream))
                {
                    Check(png.RawFormat.Guid == ImageFormat.Png.Guid && png.Size == crop.Size,
                        "PNG must contain only the map");
                    foreach (Point p in new[] { Point.Empty, new Point(crop.Width / 2, crop.Height / 2),
                        new Point(crop.Width - 1, crop.Height - 1) })
                    {
                        int expected = crop.GetPixel(p.X, p.Y).ToArgb();
                        Check(bitmap.GetPixel(p.X, p.Y).ToArgb() == expected &&
                            png.GetPixel(p.X, p.Y).ToArgb() == expected, "Map changed during encoding");
                    }
                }
            });
            Check(calls == 1, "Expected one delivery to the mock sink");
        }

        static void Registration()
        {
            for (int missing = 0; missing < 12; missing++)
            using (var screen = Screen(784, 504, missing))
            using (var crop = MarkedMap.TryCrop(screen))
                Check(crop == null, "Accepted missing mark " + missing);
            using (var screen = Screen(784, 504))
            {
                using (Graphics g = Graphics.FromImage(screen))
                using (var gold = new SolidBrush(Color.FromArgb(255, 173, 26)))
                    g.FillRectangle(gold, 32, 12, 12, 12);
                using (var crop = MarkedMap.TryCrop(screen))
                    Check(crop == null, "Accepted wrong marker color");
            }
            using (var screen = Screen(784, 504))
            {
                using (Graphics g = Graphics.FromImage(screen))
                    g.FillRectangle(Brushes.White, 0, 0, 30, 504);
                using (var crop = MarkedMap.TryCrop(screen))
                    Check(crop == null, "Accepted non-black gutter");
            }
            using (var screen = Screen(1600, 504))
            {
                using (var crop = MarkedMap.TryCrop(screen))
                    CheckCrop(crop, new Size(720, 440), true);
                using (Graphics g = Graphics.FromImage(screen))
                    g.FillRectangle(Brushes.White, 720, 10, 160, 16);
                using (var crop = MarkedMap.TryCrop(screen))
                    Check(crop == null, "Accepted content between the marks");
            }
        }

        static void WriteTga(Bitmap image, string path)
        {
            // Uncompressed 24-bit, bottom row first. Skip any scanline padding.
            using (var output = new BinaryWriter(File.Create(path)))
            {
                output.Write(new byte[] { 0, 0, 2 });
                output.Write(new byte[9]);
                output.Write((ushort)image.Width);
                output.Write((ushort)image.Height);
                output.Write((byte)24);
                output.Write((byte)0);
                byte[] row = new byte[image.Width * 3];
                BitmapData bits = image.LockBits(new Rectangle(Point.Empty, image.Size),
                    ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
                try
                {
                    for (int y = image.Height - 1; y >= 0; y--)
                    {
                        Marshal.Copy(IntPtr.Add(bits.Scan0, y * bits.Stride), row, 0, row.Length);
                        output.Write(row);
                    }
                }
                finally { image.UnlockBits(bits); }
            }
        }

        static void Decoders(string root)
        {
            Check(Screenshot.IsCandidate("WoWScrnShot_122826_091521 (2).JPG") &&
                !Screenshot.IsCandidate("WoWScrnShot_122826_256070.png") &&
                !Screenshot.IsCandidate("WoWScrnShot_122826_091521.jpg.exe"), "Filename validation");
            string jpg = Path.Combine(root, "WoWScrnShot_122826_091521.jpg");
            string tga = Path.ChangeExtension(jpg, ".tga");
            using (var screen = Screen(854, 480))
            using (var options = new EncoderParameters(1))
            {
                options.Param[0] = new EncoderParameter(Encoder.Quality, 15L);
                screen.Save(jpg, Array.Find(ImageCodecInfo.GetImageEncoders(),
                    codec => codec.MimeType == "image/jpeg"), options);
                WriteTga(screen, tga);
            }
            foreach (string path in new[] { jpg, tga })
            {
                Bitmap crop;
                using (Bitmap image = Screenshot.Load(path)) crop = MarkedMap.TryCrop(image);
                using (crop) CheckCrop(crop, new Size(686, 419), path == tga);
                using (FileStream file = File.OpenWrite(path)) file.SetLength(file.Length - 1);
                try
                {
                    using (Screenshot.Load(path)) throw new InvalidOperationException("Accepted truncated image");
                }
                catch (InvalidDataException) { }
            }
        }

        static void Watch(string root, string folder)
        {
            string old = Path.Combine(folder, "WoWScrnShot_122826_091522.png");
            string ordinary = Path.Combine(folder, "WoWScrnShot_122826_091523.png");
            string fresh = Path.Combine(folder, "WoWScrnShot_122826_091524.png");
            // Even a fully marked file created just before launch must be ignored.
            using (var image = Screen(854, 480)) image.Save(old, ImageFormat.Png);
            Check(MapWatcher.Folder(root) == folder && MapWatcher.Folder(folder) == folder,
                "WoW folder selection");

            int deliveries = 0;
            string error = null;
            Bitmap received = null;
            try
            {
                using (var signal = new AutoResetEvent(false))
                using (new MapWatcher(root, delegate(Bitmap crop)
                {
                    if (Interlocked.Increment(ref deliveries) == 1) received = (Bitmap)crop.Clone();
                    signal.Set();
                }, delegate(string failure) { error = failure; signal.Set(); }))
                {
                    using (var image = new Bitmap(784, 504))
                    {
                        using (Graphics g = Graphics.FromImage(image)) g.Clear(Color.SlateGray);
                        image.Save(ordinary, ImageFormat.Png);
                    }
                    using (var image = Screen(784, 504))
                    {
                        image.Save(Path.Combine(folder, "Unrelated.png"), ImageFormat.Png);
                        using (var writer = File.Open(fresh, FileMode.CreateNew, FileAccess.Write, FileShare.Read))
                        {
                            image.Save(writer, ImageFormat.Png);
                            writer.Flush();
                            Check(!signal.WaitOne(500), error ?? "Unexpected delivery before writer closed");
                        }
                    }
                    Check(signal.WaitOne(7000), "No retry after writer closed");
                    Check(error == null, error);
                    Check(!signal.WaitOne(300) && deliveries == 1, "Only the new marked shot should arrive");
                }
                CheckCrop(received, new Size(720, 440), true);
                CheckSink(received);
                Check(File.Exists(old) && File.Exists(ordinary) && File.Exists(fresh), "Source image deleted");
            }
            finally { if (received != null) received.Dispose(); }
        }

        [STAThread]
        public static int Main(string[] args)
        {
            string root = Path.Combine(Path.GetTempPath(), "EC-ClipboardTests-" + Guid.NewGuid().ToString("N"));
            string folder = Path.Combine(root, "Screenshots");
            try
            {
                Directory.CreateDirectory(folder);
                Registration();
                Decoders(root);
                Watch(root, folder);
                if (args.Length > 0)
                {
                    using (var screen = new Bitmap(args[0]))
                    using (var crop = MarkedMap.TryCrop(screen))
                    {
                        Check(screen.Size == new Size(1920, 1080), "Expected native 1920 x 1080 fixture");
                        CheckCrop(crop, new Size(1543, 943), false);
                        CheckSink(crop);
                        if (args.Length > 1) crop.Save(args[1], ImageFormat.Png);
                    }
                }
                Console.WriteLine("Clipboard checks passed with a mock sink" +
                    (args.Length > 0 ? " and native renderer fixture." : "."));
                return 0;
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine(ex);
                return 1;
            }
            finally
            {
                foreach (string dir in new[] { folder, root })
                {
                    if (!Directory.Exists(dir)) continue;
                    foreach (string file in Directory.GetFiles(dir)) File.Delete(file);
                    Directory.Delete(dir);
                }
            }
        }
    }
}
