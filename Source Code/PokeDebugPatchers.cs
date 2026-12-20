// PokeDebug RGSS/Yuri archive patchers. Loaded by Install.ps1 via Add-Type; bundled next to it by Build-Master.
using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
using System.IO.Compression;

public class YuriRgssPatcher {
    private const string SectionMarker = "PokeDebug Yuri RGSS bridge v1";

    public static string ApplyPatch(string gameDir) {
        string gameExe = Path.Combine(gameDir, "Game.exe");
        if (!File.Exists(gameExe)) throw new Exception("Yuri Game.exe was not found.");

        byte[] current = File.ReadAllBytes(gameExe);
        if (ContainsAscii(current, SectionMarker)) {
            ValidatePatchedImage(current);
            return "already_patched";
        }

        string backupPath = gameExe + ".pokedebug.bak";
        if (!File.Exists(backupPath)) File.Copy(gameExe, backupPath, true);
        byte[] source = File.ReadAllBytes(backupPath);
        if (ContainsAscii(source, SectionMarker)) {
            throw new Exception("The Yuri backup already contains a PokeDebug bridge. Restore a clean Game.exe before retrying.");
        }

        byte[] patched = PatchImage(source);
        ValidatePatchedImage(patched);
        WriteAllBytesAtomic(gameExe, patched);
        return "native_eval_bridge";
    }

    public static bool IsSupported(string gameExe) {
        try {
            if (!File.Exists(gameExe)) return false;
            byte[] image = File.ReadAllBytes(gameExe);
            if (ContainsAscii(image, SectionMarker)) return true;
            PeInfo pe = ParsePe(image);
            return FindHook(image, pe) >= 0 &&
                   ContainsAscii(image, "Yuri RGSS Game Player") &&
                   ContainsAscii(image, "RGSSGameMain");
        } catch {
            return false;
        }
    }

    private static byte[] PatchImage(byte[] source) {
        PeInfo pe = ParsePe(source);
        if (pe.Machine != 0x014c || pe.OptionalMagic != 0x010b) {
            throw new Exception("Yuri bridge currently requires a 32-bit PE/RGSS player.");
        }

        int hookOffset = FindHook(source, pe);
        if (hookOffset < 0) {
            throw new Exception("Compatible Yuri RGSSGameMain startup hook was not found in Game.exe.");
        }

        int sectionHeaderOffset = pe.SectionTableOffset + pe.NumberOfSections * 40;
        if (sectionHeaderOffset + 40 > pe.SizeOfHeaders) {
            throw new Exception("Game.exe has no safe PE header space for the Yuri bridge section.");
        }

        uint lastVirtualEnd = 0;
        for (int i = 0; i < pe.Sections.Count; i++) {
            PeSection section = pe.Sections[i];
            uint span = Math.Max(section.VirtualSize, section.RawSize);
            lastVirtualEnd = Math.Max(lastVirtualEnd, section.VirtualAddress + Align(span, pe.SectionAlignment));
        }
        uint newSectionRva = Align(lastVirtualEnd, pe.SectionAlignment);
        uint newRawPointer = Align((uint)source.Length, pe.FileAlignment);

        uint modulePointerVa = ReadU32(source, hookOffset - 4);
        if (modulePointerVa < pe.ImageBase) throw new Exception("Invalid Yuri RGSS module pointer.");
        uint modulePointerRva = modulePointerVa - pe.ImageBase;
        int returnOffset = hookOffset + 8;
        uint returnRva = RawToRva(pe, returnOffset);
        uint hookRva = RawToRva(pe, hookOffset);

        byte[] marker = Encoding.ASCII.GetBytes(SectionMarker + "\0");
        int codeOffset = (int)Align((uint)marker.Length, 16);
        const int codeLength = 58;
        int evalNameOffset = (int)Align((uint)(codeOffset + codeLength), 16);
        byte[] evalName = Encoding.ASCII.GetBytes("RGSSEval\0");
        int rubyCodeOffset = (int)Align((uint)(evalNameOffset + evalName.Length), 16);
        string rubyCode =
            "begin;load(File.expand_path('pokedebug_yuri_bootstrap.rb',Dir.pwd));" +
            "rescue Exception=>e;begin;File.open('developer_menu_errors.log','a')" +
            "{|f|f.puts('[PokeDebug Yuri bridge] '+e.class.to_s+': '+e.message.to_s)};" +
            "rescue Exception;end;end";
        byte[] rubyBytes = Encoding.ASCII.GetBytes(rubyCode + "\0");
        int virtualSize = rubyCodeOffset + rubyBytes.Length;
        uint rawSize = Align((uint)virtualSize, pe.FileAlignment);

        byte[] sectionData = new byte[rawSize];
        Buffer.BlockCopy(marker, 0, sectionData, 0, marker.Length);
        Buffer.BlockCopy(evalName, 0, sectionData, evalNameOffset, evalName.Length);
        Buffer.BlockCopy(rubyBytes, 0, sectionData, rubyCodeOffset, rubyBytes.Length);

        uint codeRva = newSectionRva + (uint)codeOffset;
        uint evalNameRva = newSectionRva + (uint)evalNameOffset;
        uint rubyCodeRva = newSectionRva + (uint)rubyCodeOffset;
        List<byte> code = new List<byte>();
        Emit(code, 0xff, 0xd3);                         // call ebx (GetProcAddress)
        Emit(code, 0x8b, 0xf0);                         // mov esi,eax (RGSSGameMain)
        Emit(code, 0x60);                               // pushad
        Emit(code, 0xe8); EmitI32(code, 0);             // call next instruction
        uint runtimeAddressRva = codeRva + (uint)code.Count;
        Emit(code, 0x5d);                               // pop ebp
        Emit(code, 0x81, 0xed); EmitU32(code, runtimeAddressRva); // ebp = image base
        Emit(code, 0x8d, 0x85); EmitU32(code, evalNameRva);
        Emit(code, 0x50);
        Emit(code, 0xff, 0xb5); EmitU32(code, modulePointerRva);
        Emit(code, 0xff, 0xd3);                         // resolve RGSSEval
        Emit(code, 0x85, 0xc0);
        Emit(code, 0x74); int skipDisplacement = code.Count; Emit(code, 0x00);
        Emit(code, 0x8d, 0x8d); EmitU32(code, rubyCodeRva);
        Emit(code, 0x51);
        Emit(code, 0xff, 0xd0);                         // RGSSEval(rubyCode)
        Emit(code, 0x83, 0xc4, 0x04);
        int skipOffset = code.Count;
        code[skipDisplacement] = checked((byte)(skipOffset - (skipDisplacement + 1)));
        Emit(code, 0x61);                               // popad
        Emit(code, 0x8d, 0x44, 0x24, 0x58);             // displaced original instruction
        Emit(code, 0xe9);
        int bridgeJumpNext = checked((int)(codeRva + (uint)code.Count + 4));
        EmitI32(code, checked((int)returnRva - bridgeJumpNext));
        if (code.Count != codeLength) throw new Exception("Internal Yuri bridge length validation failed.");
        Buffer.BlockCopy(code.ToArray(), 0, sectionData, codeOffset, code.Count);

        int patchedLength = checked((int)(newRawPointer + rawSize));
        byte[] patched = new byte[patchedLength];
        Buffer.BlockCopy(source, 0, patched, 0, source.Length);
        Buffer.BlockCopy(sectionData, 0, patched, (int)newRawPointer, sectionData.Length);

        byte[] name = Encoding.ASCII.GetBytes(".pdbg");
        Buffer.BlockCopy(name, 0, patched, sectionHeaderOffset, name.Length);
        WriteU32(patched, sectionHeaderOffset + 8, (uint)virtualSize);
        WriteU32(patched, sectionHeaderOffset + 12, newSectionRva);
        WriteU32(patched, sectionHeaderOffset + 16, rawSize);
        WriteU32(patched, sectionHeaderOffset + 20, newRawPointer);
        WriteU32(patched, sectionHeaderOffset + 36, 0x60000020);
        WriteU16(patched, pe.PeOffset + 6, checked((ushort)(pe.NumberOfSections + 1)));
        WriteU32(patched, pe.OptionalHeaderOffset + 56, Align(newSectionRva + (uint)virtualSize, pe.SectionAlignment));
        WriteU32(patched, pe.OptionalHeaderOffset + 64, 0);

        int jumpNextRva = checked((int)hookRva + 5);
        patched[hookOffset] = 0xe9;
        WriteI32(patched, hookOffset + 1, checked((int)codeRva - jumpNextRva));
        patched[hookOffset + 5] = 0x90;
        patched[hookOffset + 6] = 0x90;
        patched[hookOffset + 7] = 0x90;
        return patched;
    }

