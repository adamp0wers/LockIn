using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Threading;
using System.Windows.Forms;

namespace EncounterCoordinator.ClipboardTools
{
    // Watch only new WoW screenshots. Never scan the screenshot history,
    // delete the source, or put an unmarked image on the clipboard.
    internal sealed class MapWatcher : IDisposable
    {
        readonly FileSystemWatcher watcher;
        readonly string folder;
        readonly Action<Bitmap> deliver;
        readonly Action<string> report;
        readonly object gate = new object();
        readonly Queue<string> files = new Queue<string>();
        readonly HashSet<string> queued = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        bool busy;
        volatile bool stopped;
        readonly DateTime started = DateTime.UtcNow;

        internal static string Folder(string input)
        {
            if (String.IsNullOrWhiteSpace(input) || input.StartsWith(@"\\",StringComparison.Ordinal)
                || input.StartsWith("//",StringComparison.Ordinal)) return null;
            string local = Path.GetFullPath(input).TrimEnd(Path.DirectorySeparatorChar);
            if (local.Length < 3 || local[1] != ':') return null;
            DriveType type = new DriveInfo(Path.GetPathRoot(local)).DriveType;
            if (type != DriveType.Fixed && type != DriveType.Removable) return null;
            if (!String.Equals(Path.GetFileName(local),"Screenshots",StringComparison.OrdinalIgnoreCase))
                local = Path.Combine(local, "Screenshots");
            DirectoryInfo dir = new DirectoryInfo(local);
            if (!dir.Exists) return null;
            // Reject junctions and symbolic links in the selected path.
            for (DirectoryInfo d=dir; d!=null; d=d.Parent)
                if ((d.Attributes & FileAttributes.ReparsePoint) != 0) return null;
            return dir.FullName;
        }

        internal MapWatcher(string root, Action<Bitmap> callback, Action<string> failure)
        {
            folder = Folder(root);
            if (folder == null) throw new DirectoryNotFoundException("Choose a local WoW Screenshots folder.");
            deliver=callback;
            report=failure;
            watcher=new FileSystemWatcher(folder);
            watcher.IncludeSubdirectories=false;
            watcher.NotifyFilter=NotifyFilters.FileName;
            watcher.Created += Found;
            watcher.Renamed += Found;
            watcher.Error += delegate { if (!stopped) report("Folder unavailable. Reconnect to resume."); };
            try { watcher.EnableRaisingEvents=true; }
            catch { watcher.Dispose(); throw; }
        }

        void Found(object sender, FileSystemEventArgs e)
        {
            string file=e.FullPath;
            if (stopped || !Screenshot.IsCandidate(file)
                || !String.Equals(Path.GetDirectoryName(file),folder,StringComparison.OrdinalIgnoreCase)) return;
            lock(gate)
            {
                if (stopped || queued.Count>=10 || !queued.Add(file)) return;
                files.Enqueue(file);
                if (busy) return;
                busy=true;
                ThreadPool.QueueUserWorkItem(Drain);
            }
        }

        void Drain(object unused)
        {
            while(!stopped)
            {
                string file;
                lock(gate)
                {
                    if (files.Count==0) { busy=false; return; }
                    file=files.Dequeue();
                }
                try
                {
                    using (Bitmap crop=ReadWhenReady(file))
                        if (crop!=null && !stopped) deliver(crop);
                }
                catch (Exception) { if (!stopped) report("Copy failed. Click Copy map again."); }
                finally { lock(gate) queued.Remove(file); }
            }
        }

        Bitmap ReadWhenReady(string file)
        {
            // The creation event can precede the game's final write.
            long previous=-1;
            for (int i=0; i<24 && !stopped; i++)
            {
                Thread.Sleep(i<4 ? 55 : 125);
                try
                {
                    var item = new FileInfo(file);
                    if (!item.Exists || item.Length==0) continue;
                    if ((item.Attributes & (FileAttributes.Directory|FileAttributes.ReparsePoint))!=0 ||
                        item.LastWriteTimeUtc<started.AddSeconds(-2)) return null;
                    if (item.Length!=previous) { previous=item.Length; continue; }
                    // Refuse concurrent writers, including writers that
                    // share their partial JPEG with readers.
                    using (var hold=File.Open(file,FileMode.Open,FileAccess.Read,FileShare.Read))
                    using (Bitmap image=Screenshot.Load(file))
                        return MarkedMap.TryCrop(image);
                }
                catch (InvalidDataException) { }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { return null; }
                catch (ArgumentException) { return null; }
            }
            return null;
        }

        public void Dispose()
        {
            stopped=true;
            watcher.Dispose();
            lock(gate) { files.Clear(); queued.Clear(); }
        }
    }

    internal static class MapClipboard
    {
        // Set both formats synchronously. Copy=true persists the data even
        // after the helper closes. Only a validated crop reaches this method.
        internal static void Send(Bitmap crop, Action<IDataObject> sink)
        {
            using (var png=new MemoryStream())
            {
                crop.Save(png, ImageFormat.Png);
                png.Position=0;
                var data=new DataObject();
                data.SetData(DataFormats.Bitmap,true,crop);
                data.SetData("PNG",false,png);
                sink(data);
            }
        }

        internal static void Copy(Bitmap crop)
        {
            Send(crop,delegate(IDataObject data) { Clipboard.SetDataObject(data,true,6,70); });
        }
    }
}
