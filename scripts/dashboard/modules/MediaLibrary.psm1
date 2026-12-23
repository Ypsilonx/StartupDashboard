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
public static IntPtr GetBitmap(string path, int width, int height, int flags)
{
    Guid id = typeof(IShellItemImageFactory).GUID;
    IShellItemImageFactory factory;
    if (SHCreateItemFromParsingName(path, IntPtr.Zero, ref id, out factory) != 0) { return IntPtr.Zero; }
    try
    {
        IntPtr bitmap;
        NativeSize size = new NativeSize { Width = width, Height = height };
        return factory.GetImage(size, flags, out bitmap) == 0 ? bitmap : IntPtr.Zero;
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
PSCustomObject: Files (Path, Name, Modified, IsVideo, IsCloudOnly) od nejnovějších a Missing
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
    $options.RecurseSubdirectories = $true
    $options.IgnoreInaccessible = $true
    # Omezení hloubky chrání před odkazem na nadřazenou složku.
    $options.MaxRecursionDepth = 12

    $extensions = [System.Collections.Generic.HashSet[string]]::new([string[]]($script:ImageExtensions + $script:VideoExtensions), [StringComparer]::OrdinalIgnoreCase)
    # Klíčem je cesta, aby se soubor neopakoval, když je vybraná složka i její podsložka.
    $found = @{}
    $missing = @()
    foreach ($folder in $Folders) {
        if (-not [System.IO.Directory]::Exists($folder)) {
            $missing += $folder
            continue
        }
        foreach ($file in [System.IO.DirectoryInfo]::new($folder).EnumerateFiles('*', $options)) {
            if ($extensions.Contains($file.Extension)) {
                $found[$file.FullName] = $file
            }
        }
    }

    # Příznaky Offline, RecallOnOpen a RecallOnDataAccess = obsah je jen v cloudu (OneDrive).
    $cloudMask = 0x1000 -bor 0x40000 -bor 0x400000
    $files = @($found.Values | Sort-Object LastWriteTime -Descending | Select-Object -First $Limit | ForEach-Object {
        [PSCustomObject]@{
            Path = $_.FullName
            Name = $_.Name
            Modified = $_.LastWriteTime
            IsVideo = $_.Extension -in $script:VideoExtensions
            IsCloudOnly = ([int]$_.Attributes -band $cloudMask) -ne 0
        }
    })
    return [PSCustomObject]@{ Files = $files; Missing = $missing }
}

<#
.SYNOPSIS
Vrátí náhled fotky nebo videa z Windows.

.PARAMETER Path
Cesta k souboru.

.PARAMETER Size
Největší rozměr náhledu, poměr stran zůstává.

.PARAMETER CacheOnly
Použije jen náhled, který už Windows má. Nutné u souborů uložených jen v cloudu, jinak by se stáhly.

.OUTPUTS
System.Drawing.Bitmap, nebo $null. Uvolňuje ho volající.
#>
function Get-MediaThumbnail {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [System.Drawing.Size]$Size,

        [Parameter()]
        [switch]$CacheOnly
    )

    # 0x8 = jen skutečný náhled, ne ikona typu souboru; 0x10 = jen z mezipaměti Windows.
    $flags = if ($CacheOnly) { 0x18 } else { 0x8 }
    $handle = [StartupDashboard.ShellThumbnail]::GetBitmap($Path, $Size.Width, $Size.Height, $flags)
    if ($handle -eq [IntPtr]::Zero) {
        return $null
    }
    try {
        return [System.Drawing.Image]::FromHbitmap($handle)
    }
    finally {
        [void][StartupDashboard.ShellThumbnail]::DeleteObject($handle)
    }
}

Export-ModuleMember -Function Get-MediaFiles, Get-MediaThumbnail