    private static int FindHook(byte[] image, PeInfo pe) {
        int nameOffset = FindAscii(image, "RGSSGameMain\0");
        if (nameOffset < 0) return -1;
        uint nameVa = pe.ImageBase + RawToRva(pe, nameOffset);
        byte[] nameVaBytes = BitConverter.GetBytes(nameVa);
        int found = -1;
        for (int i = 0; i <= image.Length - 19; i++) {
            if (image[i] != 0x68 ||
                image[i + 1] != nameVaBytes[0] || image[i + 2] != nameVaBytes[1] ||
                image[i + 3] != nameVaBytes[2] || image[i + 4] != nameVaBytes[3] ||
                image[i + 5] != 0xff || image[i + 6] != 0x35 ||
                image[i + 11] != 0xff || image[i + 12] != 0xd3 ||
                image[i + 13] != 0x8b || image[i + 14] != 0xf0 ||
                image[i + 15] != 0x8d || image[i + 16] != 0x44 ||
                image[i + 17] != 0x24 || image[i + 18] != 0x58) continue;
            if (found >= 0) throw new Exception("Multiple Yuri RGSSGameMain startup hooks were found.");
            found = i + 11;
        }
        return found;
    }

    private static void ValidatePatchedImage(byte[] image) {
        PeInfo pe = ParsePe(image);
        if (!ContainsAscii(image, SectionMarker)) throw new Exception("Yuri bridge marker is missing.");
        bool sectionFound = false;
        for (int i = 0; i < pe.Sections.Count; i++) {
            if (pe.Sections[i].Name == ".pdbg") sectionFound = true;
        }
        if (!sectionFound) throw new Exception("Yuri .pdbg section validation failed.");
    }

