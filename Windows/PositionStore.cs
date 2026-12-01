using System;
using System.Globalization;
using System.IO;
using System.Security;
using Microsoft.Win32;

namespace Nook
{
    sealed class PetPositionStore
    {
        private const string Key = @"Software\Nook";
        private readonly bool persistent;
        private CGPoint? position;
        internal bool isPaused { get; private set; }

        internal PetPositionStore(bool persistent = true)
        {
            this.persistent = persistent;
            if (!persistent) return;
            try
            {
                using (var key = Registry.CurrentUser.OpenSubKey(Key))
                {
                    if (key == null) return;
                    isPaused = Equals(key.GetValue("Paused"), 1);
                    var raw = key.GetValue("WindowOrigin") as string;
                    if (raw == null) return;
                    var parts = raw.Split(',');
                    double x, y;
                    if (parts.Length == 2 && double.TryParse(parts[0], NumberStyles.Float, CultureInfo.InvariantCulture, out x) &&
                        double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out y) &&
                        Geometry.isFinite(x) && Geometry.isFinite(y))
                        position = new CGPoint(x, y);
                }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            catch (SecurityException) { }
        }

        internal void save(CGPoint origin, bool paused)
        {
            if (!Geometry.isFinite(origin.x) || !Geometry.isFinite(origin.y)) return;
            position = origin;
            isPaused = paused;
            if (!persistent) return;
            try
            {
                using (var key = Registry.CurrentUser.CreateSubKey(Key))
                {
                    if (key == null) return;
                    key.SetValue("WindowOrigin", string.Format(CultureInfo.InvariantCulture, "{0:R},{1:R}", origin.x, origin.y));
                    key.SetValue("Paused", paused ? 1 : 0, RegistryValueKind.DWord);
                }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            catch (SecurityException) { }
        }

        internal CGPoint? restoredOrigin(CGRect[] frames, CGSize windowSize, CGRect visibleContent)
        {
            if (!position.HasValue) return null;
            var rect = new CGRect(position.Value, windowSize);
            var largest = 0.0;
            CGPoint? restored = null;
            foreach (var frame in frames)
            {
                var overlap = frame.intersection(rect);
                var area = overlap.isNull ? 0 : overlap.width * overlap.height;
                if (area <= largest) continue;
                largest = area;
                restored = new PetScreenBounds(frame, windowSize, visibleContent).clamped(position.Value);
            }
            return restored;
        }
    }
}
