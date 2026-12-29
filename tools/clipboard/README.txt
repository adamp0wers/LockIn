Encounter Coordinator
Map Clipboard for Windows

Setup

1. Extract this folder and open MapClipboard.exe. This helper runs outside
   WoW. Only the person copying maps needs it.
2. Click Choose folder and select the local Screenshots folder for your
   Forever client, normally _forever_\Screenshots. You can also select
   the game folder that contains Screenshots. If it does not exist, take
   one screenshot in WoW and reopen the folder picker.
3. Check that the helper says Watching. Minimize it to the tray.

Copy a map

Open /ec. Click the clipboard icon just left of Save layout on a boss map.
Group leaders and solo authors have this control. The game briefly displays
a clean map with the boss name and phase, then saves a WoW screenshot.

Wait for "Map copied" from the Windows helper or check Last copy in its
window. Press Ctrl+V in Discord, review the image and send it yourself.
If copying failed, the clipboard may still contain your previous item.

Privacy and controls

Only new WoW screenshot files in the selected folder are checked, locally.
The helper checks for all twelve colored marks and a black surround. Only
the map between the marks goes on your clipboard. As with any screenshot,
check that another addon has not covered part of the map before sharing.

The game keeps the original file in Screenshots. The helper never deletes
screenshots or uploads images. It never sends messages. The only setting
saved is the chosen folder in
%LOCALAPPDATA%\EncounterCoordinator\map-folder.txt.

Click Pause to ignore new screenshots. Close the window or choose Exit
from the tray to quit. The helper does not launch at startup. Reopen it
when needed. It remembers the last folder you picked.

If the copy does not arrive

Check the selected game folder, confirm Watching and try again after combat.
JPEG, PNG and true-color TGA are supported. Very low JPEG quality, unusual
screen scaling or other overlays can make identification fail. In that
case use Win+Shift+S to snip the map. Windows may suppress notifications
during games, so check the Last copy timestamp.

Build from source

The source folder includes the C# files and icon. From PowerShell in that
folder on Windows with .NET Framework 4.8, use

& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /target:winexe /optimize+ /out:MapClipboard.exe /win32icon:StarGuide.ico /r:System.Drawing.dll /r:System.Windows.Forms.dll *.cs