    private static PeInfo ParsePe(byte[] image) {
        if (image == null || image.Length < 512 || image[0] != (byte)'M' || image[1] != (byte)'Z') {
            throw new Exception("Invalid Game.exe DOS header.");
        }
        int peOffset = checked((int)ReadU32(image, 0x3c));
        if (peOffset < 0 || peOffset + 24 > image.Length ||
            image[peOffset] != (byte)'P' || image[peOffset + 1] != (byte)'E' ||
            image[peOffset + 2] != 0 || image[peOffset + 3] != 0) {
            throw new Exception("Invalid Game.exe PE header.");
        }
        PeInfo pe = new PeInfo();
        pe.PeOffset = peOffset;
        pe.Machine = ReadU16(image, peOffset + 4);
        pe.NumberOfSections = ReadU16(image, peOffset + 6);
        int optionalSize = ReadU16(image, peOffset + 20);
        pe.OptionalHeaderOffset = peOffset + 24;
        pe.OptionalMagic = ReadU16(image, pe.OptionalHeaderOffset);
        pe.ImageBase = ReadU32(image, pe.OptionalHeaderOffset + 28);
        pe.SectionAlignment = ReadU32(image, pe.OptionalHeaderOffset + 32);
        pe.FileAlignment = ReadU32(image, pe.OptionalHeaderOffset + 36);
        pe.SizeOfHeaders = checked((int)ReadU32(image, pe.OptionalHeaderOffset + 60));
        pe.SectionTableOffset = pe.OptionalHeaderOffset + optionalSize;
        pe.Sections = new List<PeSection>();
        for (int i = 0; i < pe.NumberOfSections; i++) {
            int offset = pe.SectionTableOffset + i * 40;
            if (offset + 40 > image.Length) throw new Exception("Truncated Game.exe section table.");
            PeSection section = new PeSection();
            int nameLength = 0;
            while (nameLength < 8 && image[offset + nameLength] != 0) nameLength++;
            section.Name = Encoding.ASCII.GetString(image, offset, nameLength);
            section.VirtualSize = ReadU32(image, offset + 8);
            section.VirtualAddress = ReadU32(image, offset + 12);
            section.RawSize = ReadU32(image, offset + 16);
            section.RawPointer = ReadU32(image, offset + 20);
            pe.Sections.Add(section);
        }
        return pe;
    }

    private static uint RawToRva(PeInfo pe, int rawOffset) {
        for (int i = 0; i < pe.Sections.Count; i++) {
            PeSection section = pe.Sections[i];
            if ((uint)rawOffset >= section.RawPointer && (uint)rawOffset < section.RawPointer + section.RawSize) {
                return section.VirtualAddress + ((uint)rawOffset - section.RawPointer);
            }
        }
        if (rawOffset >= 0 && rawOffset < pe.SizeOfHeaders) return (uint)rawOffset;
        throw new Exception("Could not map Game.exe file offset to an RVA.");
    }

    private static int FindAscii(byte[] data, string value) {
        byte[] needle = Encoding.ASCII.GetBytes(value);
        for (int i = 0; i <= data.Length - needle.Length; i++) {
            int j = 0;
            while (j < needle.Length && data[i + j] == needle[j]) j++;
            if (j == needle.Length) return i;
        }
        return -1;
    }

    private static bool ContainsAscii(byte[] data, string value) {
        return FindAscii(data, value) >= 0;
    }

    private static uint Align(uint value, uint alignment) {
        if (alignment == 0) throw new Exception("Invalid PE alignment.");
        return checked((value + alignment - 1) / alignment * alignment);
    }

    private static ushort ReadU16(byte[] data, int offset) {
        return BitConverter.ToUInt16(data, offset);
    }

    private static uint ReadU32(byte[] data, int offset) {
        return BitConverter.ToUInt32(data, offset);
    }

    private static void WriteU16(byte[] data, int offset, ushort value) {
        byte[] bytes = BitConverter.GetBytes(value);
        Buffer.BlockCopy(bytes, 0, data, offset, bytes.Length);
    }

    private static void WriteU32(byte[] data, int offset, uint value) {
        byte[] bytes = BitConverter.GetBytes(value);
        Buffer.BlockCopy(bytes, 0, data, offset, bytes.Length);
    }

    private static void WriteI32(byte[] data, int offset, int value) {
        byte[] bytes = BitConverter.GetBytes(value);
        Buffer.BlockCopy(bytes, 0, data, offset, bytes.Length);
    }

    private static void Emit(List<byte> target, params byte[] values) {
        target.AddRange(values);
    }

    private static void EmitU32(List<byte> target, uint value) {
        target.AddRange(BitConverter.GetBytes(value));
    }

    private static void EmitI32(List<byte> target, int value) {
        target.AddRange(BitConverter.GetBytes(value));
    }

    private static void WriteAllBytesAtomic(string path, byte[] data) {
        string temporaryPath = path + ".pokedebug.tmp";
        try {
            File.WriteAllBytes(temporaryPath, data);
            if (File.Exists(path)) {
                string replaceBackup = path + ".pokedebug.replace.bak";
                try {
                    if (File.Exists(replaceBackup)) File.Delete(replaceBackup);
                    File.Replace(temporaryPath, path, replaceBackup, true);
                } finally {
                    if (File.Exists(replaceBackup)) File.Delete(replaceBackup);
                }
            } else {
                File.Move(temporaryPath, path);
            }
        } finally {
            if (File.Exists(temporaryPath)) File.Delete(temporaryPath);
        }
    }

    private sealed class PeInfo {
        public int PeOffset;
        public ushort Machine;
        public ushort NumberOfSections;
        public int OptionalHeaderOffset;
        public ushort OptionalMagic;
        public uint ImageBase;
        public uint SectionAlignment;
        public uint FileAlignment;
        public int SizeOfHeaders;
        public int SectionTableOffset;
        public List<PeSection> Sections;
    }

