using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace EncounterCoordinator.ClipboardTools
{
    internal static class Screenshot
    {
        // Includes DCI 8K, portrait displays, and a worst-case 32-bit RLE file.
        private const int MaxSide = 8192;
        private const int MaxPixels = 8192 * 4320;
        private const long MaxBytes = 192L * 1024 * 1024;
        private static readonly Regex Name = new Regex(
            @"\AWoWScrnShot_([0-9]{6}_[0-9]{6})(?:[-_][0-9]{1,4}| \([0-9]{1,4}\))?\.(?:jpe?g|png|tga)\z",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        internal static bool IsCandidate(string path)
        {
            if (String.IsNullOrEmpty(path)) return false;
            string file;
            try { file = Path.GetFileName(path); }
            catch (ArgumentException) { return false; }
            Match match = Name.Match(file);
            DateTime stamp;
            return match.Success && DateTime.TryParseExact(match.Groups[1].Value, "MMddyy_HHmmss",
                CultureInfo.InvariantCulture, DateTimeStyles.None, out stamp);
        }

        internal static Bitmap Load(string path)
        {
            if (!IsCandidate(path)) throw new InvalidDataException("Expected a WoW screenshot filename.");
            string file = Path.GetFullPath(path);
            if (file.Length < 3 || file[1] != ':' || file[2] != '\\' || file.IndexOf(':', 2) >= 0 ||
                new DriveInfo(file.Substring(0, 3)).DriveType == DriveType.Network)
                throw new InvalidDataException("Expected a local screenshot file.");
            if ((File.GetAttributes(file) & (FileAttributes.Directory | FileAttributes.ReparsePoint)) != 0)
                throw new InvalidDataException("Expected a regular screenshot file.");

            // Deny writers while sniffing headers and decoding the same file.
            // A screenshot still being saved will be retried by the caller.
            using (var reader = new BinaryReader(new FileStream(file, FileMode.Open, FileAccess.Read,
                FileShare.Read, 65536, FileOptions.SequentialScan)))
            {
                Stream stream = reader.BaseStream;
                if (stream.Length < 18 || stream.Length > MaxBytes)
                    throw new InvalidDataException("Invalid screenshot file size.");
                string extension = Path.GetExtension(file).ToLowerInvariant();
                try
                {
                    if (extension == ".tga") return ReadTga(reader);
                    Size size = extension == ".png" ? PngSize(reader) : JpegSize(reader);
                    return ReadRaster(stream, size);
                }
                catch (ArgumentException e) { throw InvalidImage(e); }
                catch (ExternalException e) { throw InvalidImage(e); }
                // GDI+ also reports some malformed image streams as out of memory.
                catch (OutOfMemoryException e) { throw InvalidImage(e); }
            }
        }

        private static Bitmap ReadRaster(Stream stream, Size size)
        {
            stream.Position = 0;
            using (Image source = Image.FromStream(stream, false, true))
            {
                if (source.Size != size) throw InvalidImage();
                // Retain no GDI+ dependency on the original stream.
                var copy = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppArgb);
                try
                {
                    using (Graphics g = Graphics.FromImage(copy))
                    {
                        g.CompositingMode = CompositingMode.SourceCopy;
                        g.DrawImageUnscaled(source, 0, 0);
                    }
                    return copy;
                }
                catch { copy.Dispose(); throw; }
            }
        }

        private static InvalidDataException InvalidImage(Exception inner = null)
        {
            return new InvalidDataException("The screenshot is incomplete or invalid.", inner);
        }

        private static Size CheckSize(int width, int height)
        {
            if (width <= 0 || height <= 0 || width > MaxSide || height > MaxSide || width * height > MaxPixels)
                throw new InvalidDataException("Unsupported screenshot dimensions.");
            return new Size(width, height);
        }

        private static int Big16(BinaryReader r)
        {
            return (r.ReadByte() << 8) | r.ReadByte();
        }

        private static int Big32(byte[] data, int i)
        {
            return (data[i] << 24) | (data[i + 1] << 16) | (data[i + 2] << 8) | data[i + 3];
        }

        // GDI+ accepts damaged PNG chunks on some client versions.
        private static readonly uint[] PngTable = MakePngTable();

        private static uint[] MakePngTable()
        {
            var table = new uint[256];
            for (uint n = 0; n < table.Length; n++)
            {
                uint value = n;
                for (int i = 0; i < 8; i++)
                    value = (value & 1) == 0 ? value >> 1 : (value >> 1) ^ 0xedb88320U;
                table[n] = value;
            }
            return table;
        }

        private static uint PngCrc(uint crc, byte[] data, int offset, int end)
        {
            for (int i = offset; i < end; i++)
                crc = (crc >> 8) ^ PngTable[(crc ^ data[i]) & 255];
            return crc;
        }

        // Check dimensions before GDI+ can allocate decoded pixels. Its codecs
        // may accept partial images, so require complete PNG chunks and JPEG EOI.
        private static Size PngSize(BinaryReader r)
        {
            const int IHDR = 0x49484452, IDAT = 0x49444154, IEND = 0x49454e44;
            Stream s = r.BaseStream;
            if (r.ReadUInt64() != 0x0a1a0a0d474e5089UL) throw InvalidImage();
            Size size = Size.Empty;
            var buffer = new byte[65536];
            bool pixels = false;
            while (s.Length - s.Position >= 12)
            {
                ReadBytes(r, buffer, 8);
                int length = Big32(buffer, 0), tag = Big32(buffer, 4);
                if (length < 0 || length > s.Length - s.Position - 4) throw InvalidImage();
                if (size.IsEmpty ? tag != IHDR || length != 13 : tag == IHDR) throw InvalidImage();
                uint crc = PngCrc(UInt32.MaxValue, buffer, 4, 8);
                for (int left = length; left > 0; )
                {
                    int take = Math.Min(left, buffer.Length);
                    ReadBytes(r, buffer, take);
                    crc = PngCrc(crc, buffer, 0, take);
                    left -= take;
                }
                if (unchecked((int)~crc) != ((Big16(r) << 16) | Big16(r))) throw InvalidImage();
                if (tag == IHDR) size = CheckSize(Big32(buffer, 0), Big32(buffer, 4));
                else if (tag == IDAT && length > 0) pixels = true;
                else if (tag == IEND)
                {
                    if (!pixels || length != 0 || s.Position != s.Length) throw InvalidImage();
                    return size;
                }
            }
            throw InvalidImage();
        }

        private static Size JpegSize(BinaryReader r)
        {
            Stream s = r.BaseStream;
            if (Big16(r) != 0xffd8) throw InvalidImage();
            s.Position = s.Length - 2;
            if (Big16(r) != 0xffd9) throw InvalidImage();
            s.Position = 2;
            Size size = Size.Empty;
            int channels = 0;
            while (s.Position < s.Length - 2)
            {
                if (r.ReadByte() != 0xff) throw InvalidImage();
                int marker;
                do { marker = r.ReadByte(); } while (marker == 0xff);
                if (marker < 0xc0 || (marker >= 0xd0 && marker <= 0xd9)) throw InvalidImage();
                int length = Big16(r);
                long end = s.Position + length - 2;
                if (length < 2 || end > s.Length - 2) throw InvalidImage();
                if (marker >= 0xc0 && marker <= 0xcf && marker != 0xc4 && marker != 0xcc)
                {
                    if (marker > 0xc2 || !size.IsEmpty || length < 11 || r.ReadByte() != 8) throw InvalidImage();
                    int height = Big16(r), width = Big16(r);
                    size = CheckSize(width, height);
                    channels = r.ReadByte();
                    if (channels < 1 || channels > 4 || length != 8 + 3 * channels) throw InvalidImage();
                }
                if (marker == 0xda) // Start of scan
                {
                    int components = r.ReadByte();
                    if (components < 1 || components > channels || length != 6 + 2 * components || end >= s.Length - 2)
                        throw InvalidImage();
                    return size;
                }
                s.Position = end;
            }
            throw InvalidImage();
        }

        // A TGA 2.0 footer and its optional metadata cannot fill missing pixels.
        private static long PixelEnd(BinaryReader r)
        {
            Stream s = r.BaseStream;
            if (s.Length < 44) return s.Length;
            s.Position = s.Length - 26;
            uint extension = r.ReadUInt32(), developer = r.ReadUInt32();
            if (Encoding.ASCII.GetString(r.ReadBytes(18)) != "TRUEVISION-XFILE.\0") return s.Length;
            long end = s.Length - 26;
            if (extension > end || developer > end) throw InvalidImage();
            if (extension != 0) end = Math.Min(end, extension);
            if (developer != 0) end = Math.Min(end, developer);
            return end;
        }

        private static Bitmap ReadTga(BinaryReader r)
        {
            Stream s = r.BaseStream;
            int start = 18 + r.ReadByte();
            if (r.ReadByte() != 0) throw InvalidImage(); // No color map.
            int type = r.ReadByte();
            s.Position = 12;
            Size size = CheckSize(r.ReadUInt16(), r.ReadUInt16());
            int depth = r.ReadByte(), flags = r.ReadByte();
            bool alpha = depth == 32 && (flags & 15) == 8;
            if ((type != 2 && type != 10) || (depth != 24 && depth != 32) ||
                (flags & 0xc0) != 0 || ((flags & 15) != 0 && !alpha)) throw InvalidImage();
            int bytes = depth / 8, pixels = size.Width * size.Height;
            long end = PixelEnd(r), available = end - start;
            if (type == 2 ? available != pixels * bytes :
                available < ((pixels + 127) / 128) * (bytes + 1) || available > pixels * (bytes + 1))
                throw InvalidImage();
            s.Position = start;
            var image = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppArgb);
            try
            {
                BitmapData bits = image.LockBits(new Rectangle(Point.Empty, size), ImageLockMode.WriteOnly,
                    PixelFormat.Format32bppArgb);
                try { ReadRows(r, bits, bytes, type == 10, alpha, flags); }
                finally { image.UnlockBits(bits); }
                if (s.Position != end) throw InvalidImage();
                return image;
            }
            catch { image.Dispose(); throw; }
        }

        private static void ReadRows(BinaryReader r, BitmapData bits, int bytes, bool rle, bool alpha, int flags)
        {
            int width = bits.Width, height = bits.Height;
            bool right = (flags & 16) != 0, top = (flags & 32) != 0;
            var data = new byte[width * bytes];
            var row = new int[width];
            int left = 0;
            bool repeat = false;
            for (int y = 0; y < height; y++)
            {
                for (int x = 0; x < width; )
                {
                    // Packet state survives scan lines, including long solid runs.
                    if (left == 0)
                    {
                        left = width;
                        if (rle)
                        {
                            int packet = r.ReadByte();
                            repeat = (packet & 128) != 0;
                            left = (packet & 127) + 1;
                            if (left > (height - y) * width - x) throw InvalidImage();
                        }
                        if (repeat) ReadBytes(r, data, bytes);
                    }
                    int count = Math.Min(left, width - x);
                    if (!repeat) ReadBytes(r, data, count * bytes);
                    for (int i = 0; i < count; i++, x++)
                    {
                        int p = repeat ? 0 : i * bytes;
                        row[right ? width - x - 1 : x] = ((alpha ? data[p + 3] : 255) << 24) |
                            (data[p + 2] << 16) | (data[p + 1] << 8) | data[p];
                    }
                    left -= count;
                }
                int target = top ? y : height - y - 1;
                Marshal.Copy(row, 0, IntPtr.Add(bits.Scan0, target * bits.Stride), width);
            }
        }

        private static void ReadBytes(BinaryReader r, byte[] data, int count)
        {
            for (int offset = 0; offset < count; )
            {
                int n = r.Read(data, offset, count - offset);
                if (n == 0) throw new EndOfStreamException();
                offset += n;
            }
        }
    }
}
