// "Démarrer sur Ubuntu": restarts the PC straight onto Lila's key.
// Every PC names its USB boot entry differently ("EFI USB Device", "USB HDD", "UEFI: SanDisk"…), so instead
// of Windows' "Use a device" menu, the program adds its own UEFI boot entry pointing at the key's boot
// partition, makes it the next boot (BootNext: one time only) and restarts. Writing firmware variables
// needs administrator rights (UAC). If anything fails, it falls back to the "Use a device" menu.
// To know whether a direct start worked, it leaves a mark on the key that Ubuntu erases when it starts:
// a mark still there next time means the PC went back to Windows, and that PC then uses the menu.
// Built with the .NET Framework compiler shipped with Windows (C# 5):
//   csc /codepage:65001 /target:winexe /win32icon:ubuntu-rond.ico /reference:System.Windows.Forms.dll DemarrerUbuntu.cs
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

[assembly: AssemblyTitle("Démarrer sur Ubuntu")]
[assembly: AssemblyProduct("Clé de Lila")]
[assembly: AssemblyDescription("Redémarre le PC directement sur la clé Ubuntu")]

static class DemarrerUbuntu
{
    const string Title = "Démarrer sur Ubuntu";
    const string EntryName = "Ubuntu (USB Lila)";
    const string EfiGlobal = "{8BE4DF61-93CA-11D2-AA0D-00E098032B8C}";
    const string ImageSecurityDb = "{D719B2CB-3D3A-4596-A3BC-DAD00E67656F}";
    // exit codes of the elevated part
    const int Ready = 0, Failed = 1, Blocked = 2, PreviousFailed = 3;