    private sealed class PeSection {
        public string Name;
        public uint VirtualSize;
        public uint VirtualAddress;
        public uint RawSize;
        public uint RawPointer;
    }
}

public class RgssPatcher {
    public static List<string> Warnings = new List<string>();

    private static string FindArchive(string gameDir) {
        string[] archives = Directory.GetFiles(gameDir, "*.rgss*a*");
        Array.Sort(archives, StringComparer.OrdinalIgnoreCase);
        foreach (string a in archives) {
            string name = Path.GetFileName(a).ToLowerInvariant();
            if (name.Contains(".pokedebug.")) continue;
            return a;
        }
        return null;
    }

    public static string ApplyPatch(string gameDir) {
        Warnings.Clear();
        string archivePath = FindArchive(gameDir);
        string rawRxdata = Path.Combine(gameDir, "Data", "Scripts.rxdata");

        if (File.Exists(rawRxdata) && archivePath != null) {
            bool archiveOk = TryPatchArchive(archivePath, gameDir);
            if (archiveOk) HealRawBackup(rawRxdata, BackupPathFor(archivePath));
            PatchRawFile(rawRxdata);
            return archiveOk ? "raw_and_archive" : "raw";
        } else if (File.Exists(rawRxdata)) {
            PatchRawFile(rawRxdata);
            return "raw";
        } else if (archivePath != null) {
            // Some RGSS players (e.g. Uranium RGSS102E) ignore a loose Data\Scripts.rxdata
            // and read the archive, so the archive must be patched as well.
            bool archiveOk = TryPatchArchive(archivePath, gameDir);
            ExportPatchedRawFromArchive(archivePath, rawRxdata);
            return archiveOk ? "raw_and_archive" : "archive_to_raw";
        } else {
            throw new Exception("Game.rgssad / Scripts.rxdata not found!");
        }
    }

    private static bool TryPatchArchive(string archivePath, string gameDir) {
        try {
            PatchArchiveInPlace(archivePath, gameDir);
            return true;
        } catch (Exception ex) {
            Warnings.Add("Archive patch failed (" + Path.GetFileName(archivePath) + "): " + ex.Message);
            return false;
        }
    }

    // Reports whether the bootstrap really is inside the data the game will load.
    public static string[] Verify(string gameDir) {
        List<string> result = new List<string>();
        string archivePath = FindArchive(gameDir);
        string rawRxdata = Path.Combine(gameDir, "Data", "Scripts.rxdata");
        if (archivePath != null) {
            try {
                int n = CountBootstrapMarkers(ExtractScriptsFromArchive(archivePath));
                result.Add(n == 1 ? "archive:ok" : "archive:missing(" + n + ")");
            } catch (Exception ex) {
                result.Add("archive:unverifiable:" + ex.Message);
            }
        }
        if (File.Exists(rawRxdata)) {
            try {
                int n = CountBootstrapMarkers(File.ReadAllBytes(rawRxdata));
                result.Add(n == 1 ? "raw:ok" : "raw:missing(" + n + ")");
            } catch (Exception ex) {
                result.Add("raw:unverifiable:" + ex.Message);
            }
        }
        return result.ToArray();
    }

    // A .bak that already contains the bootstrap is not an original. When the
    // archive backup is clean, rebuild the raw backup from it.
    private static void HealRawBackup(string rawRxdata, string archiveBackup) {
        string rawBackup = BackupPathFor(rawRxdata);
        try {
            if (!File.Exists(archiveBackup)) return;
            if (File.Exists(rawBackup) && CountBootstrapMarkers(File.ReadAllBytes(rawBackup)) == 0) return;
            byte[] clean = ExtractScriptsFromArchive(archiveBackup);
            if (CountBootstrapMarkers(clean) != 0) return;
            WriteAllBytesAtomic(rawBackup, clean);
            Warnings.Add("Scripts.rxdata.pokedebug.bak already contained PokeDebug; restored it from the archive backup.");
        } catch (Exception ex) {
            Warnings.Add("Could not verify Scripts.rxdata backup: " + ex.Message);
        }
    }

    private static string BackupPathFor(string path) {
        return path + ".pokedebug.bak";
    }

    private static void PatchRawFile(string path) {
        string backupPath = BackupPathFor(path);
        if (!File.Exists(backupPath)) File.Copy(path, backupPath, true);
        // Rebuild from the immutable pre-PokeDebug backup on every run. Older
        // installers patched the already-patched file and could choose a new
        // compressed script on every retry.
        byte[] source = File.ReadAllBytes(backupPath);
        byte[] newScripts = InjectPayload(source, Path.GetDirectoryName(Path.GetDirectoryName(path)));
        ValidatePatchedScripts(newScripts);
        WriteAllBytesAtomic(path, newScripts);
    }

    private static void ExportPatchedRawFromArchive(string archivePath, string rawRxdata) {
        string dataDir = Path.GetDirectoryName(rawRxdata);
        if (!Directory.Exists(dataDir)) Directory.CreateDirectory(dataDir);
        string backupPath = BackupPathFor(rawRxdata);
        if (File.Exists(rawRxdata) && !File.Exists(backupPath)) File.Copy(rawRxdata, backupPath, true);
        string archiveBackup = BackupPathFor(archivePath);
        byte[] newScripts = InjectPayload(ExtractScriptsFromArchive(File.Exists(archiveBackup) ? archiveBackup : archivePath), Path.GetDirectoryName(archivePath));
        ValidatePatchedScripts(newScripts);
        WriteAllBytesAtomic(rawRxdata, newScripts);
    }

