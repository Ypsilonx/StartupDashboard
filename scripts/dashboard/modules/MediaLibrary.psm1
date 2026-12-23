Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing

$script:ImageExtensions = '.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp', '.heic', '.tif', '.tiff'
$script:VideoExtensions = '.mp4', '.mov', '.mkv', '.avi', '.wmv', '.webm', '.m4v'

# Náhledy dělá Windows (stejné jako v Průzkumníku), proto fungují i pro videa a HEIC.
# Typ zůstává v procesu i po novém importu modulu a podruhé přidat nejde.
if (-not ('StartupDashboard.ShellThumbnail' -as [type])) {
    Add-Type -Namespace StartupDashboard -Name ShellThumbnail -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)]
public struct NativeSize { public int Width; public int Height; }

[ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IShellItemImageFactory
{
    [PreserveSig]
    int GetImage(NativeSize size, int flags, out IntPtr bitmap);
}

[DllImport("shell32.dll", CharSet = CharSet.Unicode)]
public static extern int SHCreateItemFromParsingName(string path, IntPtr context, ref Guid interfaceId, out IShellItemImageFactory factory);

[DllImport("gdi32.dll")]
public static extern bool DeleteObject(IntPtr handle);

// Vrátí HBITMAP, nebo nulu. Volající ho musí uvolnit přes DeleteObject.
public static IntPtr GetBitmap(string path, int width, int height, int flags, out int result)
{
    Guid id = typeof(IShellItemImageFactory).GUID;
    IShellItemImageFactory factory;
    result = SHCreateItemFromParsingName(path, IntPtr.Zero, ref id, out factory);
    if (result != 0) { return IntPtr.Zero; }
    try
    {
        IntPtr bitmap;
        NativeSize size = new NativeSize { Width = width, Height = height };
        result = factory.GetImage(size, flags, out bitmap);
        return result == 0 ? bitmap : IntPtr.Zero;
    }
    finally { Marshal.ReleaseComObject(factory); }
}
'@
}

<#
.SYNOPSIS
Najde nejnovější fotky a videa ve složkách včetně podsložek. Soubory jen čte.

.PARAMETER Folders
Cesty ke složkám.

.PARAMETER Limit
Nejvyšší počet vrácených souborů.

.OUTPUTS
PSCustomObject: Files (Path, Name, Modified, IsVideo) od nejnovějších a Missing
(složky, které teď nejsou dostupné).
#>
function Get-MediaFiles {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Folders,

        [Parameter(Mandatory = $true)]
        [int]$Limit
    )

    $options = [System.IO.EnumerationOptions]::new()
    $options.IgnoreInaccessible = $true

    $extensions = [System.Collections.Generic.HashSet[string]]::new([string[]]($script:ImageExtensions + $script:VideoExtensions), [StringComparer]::OrdinalIgnoreCase)
    # Klíčem je cesta, aby se soubor neopakoval, když je vybraná složka i její podsložka.
    $found = @{}
    $missing = @()
    foreach ($folder in $Folders) {
        if (-not [System.IO.Directory]::Exists($folder)) {
            $missing += $folder
            continue
        }
        try {
            $pending = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
            $pending.Push([System.IO.DirectoryInfo]::new($folder))
            while ($pending.Count -gt 0) {
                foreach ($entry in $pending.Pop().EnumerateFileSystemInfos('*', $options)) {
                    if ($entry -is [System.IO.FileInfo]) {
                        if ($extensions.Contains($entry.Extension)) {
                            $found[$entry.FullName] = $entry
                        }
                    }
                    # Odkaz na nadřazenou složku by se procházel dokola. Složky OneDrive odkazy nejsou, LinkTarget nemají.
                    elseif (-not ($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -or $null -eq $entry.LinkTarget) {
                        $pending.Push($entry)
                    }
                }
            }
        }
        catch {
            # Disk odpojený během procházení nesmí zahodit výsledky z ostatních složek.
            $missing += $folder
        }
    }

    $files = @($found.Values | Sort-Object LastWriteTime -Descending | Select-Object -First $Limit | ForEach-Object {
        [PSCustomObject]@{
            Path = $_.FullName
            Name = $_.Name
            Modified = $_.LastWriteTime
            IsVideo = $_.Extension -in $script:VideoExtensions
        }
    })
    return [PSCustomObject]@{ Files = $files; Missing = $missing }
}

<#
.SYNOPSIS
Vrátí náhled fotky nebo videa z Windows. Soubor uložený jen v cloudu se kvůli náhledu nestáhne.

.PARAMETER Path
Cesta k souboru.

.PARAMETER Size
Největší rozměr náhledu, poměr stran zůstává.

.OUTPUTS
PSCustomObject: Image (System.Drawing.Bitmap, nebo $null; uvolňuje ji volající) a IsPending
($true = OneDrive náhled teprve chystá, za chvíli je potřeba požádat znovu).
#>
function Get-MediaThumbnail {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [System.Drawing.Size]$Size
    )

    # 0x8 = jen skutečný náhled, ne ikona typu souboru.
    $result = 0
    $image = $null
    $handle = [StartupDashboard.ShellThumbnail]::GetBitmap($Path, $Size.Width, $Size.Height, 0x8, [ref]$result)
    if ($handle -ne [IntPtr]::Zero) {
        try {
            $image = [System.Drawing.Image]::FromHbitmap($handle)
        }
        finally {
            [void][StartupDashboard.ShellThumbnail]::DeleteObject($handle)
        }
    }

    # 0x8004B205 = WTS_E_EXTRACTIONPENDING
    return [PSCustomObject]@{ Image = $image; IsPending = $result -eq 0x8004B205 }
}

Export-ModuleMember -Function Get-MediaFiles, Get-MediaThumbnail
