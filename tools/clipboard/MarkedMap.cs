using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace EncounterCoordinator.ClipboardTools
{
    internal static class MarkedMap
    {
        // Shared with MapCopy.lua. Positions are centers of the 12-unit squares.
        private static readonly int[] Centers = { 6, 22, 38, 682, 698, 714 };
        private static readonly Color T = Color.FromArgb(0x10, 0xda, 0xca);
        private static readonly Color G = Color.FromArgb(0xff, 0xad, 0x1a);
        private static readonly Color P = Color.FromArgb(0xae, 0x4f, 0xff);
        private static readonly Color[] Top = { T, G, P, P, T, G };
        private static readonly Color[] Bottom = { G, P, T, T, P, G };

        private static bool Mark(Bitmap screen, double x, double y, double scale, Color expected)
        {
            // Average the interior, leaving four logical units on each side for
            // pixel rounding, JPEG ringing and subsampled chroma at the edges.
            int red = 0, green = 0, blue = 0, squared = 0;
            for (int row = -2; row <= 2; row++)
            for (int col = -2; col <= 2; col++)
            {
                Color c = screen.GetPixel((int)(x + col * scale), (int)(y + row * scale));
                if (c.A < 240) return false;
                int dr = c.R - expected.R, dg = c.G - expected.G, db = c.B - expected.B;
                red += dr;
                green += dg;
                blue += db;
                squared += dr * dr + dg * dg + db * db;
            }
            // A clean, uniform square must match closely. Permit more error
            // only where compression introduced measurable local variation.
            double error = (red * red + green * green + blue * blue) / (25.0 * 25);
            double variance = Math.Max(0, squared / 25.0 - error);
            double tolerance = Math.Min(95, 45 + Math.Sqrt(variance));
            return error <= tolerance * tolerance;
        }

        private static bool Black(Bitmap screen, double x, double y)
        {
            Color c = screen.GetPixel((int)x, (int)y);
            // Low-quality JPEG can bleed a single chroma channel across a
            // dark block. Require low brightness as well as a channel cap.
            return c.A >= 240 && c.R < 128 && c.G < 128 && c.B < 128 &&
                2 * c.R + 3 * c.G + c.B <= 180;
        }

        private static bool Matte(Bitmap screen, double left, double top, double scale)
        {
            // Check both registration bands between the colored blocks.
            for (int x = 60; x <= 660; x += 12)
            {
                double px = left + x * scale;
                if (!Black(screen, px, top - 14 * scale) ||
                    !Black(screen, px, top + 454 * scale) ||
                    !Black(screen, px, top - 24 * scale) ||
                    !Black(screen, px, top + 464 * scale)) return false;
            }
            for (int y = 0; y <= 440; y += 10)
            {
                double py = top + y * scale;
                if (!Black(screen, left - 14 * scale, py) ||
                    !Black(screen, left + 734 * scale, py)) return false;
            }
            // Sample outward to the screen edges, including ultrawide gutters.
            int w = screen.Width, h = screen.Height;
            int step = Math.Max(1, (int)(12 * scale));
            for (int y = 0; y < h; y += step)
            for (int x = 0; x < left - 9 * scale; x += step)
                if (!Black(screen, x, y) || !Black(screen, w - 1 - x, y)) return false;
            for (int x = 0; x < w; x += step)
            for (int y = 0; y < top - 25 * scale; y += step)
                if (!Black(screen, x, y) || !Black(screen, x, h - 1 - y)) return false;
            return true;
        }

        internal static Bitmap TryCrop(Bitmap screen)
        {
            if (screen == null) return null;
            Bitmap result = null;
            try
            {
                int w = screen.Width, h = screen.Height;
                double scale = Math.Min(w / 784.0, h / 504.0);
                if (scale < 0.5) return null;
                double left = (w - 720 * scale) / 2;
                double top = (h - 440 * scale) / 2;
                for (int i = 0; i < Centers.Length; i++)
                {
                    double x = left + Centers[i] * scale;
                    if (!Mark(screen, x, top - 14 * scale, scale, Top[i]) ||
                        !Mark(screen, x, top + 454 * scale, scale, Bottom[i])) return null;
                }
                if (!Matte(screen, left, top, scale)) return null;

                int width = (int)Math.Round(720 * scale);
                int height = (int)Math.Round(440 * scale);
                var source = new Rectangle((int)Math.Round(left), (int)Math.Round(top), width, height);
                result = new Bitmap(width, height, PixelFormat.Format24bppRgb);
                using (Graphics g = Graphics.FromImage(result))
                {
                    g.InterpolationMode = InterpolationMode.NearestNeighbor;
                    g.PixelOffsetMode = PixelOffsetMode.Half;
                    g.DrawImage(screen, new Rectangle(0, 0, width, height), source, GraphicsUnit.Pixel);
                }
                return result;
            }
            catch (ArgumentException) { }
            catch (InvalidOperationException) { }
            catch (ExternalException) { }
            catch (OutOfMemoryException) { }
            if (result != null) result.Dispose();
            return null;
        }
    }
}