    private static void PatchArchiveInPlace(string archivePath, string gameDir) {
        string bakPath = BackupPathFor(archivePath);
        if (!File.Exists(bakPath)) File.Copy(archivePath, bakPath);
        byte[] originalScripts = ExtractScriptsFromArchive(bakPath);
        if (CountBootstrapMarkers(originalScripts) > 0) Warnings.Add(Path.GetFileName(bakPath) + " already contains PokeDebug and is not a pristine original.");
        byte[] newScripts = InjectPayload(originalScripts, gameDir);
        ValidatePatchedScripts(newScripts);
        string temporaryPath = archivePath + ".pokedebug.tmp";

        try {
        using (FileStream fs = new FileStream(bakPath, FileMode.Open, FileAccess.Read))
        using (BinaryReader br = new BinaryReader(fs))
        using (FileStream outFs = new FileStream(temporaryPath, FileMode.Create, FileAccess.Write))
        using (BinaryWriter bw = new BinaryWriter(outFs)) {
            byte[] magic = br.ReadBytes(8);
            bw.Write(magic);
            uint inKey = 0xDEADCAFE;
            uint outKey = 0xDEADCAFE;
            while(fs.Position < fs.Length) {
                uint lenRaw = br.ReadUInt32();
                uint len = lenRaw ^ inKey;
                inKey = inKey * 7 + 3;
                byte[] nameBytes = new byte[len];
                for(int i=0; i<len; i++){
                    nameBytes[i] = (byte)(br.ReadByte() ^ (inKey & 0xFF));
                    inKey = inKey * 7 + 3;
                }
                string fname = Encoding.UTF8.GetString(nameBytes).Replace("\\", "/").ToLower();
                uint sizeRaw = br.ReadUInt32();
                uint size = sizeRaw ^ inKey;
                inKey = inKey * 7 + 3;
                bw.Write(lenRaw);
                outKey = outKey * 7 + 3;
                byte[] encName = new byte[len];
                uint tempKey = outKey;
                for(int i=0; i<len; i++){
                    encName[i] = (byte)(nameBytes[i] ^ (tempKey & 0xFF));
                    tempKey = tempKey * 7 + 3;
                }
                bw.Write(encName);
                outKey = tempKey;

                if (fname == "data/scripts.rxdata") {
                    uint newSize = (uint)newScripts.Length;
                    uint encSize = newSize ^ outKey;
                    outKey = outKey * 7 + 3;
                    bw.Write(encSize);

                    byte[] encData = new byte[newSize];
                    uint dataKey = outKey;
                    for(int i=0; i<newSize; i+=4) {
                        uint d = 0;
                        int rem = Math.Min(4, (int)newSize - i);
                        if (rem == 4) d = BitConverter.ToUInt32(newScripts, i);
                        else {
                            for(int j=0; j<rem; j++) d |= ((uint)newScripts[i+j] << (8*j));
                        }
                        d ^= dataKey;
                        byte[] encDec = BitConverter.GetBytes(d);
                        Array.Copy(encDec, 0, encData, i, rem);
                        dataKey = dataKey * 7 + 3;
                    }
                    bw.Write(encData);
                    fs.Seek(size, SeekOrigin.Current);
                } else {
                    bw.Write(sizeRaw);
                    outKey = outKey * 7 + 3;
                    byte[] rawData = br.ReadBytes((int)size);
                    bw.Write(rawData);
                }
            }
        }
        ReplaceFileAtomic(temporaryPath, archivePath);
        } finally {
            if (File.Exists(temporaryPath)) File.Delete(temporaryPath);
        }
    }

    private static byte[] ExtractScriptsFromArchive(string archivePath) {
        // Reads exactly the file given; callers decide whether that is the archive or its backup.
        
        byte[] originalScripts = null;
        using (FileStream fs = new FileStream(archivePath, FileMode.Open, FileAccess.Read))
        using (BinaryReader br = new BinaryReader(fs)) {
            byte[] magic = br.ReadBytes(8);
            uint key = 0xDEADCAFE;
            if (magic[0] == 'R' && magic[1] == 'G' && magic[2] == 'S' && magic[3] == 'S' && magic[4] == 'A' && magic[5] == 'D') {
                while (fs.Position < fs.Length) {
                    uint lenRaw = br.ReadUInt32();
                    uint len = lenRaw ^ key;
                    key = key * 7 + 3;
                    
                    byte[] nameBytes = new byte[len];
                    for(int i = 0; i < len; i++) {
                        nameBytes[i] = (byte)(br.ReadByte() ^ (key & 0xFF));
                        key = key * 7 + 3;
                    }
                    string fname = Encoding.UTF8.GetString(nameBytes).Replace("\\", "/").ToLower();
                    
                    uint sizeRaw = br.ReadUInt32();
                    uint size = sizeRaw ^ key;
                    key = key * 7 + 3;
                    
                    if (fname == "data/scripts.rxdata") {
                        originalScripts = br.ReadBytes((int)size);
                        for (int i = 0; i < size; i += 4) {
                            uint d = 0;
                            int rem = Math.Min(4, (int)size - i);
                            if (rem == 4) d = BitConverter.ToUInt32(originalScripts, i);
                            else {
                                for(int j=0; j<rem; j++) d |= ((uint)originalScripts[i+j] << (8*j));
                            }
                            d ^= key;
                            byte[] dec = BitConverter.GetBytes(d);
                            Array.Copy(dec, 0, originalScripts, i, rem);
                            key = key * 7 + 3;
                        }
                        break;
                    } else {
                        fs.Seek(size, SeekOrigin.Current);
                    }
                }
            } else {
                throw new Exception("Unsupported archive encryption version. Only RGSSAD v1 is currently patchable by this installer.");
            }
        }
        
        if (originalScripts == null) throw new Exception("Scripts.rxdata missing from archive.");
        return originalScripts;
    }