    [STAThread]
    static int Main(string[] args)
    {
        Application.EnableVisualStyles();
        if (args.Length > 0 && args[0] == "/firmware")
            return PrepareFirmware(args);
        if (IsArmPc())
        {
            MessageBox.Show(
                "Ce PC a un processeur ARM (comme les PC « Copilot+ » à puce Snapdragon) : l'Ubuntu de cette clé " +
                "est fait pour les processeurs Intel et AMD, il ne peut pas démarrer dessus.\n\n" +
                "Tu peux quand même utiliser le lecteur LILA pour tes fichiers.",
                Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
            return 0;
        }

        string state = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Cle de Lila");
        string menuFlag = Path.Combine(state, "echec-demarrage-direct");
        // files of earlier versions, which could wrongly decide that the direct start had failed on this PC
        // (v1: a timer; v3: a mark left on the key by another PC)
        foreach (var old in new[] { "menu", "essai", "demarrage-direct-impossible" })
        {
            try { File.Delete(Path.Combine(state, old)); }
            catch (Exception) { }
        }
        if (File.Exists(menuFlag))
        {
            RestartToMenu("");
            return 0;
        }

        var answer = MessageBox.Show(
            "Ton PC va redémarrer directement sur Ubuntu.\n\n" +
            "Windows va d'abord te demander une autorisation : clique sur « Oui ».\n\n" +
            "Pense à enregistrer ton travail ouvert avant de cliquer sur OK.",
            Title, MessageBoxButtons.OKCancel, MessageBoxIcon.Information);
        if (answer != DialogResult.OK)
            return 0;

        int code = Failed;
        try
        {
            var p = Process.Start(new ProcessStartInfo(Application.ExecutablePath, "/firmware") { Verb = "runas" });
            p.WaitForExit();
            code = p.ExitCode;
        }
        catch (Win32Exception e)
        {
            if (e.NativeErrorCode == 1223)  // "Non" in the UAC prompt
            {
                if (MessageBox.Show("Sans ton autorisation, le PC ne peut pas démarrer directement sur la clé.\n\n" +
                                    "On passe par le menu de démarrage de Windows à la place ?",
                                    Title, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
                    RestartToMenu("");
                return 0;
            }
        }
        catch (Exception) { }

        if (code == Blocked)  // the elevated part already explained what to change in the BIOS
            return 0;
        if (code == PreviousFailed)
        {
            try
            {
                Directory.CreateDirectory(state);
                File.WriteAllText(menuFlag, "Le démarrage direct n'a pas marché sur ce PC : il est revenu sur Windows.");
            }
            catch (Exception) { }
            RestartToMenu("La dernière fois, ce PC est revenu sur Windows au lieu de démarrer sur la clé. " +
                          "Sur ce PC, on passe donc par le menu de Windows.\n\n");
            return 0;
        }
        if (code != Ready)
        {
            RestartToMenu("Le démarrage direct n'a pas marché sur ce PC : on passe par le menu de Windows.\n\n");
            return 0;
        }
        if (!Run("shutdown.exe", "/r /t 0"))
            MessageBox.Show("Redémarre le PC : il démarrera tout seul sur la clé.", Title,
                            MessageBoxButtons.OK, MessageBoxIcon.Information);
        return 0;
    }

    // Windows' "Advanced startup" menu, where the key is under "Use a device".
    static void RestartToMenu(string why)
    {
        var answer = MessageBox.Show(why +
            "Ton PC va redémarrer et afficher un menu bleu.\n\n" +
            "1.  Clique sur « Utiliser un périphérique »\n" +
            "2.  Choisis la ligne avec « USB » dans son nom : par exemple « EFI USB Device », " +
            "« USB HDD » ou « SanDisk » (pas « CD » ni « FDD »)\n\n" +
            "Pense à enregistrer ton travail ouvert avant de cliquer sur OK.",
            Title, MessageBoxButtons.OKCancel, MessageBoxIcon.Information);
        if (answer != DialogResult.OK || Run("shutdown.exe", "/r /o /t 0"))
            return;
        // e.g. restricted account: Settings > Recovery > "Advanced startup"
        MessageBox.Show(
            "Le redémarrage automatique n'a pas marché sur ce PC.\n\n" +
            "Dans la fenêtre qui va s'ouvrir, clique sur « Redémarrer maintenant » à côté de " +
            "« Démarrage avancé », puis choisis « Utiliser un périphérique ».",
            Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
        Process.Start("ms-settings:recovery");
    }

    // Windows on ARM (e.g. Snapdragon "Copilot+" PCs) runs this program through emulation, but the PC's
    // firmware only starts ARM boot loaders: the key's x86-64 Ubuntu cannot start there.
    static bool IsArmPc()
    {
        try
        {
            ushort process, native;
            return IsWow64Process2(Process.GetCurrentProcess().Handle, out process, out native) &&
                   native == 0xAA64;  // IMAGE_FILE_MACHINE_ARM64
        }
        catch (EntryPointNotFoundException)  // before Windows 10 1511, which had no ARM64 version
        {
            return false;
        }
    }

    static bool Run(string exe, string arguments)
    {
        try
        {
            var p = Process.Start(new ProcessStartInfo(exe, arguments) { UseShellExecute = false, CreateNoWindow = true });
            p.WaitForExit();
            return p.ExitCode == 0;
        }
        catch (Exception)
        {
            return false;
        }
    }

    // ---- elevated part -------------------------------------------------------------------------------
    // "/firmware": add the boot entry, set BootNext and the mark. "/firmware /test LOG": no firmware write,
    // log what would be written (plus the same entry aimed at MokManager, to check the entry format in a
    // VM) and check the mark's sector can be written and restored.
    static int PrepareFirmware(string[] args)
    {
        bool test = args.Length > 2 && args[1] == "/test";
        var log = new StringBuilder();
        try
        {
            Partition part = FindBootPartition(log);
            if (part == null)
                throw new Exception("boot partition of the key not found");
            byte[] option = LoadOption(part, @"\EFI\BOOT\BOOTX64.EFI");
            log.AppendLine("entry = " + Hex(option));
            if (test)
                log.AppendLine("mok entry = " + Hex(LoadOption(part, @"\EFI\BOOT\MMX64.EFI")));
            if (!EnablePrivilege("SeSystemEnvironmentPrivilege"))
                throw new Exception("privilege SeSystemEnvironmentPrivilege refused");
            if (test)
                TestMark(part.Disk, log);
            SecureBootState sb = CheckSecureBoot(log);
            if (sb != SecureBootState.Accepts)
            {
                if (!test)
                    ExplainSecureBoot(sb);
                return Blocked;
            }
            // the mark is a bonus: if the key's last sector cannot be read or written, start anyway
            MarkState mark = MarkState.Other;
            try { mark = ReadMark(part.Disk); }
            catch (Exception e) { log.AppendLine("mark not readable: " + e.Message); }
            log.AppendLine("mark: " + mark);
            if (mark == MarkState.ThisPc)
            {
                if (!test)
                {
                    try { LastSector(part.Disk, new byte[0]); }
                    catch (Exception) { }
                }
                return PreviousFailed;
            }
            int number = FindBootNumber(log);
            log.AppendFormat("number Boot{0:X4}\r\n", number);
            if (test)
                return Ready;
            SetVar(string.Format("Boot{0:X4}", number), option);
            SetVar("BootNext", BitConverter.GetBytes((ushort)number));
            if (mark == MarkState.Empty || mark == MarkState.OtherPc)
            {
                try { LastSector(part.Disk, ThisPcMark()); }
                catch (Exception) { }
            }
            return Ready;
        }
        catch (Exception e)
        {
            log.AppendLine("ERROR " + e.Message);
            return Failed;
        }
        finally
        {
            if (test)
                File.WriteAllText(args[2], log.ToString());
        }
    }

    class Partition
    {
        public uint Disk;            // Windows disk number
        public uint Number;          // UEFI numbering: MBR slot (1-4) or GPT entry
        public ulong Start, Size;    // in sectors of the disk
        public byte[] Signature;     // MBR disk signature (4 bytes, rest zero) or GPT partition GUID
        public byte MbrType, SignatureType;
    }

    // The key's boot partition: the volume holding both the boot loader and the initrd add-on.
    static Partition FindBootPartition(StringBuilder log)
    {
        foreach (var d in DriveInfo.GetDrives())
        {
            try
            {
                if (d.DriveType == DriveType.Network || !d.IsReady ||
                    !File.Exists(Path.Combine(d.Name, @"casper\lila.img")) ||
                    !File.Exists(Path.Combine(d.Name, @"EFI\BOOT\BOOTX64.EFI")))
                    continue;
            }
            catch (Exception) { continue; }

            var p = new Partition();
            uint disk;
            long offset;
            using (var vol = Open(@"\\.\" + d.Name.Substring(0, 2)))
            {
                byte[] info = Ioctl(vol, 0x70048, 144);                  // IOCTL_DISK_GET_PARTITION_INFO_EX
                byte[] number = Ioctl(vol, 0x2D1080, 12);                // IOCTL_STORAGE_GET_DEVICE_NUMBER
                disk = BitConverter.ToUInt32(number, 4);
                p.Disk = disk;
                offset = BitConverter.ToInt64(info, 8);
                int style = BitConverter.ToInt32(info, 0);
                p.Number = BitConverter.ToUInt32(info, 24);
                p.Size = (ulong)BitConverter.ToInt64(info, 16);
                p.Start = (ulong)offset;
                if (style == 1)                                          // GPT: partition GUID
                {
                    p.Signature = new byte[16];
                    Array.Copy(info, 48, p.Signature, 0, 16);
                    p.MbrType = 2; p.SignatureType = 2;
                }
                else if (style != 0)
                    throw new Exception("unknown partition style " + style);
            }
            using (var dev = Open(@"\\.\PhysicalDrive" + disk))
            {
                uint sector = BitConverter.ToUInt32(Ioctl(dev, 0x70000, 24), 20);  // IOCTL_DISK_GET_DRIVE_GEOMETRY
                p.Start /= sector;
                p.Size /= sector;
                if (p.Signature == null)                                 // MBR: disk signature + table slot
                {
                    byte[] layout = Ioctl(dev, 0x70050, 8192);           // IOCTL_DISK_GET_DRIVE_LAYOUT_EX
                    p.Signature = new byte[16];
                    Array.Copy(layout, 8, p.Signature, 0, 4);
                    p.MbrType = 1; p.SignatureType = 1;
                    uint count = BitConverter.ToUInt32(layout, 4);
                    for (int i = 0; i < count && i < 4; i++)
                        if (BitConverter.ToInt64(layout, 48 + i * 144 + 8) == offset)
                            p.Number = (uint)(i + 1);
                }
            }
            log.AppendFormat("key: {0} disk {1}, partition {2}, start {3}, size {4}, signature {5}\r\n", d.Name, disk,
                             p.Number, p.Start, p.Size, BitConverter.ToString(p.Signature).Replace("-", ""));
            return p;
        }
        return null;
    }

    // Lila's boot loader (shim, Ubuntu 26.04.1) is signed by "Microsoft Corporation UEFI CA 2011" only.
    // - NoThirdParty: no Microsoft third-party CA at all (Secured-core PCs, e.g. recent Lenovo): it has to be
    //   allowed in the BIOS;
    // - Only2023: only its 2023 successor "Microsoft UEFI CA 2023" (new PCs, or that BIOS option on a recent
    //   firmware): this shim cannot start until Ubuntu publishes one signed with the 2023 CA, except with
    //   Secure Boot off.
    enum SecureBootState { Accepts, NoThirdParty, Only2023 }

    static SecureBootState CheckSecureBoot(StringBuilder log)
    {
        byte[] on = ReadVar("SecureBoot", EfiGlobal);
        byte[] db = ReadVar("db", ImageSecurityDb);
        bool ca2011 = db != null && IndexOf(db, Encoding.ASCII.GetBytes("Microsoft Corporation UEFI CA 2011")) >= 0;
        bool ca2023 = db != null && IndexOf(db, Encoding.ASCII.GetBytes("Microsoft UEFI CA 2023")) >= 0;
        log.AppendFormat("Secure Boot {0}, db {1} bytes, UEFI CA 2011 {2}, UEFI CA 2023 {3}\r\n",
                         on == null ? "?" : on[0].ToString(), db == null ? -1 : db.Length,
                         ca2011 ? "present" : "absent", ca2023 ? "present" : "absent");
        if (on == null || on[0] != 1 || db == null || ca2011)
            return SecureBootState.Accepts;
        return ca2023 ? SecureBootState.Only2023 : SecureBootState.NoThirdParty;
    }

    static void ExplainSecureBoot(SecureBootState sb)
    {
        var answer = MessageBox.Show(sb == SecureBootState.Only2023
            ? "Ce PC n'accepte que les signatures Microsoft les plus récentes (2023), et l'Ubuntu de cette clé " +
              "est signé avec la précédente (2011) : la protection « Secure Boot » du PC le refuse.\n\n" +
              "Pour démarrer quand même, il faut désactiver « Secure Boot » dans le BIOS du PC " +
              "(en général dans l'onglet « Security » ou « Boot »), puis enregistrer avec F10. " +
              "Une prochaine mise à jour d'Ubuntu réglera ça.\n\n" +
              "Si ce PC n'est pas le tien, demande d'abord à son propriétaire.\n\n" +
              "Redémarrer maintenant dans le BIOS ?"
            : "Ce PC bloque toutes les clés Linux : son fabricant a réglé la protection « Secure Boot » au plus strict. " +
              "Il faut l'autoriser une seule fois, dans le BIOS du PC :\n\n" +
              "onglet « Security », puis « Secure Boot » : active « Allow Microsoft 3rd Party UEFI CA », " +
              "puis enregistre avec F10.\n" +
              "(Sur d'autres marques que Lenovo, l'option s'appelle « Microsoft UEFI CA » ou approchant.)\n\n" +
              "Si ce PC n'est pas le tien, demande d'abord à son propriétaire.\n\n" +
              "Redémarrer maintenant dans le BIOS ?",
            Title, MessageBoxButtons.YesNo, MessageBoxIcon.Warning);
        if (answer != DialogResult.Yes)
            return;
        // A Secure Boot change makes BitLocker ask for its recovery key at the next Windows start:
        // pause BitLocker for the next two restarts (it resumes by itself; harmless if it is off)
        Run("manage-bde.exe", "-protectors -disable " + Environment.GetEnvironmentVariable("SystemDrive") + " -RebootCount 2");
        if (!Run("shutdown.exe", "/r /fw /t 0"))
            MessageBox.Show("Redémarre le PC et appuie sur F1, F2 ou Suppr juste à l'allumage pour ouvrir le BIOS.",
                            Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    // ---- "did Ubuntu start?" mark --------------------------------------------------------------------
    // Just before restarting onto the key, "LILA-ATTEMPT <this PC's id>" goes into the key's last sector
    // (unused: the hidden persistence ends before it). Ubuntu erases it as soon as it starts
    // (lila-demarrage-ok.service, which only looks at "LILA-ATTEMPT"). The mark travels with the key: one
    // left by another PC says nothing about this one and is simply replaced.
    static readonly byte[] Mark = Encoding.ASCII.GetBytes("LILA-ATTEMPT");
    enum MarkState { Empty, ThisPc, OtherPc, Other }

    static byte[] ThisPcMark()
    {
        string id = null;
        try
        {
            using (var hklm = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
            using (var k = hklm.OpenSubKey(@"SOFTWARE\Microsoft\Cryptography"))
                id = k == null ? null : k.GetValue("MachineGuid") as string;
        }
        catch (Exception) { }
        return Encoding.ASCII.GetBytes("LILA-ATTEMPT " + (id ?? Environment.MachineName) + "\0");
    }

    static MarkState ReadMark(uint disk)
    {
        byte[] sector = LastSector(disk, null);
        if (IndexOf(sector, Mark) == 0)
            return IndexOf(sector, ThisPcMark()) == 0 ? MarkState.ThisPc : MarkState.OtherPc;
        foreach (byte b in sector)
            if (b != 0)
                return MarkState.Other;  // unknown content: never overwritten
        return MarkState.Empty;
    }

    // Reads the key's last sector, or writes it when data is given (padded with zeros to a full sector).
    static byte[] LastSector(uint disk, byte[] data)
    {
        using (var h = Open(@"\\.\PhysicalDrive" + disk, data == null ? 0x80000000 : 0xC0000000))
        {
            uint size = BitConverter.ToUInt32(Ioctl(h, 0x70000, 24), 20);   // IOCTL_DISK_GET_DRIVE_GEOMETRY
            long length = BitConverter.ToInt64(Ioctl(h, 0x7405C, 8), 0);   // IOCTL_DISK_GET_LENGTH_INFO
            IntPtr buffer = VirtualAlloc(IntPtr.Zero, (UIntPtr)size, 0x3000, 4);  // page-aligned for raw I/O
            try
            {
                var sector = new byte[size];
                uint done;
                if (!SetFilePointerEx(h, length - size, IntPtr.Zero, 0))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "seek to the last sector");
                if (data == null)
                {
                    if (!ReadFile(h, buffer, size, out done, IntPtr.Zero) || done != size)
                        throw new Win32Exception(Marshal.GetLastWin32Error(), "read the last sector");
                    Marshal.Copy(buffer, sector, 0, (int)size);
                    return sector;
                }
                Array.Copy(data, sector, Math.Min(data.Length, sector.Length));
                Marshal.Copy(sector, 0, buffer, (int)size);
                if (!WriteFile(h, buffer, size, out done, IntPtr.Zero) || done != size)
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "write the last sector");
                FlushFileBuffers(h);
                return sector;
            }
            finally
            {
                VirtualFree(buffer, UIntPtr.Zero, 0x8000);
            }
        }
    }

    static void TestMark(uint disk, StringBuilder log)
    {
        byte[] before = LastSector(disk, null);
        log.AppendLine("mark before: " + ReadMark(disk));
        LastSector(disk, Mark);
        log.AppendLine("mark of another PC (v3, no id): " + ReadMark(disk));
        LastSector(disk, ThisPcMark());
        log.AppendLine("mark of this PC: " + ReadMark(disk) + " (" + Encoding.ASCII.GetString(ThisPcMark()).TrimEnd('\0') + ")");
        LastSector(disk, before);
        log.AppendLine("restored: " + (Hex(LastSector(disk, null)) == Hex(before)));
    }

    // EFI_LOAD_OPTION: active, description, then a short-form device path (the firmware finds the
    // partition by its signature, wherever the key is plugged) and the file to start.
    static byte[] LoadOption(Partition p, string file)
    {
        var path = new MemoryStream();
        var w = new BinaryWriter(path);
        w.Write((byte)4); w.Write((byte)1); w.Write((ushort)42);         // Hard Drive media device path
        w.Write(p.Number); w.Write(p.Start); w.Write(p.Size); w.Write(p.Signature);
        w.Write(p.MbrType); w.Write(p.SignatureType);
        byte[] name = Encoding.Unicode.GetBytes(file + "\0");
        w.Write((byte)4); w.Write((byte)4); w.Write((ushort)(4 + name.Length)); w.Write(name);  // File path
        w.Write((byte)0x7F); w.Write((byte)0xFF); w.Write((ushort)4);    // end of device path

        var option = new MemoryStream();
        var o = new BinaryWriter(option);
        o.Write((uint)1);                                                // LOAD_OPTION_ACTIVE
        o.Write((ushort)path.Length);
        o.Write(Encoding.Unicode.GetBytes(EntryName + "\0"));
        o.Write(path.ToArray());
        return option.ToArray();
    }

    // Our entry if it already exists (from a previous start), else the first free Boot#### number.
    static int FindBootNumber(StringBuilder log)
    {
        int free = -1;
        for (int n = 0; n <= 0xFF; n++)
        {
            byte[] v = ReadVar(string.Format("Boot{0:X4}", n), EfiGlobal);
            if (v == null)
            {
                if (free < 0)
                    free = n;
                continue;
            }
            string description = Description(v);
            log.AppendFormat("Boot{0:X4} {1}\r\n", n, description);
            if (description == EntryName)
                return n;
        }
        if (free < 0)
            throw new Exception("no free boot entry number");
        return free;
    }

    static string Description(byte[] option)
    {
        int end = 6;
        while (end + 1 < option.Length && (option[end] != 0 || option[end + 1] != 0))
            end += 2;
        return Encoding.Unicode.GetString(option, 6, end - 6);
    }

    static string Hex(byte[] data)
    {
        return BitConverter.ToString(data).Replace("-", "");
    }

    static int IndexOf(byte[] haystack, byte[] needle)
    {
        for (int i = 0; i + needle.Length <= haystack.Length; i++)
        {
            int j = 0;
            while (j < needle.Length && haystack[i + j] == needle[j])
                j++;
            if (j == needle.Length)
                return i;
        }
        return -1;
    }

    // ---- Win32 ---------------------------------------------------------------------------------------
    static byte[] ReadVar(string name, string guid)
    {
        var buffer = new byte[1 << 18];
        uint attributes;
        uint n = GetFirmwareEnvironmentVariableExW(name, guid, buffer, (uint)buffer.Length, out attributes);
        if (n == 0)
            return null;
        Array.Resize(ref buffer, (int)n);
        return buffer;
    }

    static void SetVar(string name, byte[] value)
    {
        // non-volatile, boot service and runtime access, like every Boot#### / BootNext variable
        if (!SetFirmwareEnvironmentVariableExW(name, EfiGlobal, value, (uint)value.Length, 7))
            throw new Win32Exception(Marshal.GetLastWin32Error(), "cannot write " + name);
    }

    static SafeFileHandle Open(string path, uint access = 0)
    {
        var h = CreateFileW(path, access, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
        if (h.IsInvalid)
            throw new Win32Exception(Marshal.GetLastWin32Error(), "cannot open " + path);
        return h;
    }

    static byte[] Ioctl(SafeFileHandle h, uint code, int size)
    {
        var buffer = new byte[size];
        uint returned;
        if (!DeviceIoControl(h, code, IntPtr.Zero, 0, buffer, (uint)size, out returned, IntPtr.Zero))
            throw new Win32Exception(Marshal.GetLastWin32Error(), string.Format("ioctl 0x{0:X}", code));
        return buffer;
    }

    static bool EnablePrivilege(string name)
    {
        IntPtr token;
        if (!OpenProcessToken(Process.GetCurrentProcess().Handle, 0x28, out token))  // ADJUST_PRIVILEGES | QUERY
            return false;
        var tp = new TokenPrivileges { Count = 1, Attributes = 2 };                 // SE_PRIVILEGE_ENABLED
        if (!LookupPrivilegeValueW(null, name, out tp.Luid))
            return false;
        return AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero) &&
               Marshal.GetLastWin32Error() == 0;
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    struct TokenPrivileges { public uint Count; public long Luid; public uint Attributes; }

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern uint GetFirmwareEnvironmentVariableExW(string name, string guid, byte[] buffer, uint size, out uint attributes);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool SetFirmwareEnvironmentVariableExW(string name, string guid, byte[] value, uint size, uint attributes);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFileW(string path, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, IntPtr input, uint inputSize, byte[] output, uint outputSize, out uint returned, IntPtr overlapped);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool IsWow64Process2(IntPtr process, out ushort processMachine, out ushort nativeMachine);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetFilePointerEx(SafeFileHandle h, long distance, IntPtr newPosition, uint method);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadFile(SafeFileHandle h, IntPtr buffer, uint size, out uint read, IntPtr overlapped);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool WriteFile(SafeFileHandle h, IntPtr buffer, uint size, out uint written, IntPtr overlapped);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool FlushFileBuffers(SafeFileHandle h);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr VirtualAlloc(IntPtr address, UIntPtr size, uint type, uint protect);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool VirtualFree(IntPtr address, UIntPtr size, uint type);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool LookupPrivilegeValueW(string system, string name, out long luid);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref TokenPrivileges state, uint length, IntPtr previous, IntPtr returned);
}