    private static byte[] InjectPayload(byte[] original, string gameDir) {
        int existingMarkers = CountBootstrapMarkers(original);
        if (existingMarkers == 1) return ReplaceExistingBootstrap(original, gameDir);
        if (existingMarkers > 1) {
            throw new Exception("Multiple PokeDebug bootstraps were found. Restore the .pokedebug.bak file before retrying.");
        }
        List<ScriptBlockCandidate> candidates = FindInjectableScriptBlocks(original);
        if (candidates.Count == 0) throw new Exception("Failed to locate a valid startup script block.");

        string inject = BuildBootstrapScript(gameDir);

        using (MemoryStream ms = new MemoryStream())
        using (BinaryWriter bw = new BinaryWriter(ms)) {
            int cursor = 0;
            foreach (ScriptBlockCandidate candidate in candidates) {
                int zlibStart = candidate.StartOffset;
                int scriptEnd = candidate.EndOffset;
                string rubyCode = candidate.Code;
                string patchedCode = inject + rubyCode;
                byte[] newZlib = Compress(patchedCode);

                bw.Write(original, cursor, zlibStart - cursor);
                bw.Write((byte)'"');
                WriteInt(bw, newZlib.Length);
                bw.Write(newZlib);
                cursor = scriptEnd;
            }
            bw.Write(original, cursor, original.Length - cursor);
            byte[] result = ms.ToArray();
            ValidatePatchedScripts(result);
            return result;
        }
    }

    private static byte[] MigrateExistingBootstrapPath(byte[] original) {
        List<ScriptBlockCandidate> candidates = FindInjectableScriptBlocks(original);
        const string marker = "unless defined?(POKEDEBUG_RUNTIME_LOADED)";
        string legacyPath = "Plugins/" + "God" + " Mode/" + "god" + "_mode.rb";
        const string currentPath = "Plugins/PokeDebug/pokedebug_menu.rb";
        ScriptBlockCandidate target = null;
        foreach (ScriptBlockCandidate candidate in candidates) {
            if (candidate.Code.Contains(marker)) {
                target = candidate;
                break;
            }
        }
        if (target == null) return original;
        string migratedCode = target.Code.Replace(legacyPath, currentPath);
        if (migratedCode == target.Code) return original;
        byte[] newZlib = Compress(migratedCode);
        using (MemoryStream ms = new MemoryStream())
        using (BinaryWriter bw = new BinaryWriter(ms)) {
            bw.Write(original, 0, target.StartOffset);
            bw.Write((byte)'"');
            WriteInt(bw, newZlib.Length);
            bw.Write(newZlib);
            bw.Write(original, target.EndOffset, original.Length - target.EndOffset);
            byte[] result = ms.ToArray();
            ValidatePatchedScripts(result);
            return result;
        }
    }

    private static byte[] ReplaceExistingBootstrap(byte[] original, string gameDir) {
        const string marker = "unless defined?(POKEDEBUG_RUNTIME_LOADED)";
        for (int i = 0; i < original.Length - 8; i++) {
            if (original[i] != 0x22) continue;
            ScriptBlockCandidate candidate = TryReadScriptBlock(original, i);
            if (candidate == null) continue;
            if (!candidate.Code.Contains(marker)) { i = Math.Max(i, candidate.EndOffset - 1); continue; }
            string code = candidate.Code;
            if (!code.StartsWith("begin\r\n  " + marker, StringComparison.Ordinal)) break;
            int tail = code.IndexOf("rescue Exception => e\r\n  begin\r\n    File.open(", StringComparison.Ordinal);
            if (tail < 0) break;
            int endIdx = code.IndexOf("\r\nend\r\n", tail, StringComparison.Ordinal);
            if (endIdx < 0) break;
            string newCode = BuildBootstrapScript(gameDir) + code.Substring(endIdx + 7);
            if (newCode == code) return original;
            byte[] newZlib = Compress(newCode);
            using (MemoryStream ms = new MemoryStream())
            using (BinaryWriter bw = new BinaryWriter(ms)) {
                bw.Write(original, 0, candidate.StartOffset);
                bw.Write((byte)'"');
                WriteInt(bw, newZlib.Length);
                bw.Write(newZlib);
                bw.Write(original, candidate.EndOffset, original.Length - candidate.EndOffset);
                byte[] result = ms.ToArray();
                ValidatePatchedScripts(result);
                return result;
            }
        }
        return MigrateExistingBootstrapPath(original);
    }

    private static int CountBootstrapMarkers(byte[] scripts) {
        const string marker = "unless defined?(POKEDEBUG_RUNTIME_LOADED)";
        int count = 0;
        for (int i = 0; i < scripts.Length - 8; i++) {
            if (scripts[i] != 0x22) continue;
            ScriptBlockCandidate candidate = TryReadScriptBlock(scripts, i);
            if (candidate == null) continue;
            int offset = 0;
            while ((offset = candidate.Code.IndexOf(marker, offset, StringComparison.Ordinal)) >= 0) {
                count++;
                offset += marker.Length;
            }
            i = Math.Max(i, candidate.EndOffset - 1);
        }
        return count;
    }

    private static void ValidatePatchedScripts(byte[] scripts) {
        int markers = CountBootstrapMarkers(scripts);
        if (markers != 1) {
            throw new Exception("Patched Scripts data validation failed: expected one PokeDebug bootstrap, found " + markers + ".");
        }
    }

    private static void WriteAllBytesAtomic(string path, byte[] data) {
        string temporaryPath = path + ".pokedebug.tmp";
        try {
            File.WriteAllBytes(temporaryPath, data);
            ReplaceFileAtomic(temporaryPath, path);
        } finally {
            if (File.Exists(temporaryPath)) File.Delete(temporaryPath);
        }
    }

    private static void ReplaceFileAtomic(string temporaryPath, string destinationPath) {
        if (!File.Exists(destinationPath)) {
            File.Move(temporaryPath, destinationPath);
            return;
        }
        string replaceBackup = destinationPath + ".pokedebug.replace.bak";
        try {
            if (File.Exists(replaceBackup)) File.Delete(replaceBackup);
            File.Replace(temporaryPath, destinationPath, replaceBackup, true);
        } finally {
            if (File.Exists(replaceBackup)) File.Delete(replaceBackup);
        }
    }

    private static string EscapeRubySingleQuotedPath(string path) {
        if (string.IsNullOrEmpty(path)) return "";
        return path.Replace("\\", "/").Replace("'", "\\'");
    }

    private static string BuildBootstrapScript(string gameDir) {
        // No absolute paths: the game folder can be moved or shared. gameDir is kept
        // for signature compatibility only.
        return "begin\r\n" +
               "  unless defined?(POKEDEBUG_RUNTIME_LOADED) && POKEDEBUG_RUNTIME_LOADED\r\n" +
               "    POKEDEBUG_RUNTIME_LOADED = true\r\n" +
               "    log_path = 'developer_menu_errors.log'\r\n" +
               "    begin\r\n" +
               "      log_path = File.expand_path('developer_menu_errors.log', Dir.pwd)\r\n" +
               "    rescue\r\n" +
               "    end\r\n" +
               "    begin\r\n" +
               "      File.open(log_path, 'a') {|f| f.puts '[PokeDebug RGSS bootstrap reached]' }\r\n" +
               "    rescue\r\n" +
               "    end\r\n" +
               "    candidates = []\r\n" +
               "    candidates << File.expand_path('Plugins/PokeDebug/pokedebug_menu.rb', Dir.pwd)\r\n" +
               "    begin\r\n" +
               "      candidates << File.expand_path('Plugins/PokeDebug/pokedebug_menu.rb', File.dirname($0)) if $0\r\n" +
               "    rescue\r\n" +
               "    end\r\n" +
               "    begin\r\n" +
               "      candidates << File.expand_path('Game/Plugins/PokeDebug/pokedebug_menu.rb', File.dirname($0)) if $0\r\n" +
               "    rescue\r\n" +
               "    end\r\n" +
               "    begin\r\n" +
               "      candidates << File.expand_path('../Plugins/PokeDebug/pokedebug_menu.rb', Dir.pwd)\r\n" +
               "    rescue\r\n" +
               "    end\r\n" +
               "    path = candidates.compact.find { |entry| entry && File.file?(entry) }\r\n" +
               "    if path && !path.empty?\r\n" +
               "      code = File.open(path, 'rb') { |f| f.read }\r\n" +
               "      eval(code, binding, path) if code\r\n" +
               "    else\r\n" +
               "      File.open(log_path, 'a') {|f| f.puts '[PokeDebug plugin file not found: Plugins/PokeDebug/pokedebug_menu.rb]' } rescue nil\r\n" +
               "    end\r\n" +
               "  end\r\n" +
               "rescue Exception => e\r\n" +
               "  begin\r\n" +
               "    File.open('developer_menu_errors.log', 'a') {|f| f.puts e.message; f.puts e.backtrace.join(\"\\n\") }\r\n" +
               "  rescue\r\n" +
               "  end\r\n" +
               "end\r\n";
    }

    private sealed class ScriptBlockCandidate {
        public int StartOffset;
        public int EndOffset;
        public string Code;
        public int Score;
    }

    private static List<ScriptBlockCandidate> FindInjectableScriptBlocks(byte[] original) {
        List<ScriptBlockCandidate> candidates = new List<ScriptBlockCandidate>();
        for (int i = 0; i < original.Length - 8; i++) {
            if (original[i] != 0x22) continue;
            ScriptBlockCandidate candidate = TryReadScriptBlock(original, i);
            if (candidate != null) candidates.Add(candidate);
        }
        candidates.Sort((a, b) => b.Score.CompareTo(a.Score));
        List<ScriptBlockCandidate> selected = new List<ScriptBlockCandidate>();
        HashSet<int> usedOffsets = new HashSet<int>();
        foreach (ScriptBlockCandidate candidate in candidates) {
            if (candidate.Score < 140) continue;
            if (usedOffsets.Contains(candidate.StartOffset)) continue;
            selected.Add(candidate);
            usedOffsets.Add(candidate.StartOffset);
            // A single highest-scoring startup block is enough. Injecting into
            // several blocks can load before a legacy game finishes redefining
            // Input, after which the runtime guard prevents the final Main
            // block from reinstalling the hotkey hook.
            if (selected.Count >= 1) break;
        }
        if (selected.Count == 0 && candidates.Count > 0) selected.Add(candidates[0]);
        selected.Sort((a, b) => a.StartOffset.CompareTo(b.StartOffset));
        return selected;
    }

    private static ScriptBlockCandidate TryReadScriptBlock(byte[] original, int startOffset) {
        try {
            int ptr = startOffset + 1;
            int len = ReadInt(original, ref ptr);
            if (len <= 8) return null;
            if (ptr < 0 || ptr + len > original.Length) return null;
            byte headerA = original[ptr];
            byte headerB = original[ptr + 1];
            bool zlibHeader = headerA == 0x78 && (headerB == 0x9C || headerB == 0xDA || headerB == 0x01 || headerB == 0x5E || headerB == 0x7C);
            if (!zlibHeader) return null;
            byte[] zlibData = new byte[len];
            Array.Copy(original, ptr, zlibData, 0, len);
            string rubyCode = Decompress(zlibData);
            if (string.IsNullOrEmpty(rubyCode)) return null;
            int score = ScoreScriptBlock(original, startOffset, rubyCode);
            // Keep an already injected block discoverable even though the
            // The installed PokeDebug menu score penalty intentionally excludes it as a new
            // injection target.
            if (score < 1 && !rubyCode.Contains("POKEDEBUG_RUNTIME_LOADED")) return null;
            return new ScriptBlockCandidate {
                StartOffset = startOffset,
                EndOffset = ptr + len,
                Code = rubyCode,
                Score = score
            };
        } catch {
            return null;
        }
    }

    private static int ScoreScriptBlock(byte[] original, int startOffset, string rubyCode) {
        int score = 0;
        string lower = rubyCode.ToLowerInvariant();
        if (lower.Contains("mainfunction")) score += 300;
        if (lower.Contains("mainfunctiondebug")) score += 300;
        if (lower.Contains("pbcriticalcode")) score += 200;
        if (lower.Contains("pluginmanager.runplugins")) score += 150;
        if (lower.Contains("scene_map")) score += 120;
        if (lower.Contains("pbcalltitle")) score += 120;
        if (lower.Contains("$debug")) score += 90;
        if (lower.Contains("graphics.transition")) score += 80;
        if (lower.Contains("def main")) score += 60;
        if (lower.Contains("class scene_")) score += 20;
        if (lower.Contains("module ")) score += 10;
        if (lower.Contains("def ")) score += 10;
        if (lower.Contains("pokedebug_menu.rb")) score -= 500;

        int previewStart = Math.Max(0, startOffset - 96);
        int previewLength = Math.Min(128, startOffset - previewStart);
        string preview = previewLength > 0 ? Encoding.ASCII.GetString(original, previewStart, previewLength).ToLowerInvariant() : "";
        if (preview.Contains("main")) score += 120;
        if (preview.Contains("start")) score += 80;
        if (preview.Contains("debug")) score += 40;

        score += Math.Max(0, startOffset / 50000);
        return score;
    }
    
    private static int ReadInt(byte[] data, ref int ptr) {
        int b = (sbyte)data[ptr++];
        if (b == 0) return 0;
        if (b > 0) {
            if (b > 4 && b < 128) return b - 5;
            int val = 0;
            for (int i = 0; i < b; i++) val |= (data[ptr++] << (8 * i));
            return val;
        } else {
            if (b < -4 && b > -129) return b + 5;
            int val = -1;
            for (int i = 0; i < -b; i++) val &= ~(255 << (8 * i));
            for (int i = 0; i < -b; i++) val |= (data[ptr++] << (8 * i));
            return val;
        }
    }

    private static void WriteInt(BinaryWriter bw, int val) {
        if (val == 0) bw.Write((byte)0);
        else if (val > 0 && val < 123) bw.Write((byte)(val + 5));
        else {
            byte[] bytes = BitConverter.GetBytes(val);
            int len = 4;
            while(len > 0 && bytes[len-1] == 0) len--;
            bw.Write((byte)len);
            for(int i=0; i<len; i++) bw.Write(bytes[i]);
        }
    }

    private static string Decompress(byte[] data) {
        using (MemoryStream ms = new MemoryStream(data, 2, data.Length - 2))
        using (DeflateStream ds = new DeflateStream(ms, CompressionMode.Decompress))
        using (StreamReader sr = new StreamReader(ds, Encoding.UTF8)) {
            return sr.ReadToEnd();
        }
    }

    private static byte[] Compress(string text) {
        byte[] data = Encoding.UTF8.GetBytes(text);
        byte[] compressed;
        using (MemoryStream ms = new MemoryStream()) {
            using (DeflateStream ds = new DeflateStream(ms, CompressionMode.Compress, true)) {
                ds.Write(data, 0, data.Length);
            }
            compressed = ms.ToArray();
        }
        
        uint a = 1, b = 0;
        foreach (byte c in data) {
            a = (a + c) % 65521;
            b = (b + a) % 65521;
        }
        uint adler = (b << 16) | a;

        byte[] zlib = new byte[compressed.Length + 6];
        zlib[0] = 0x78;
        zlib[1] = 0x9C; 
        Array.Copy(compressed, 0, zlib, 2, compressed.Length);
        
        zlib[zlib.Length - 4] = (byte)((adler >> 24) & 0xFF);
        zlib[zlib.Length - 3] = (byte)((adler >> 16) & 0xFF);
        zlib[zlib.Length - 2] = (byte)((adler >> 8) & 0xFF);
        zlib[zlib.Length - 1] = (byte)(adler & 0xFF);
        
        return zlib;
    }
}
