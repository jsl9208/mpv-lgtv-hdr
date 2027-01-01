using System;
using System.Runtime.InteropServices;

internal static class WinHdrCtl
{
    private const uint QDC_ONLY_ACTIVE_PATHS = 0x00000002;
    private const int ERROR_SUCCESS = 0;

    private const int DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME = 2;
    private const int DISPLAYCONFIG_DEVICE_INFO_GET_ADVANCED_COLOR_INFO = 9;
    private const int DISPLAYCONFIG_DEVICE_INFO_SET_ADVANCED_COLOR_STATE = 10;
    private const int DISPLAYCONFIG_DEVICE_INFO_GET_ADVANCED_COLOR_INFO_2 = 15;
    private const int DISPLAYCONFIG_DEVICE_INFO_SET_HDR_STATE = 16;

    [StructLayout(LayoutKind.Sequential)]
    private struct LUID
    {
        public uint LowPart;
        public int HighPart;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_RATIONAL
    {
        public uint Numerator;
        public uint Denominator;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_PATH_SOURCE_INFO
    {
        public LUID adapterId;
        public uint id;
        public uint modeInfoIdx;
        public uint statusFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_PATH_TARGET_INFO
    {
        public LUID adapterId;
        public uint id;
        public uint modeInfoIdx;
        public uint outputTechnology;
        public uint rotation;
        public uint scaling;
        public DISPLAYCONFIG_RATIONAL refreshRate;
        public uint scanLineOrdering;
        [MarshalAs(UnmanagedType.Bool)]
        public bool targetAvailable;
        public uint statusFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_PATH_INFO
    {
        public DISPLAYCONFIG_PATH_SOURCE_INFO sourceInfo;
        public DISPLAYCONFIG_PATH_TARGET_INFO targetInfo;
        public uint flags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_MODE_INFO
    {
        public uint infoType;
        public uint id;
        public LUID adapterId;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 48)]
        public byte[] modeData;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_DEVICE_INFO_HEADER
    {
        public int type;
        public uint size;
        public LUID adapterId;
        public uint id;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DISPLAYCONFIG_TARGET_DEVICE_NAME
    {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        public uint flags;
        public uint outputTechnology;
        public ushort edidManufactureId;
        public ushort edidProductCodeId;
        public uint connectorInstance;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)]
        public string monitorFriendlyDeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string monitorDevicePath;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO
    {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        public uint value;
        public uint colorEncoding;
        public uint bitsPerColorChannel;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_SET_ADVANCED_COLOR_STATE
    {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        public uint value;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO_2
    {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        public uint value;
        public uint colorEncoding;
        public uint bitsPerColorChannel;
        public uint activeColorMode;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DISPLAYCONFIG_SET_HDR_STATE
    {
        public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
        public uint value;
    }

    [DllImport("user32.dll")]
    private static extern int GetDisplayConfigBufferSizes(uint flags, out uint numPathArrayElements, out uint numModeInfoArrayElements);

    [DllImport("user32.dll")]
    private static extern int QueryDisplayConfig(
        uint flags,
        ref uint numPathArrayElements,
        [Out] DISPLAYCONFIG_PATH_INFO[] pathArray,
        ref uint numModeInfoArrayElements,
        [Out] DISPLAYCONFIG_MODE_INFO[] modeInfoArray,
        IntPtr currentTopologyId);

    [DllImport("user32.dll")]
    private static extern int DisplayConfigGetDeviceInfo(ref DISPLAYCONFIG_TARGET_DEVICE_NAME requestPacket);

    [DllImport("user32.dll")]
    private static extern int DisplayConfigGetDeviceInfo(ref DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO requestPacket);

    [DllImport("user32.dll")]
    private static extern int DisplayConfigGetDeviceInfo(ref DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO_2 requestPacket);

    [DllImport("user32.dll")]
    private static extern int DisplayConfigSetDeviceInfo(ref DISPLAYCONFIG_SET_ADVANCED_COLOR_STATE setPacket);

    [DllImport("user32.dll")]
    private static extern int DisplayConfigSetDeviceInfo(ref DISPLAYCONFIG_SET_HDR_STATE setPacket);

    private static string GetTargetName(LUID adapterId, uint targetId)
    {
        var req = new DISPLAYCONFIG_TARGET_DEVICE_NAME();
        req.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME;
        req.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_TARGET_DEVICE_NAME));
        req.header.adapterId = adapterId;
        req.header.id = targetId;
        if (DisplayConfigGetDeviceInfo(ref req) == ERROR_SUCCESS)
            return req.monitorFriendlyDeviceName ?? "";
        return "";
    }

    private static bool QueryHdrStatus(LUID adapterId, uint targetId, out bool supported, out bool enabled, out string detail)
    {
        supported = false;
        enabled = false;
        detail = "";

        var info2 = new DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO_2();
        info2.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_ADVANCED_COLOR_INFO_2;
        info2.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO_2));
        info2.header.adapterId = adapterId;
        info2.header.id = targetId;
        if (DisplayConfigGetDeviceInfo(ref info2) == ERROR_SUCCESS)
        {
            bool hdrSup = (info2.value & (1u << 4)) != 0;
            bool hdrUserOn = (info2.value & (1u << 5)) != 0;
            bool hdrActive = info2.activeColorMode == 2; // 0=SDR, 1=WCG, 2=HDR
            supported = hdrSup;
            enabled = hdrUserOn || hdrActive;
            detail = string.Format("v2 flags=0x{0:X} mode={1}", info2.value, info2.activeColorMode);
            return true;
        }

        var info1 = new DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO();
        info1.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_ADVANCED_COLOR_INFO;
        info1.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO));
        info1.header.adapterId = adapterId;
        info1.header.id = targetId;
        if (DisplayConfigGetDeviceInfo(ref info1) == ERROR_SUCCESS)
        {
            supported = (info1.value & 1u) != 0;
            enabled = (info1.value & 2u) != 0;
            detail = string.Format("v1 flags=0x{0:X}", info1.value);
            return true;
        }

        return false;
    }

    private static int SetHdrState(LUID adapterId, uint targetId, bool enable)
    {
        var req2 = new DISPLAYCONFIG_SET_HDR_STATE();
        req2.header.type = DISPLAYCONFIG_DEVICE_INFO_SET_HDR_STATE;
        req2.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_SET_HDR_STATE));
        req2.header.adapterId = adapterId;
        req2.header.id = targetId;
        req2.value = enable ? 1u : 0u;
        int rc2 = DisplayConfigSetDeviceInfo(ref req2);
        if (rc2 == ERROR_SUCCESS)
            return ERROR_SUCCESS;

        var req1 = new DISPLAYCONFIG_SET_ADVANCED_COLOR_STATE();
        req1.header.type = DISPLAYCONFIG_DEVICE_INFO_SET_ADVANCED_COLOR_STATE;
        req1.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_SET_ADVANCED_COLOR_STATE));
        req1.header.adapterId = adapterId;
        req1.header.id = targetId;
        req1.value = enable ? 1u : 0u;
        return DisplayConfigSetDeviceInfo(ref req1);
    }

    public static int Main(string[] args)
    {
        string action = args.Length > 0 ? args[0].Trim().ToLowerInvariant() : "status";
        string match = args.Length > 1 ? args[1].Trim() : "LG TV";

        uint pathCount, modeCount;
        int rc = GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, out pathCount, out modeCount);
        if (rc != ERROR_SUCCESS)
        {
            Console.Error.WriteLine("GetDisplayConfigBufferSizes failed: " + rc);
            return 2;
        }

        var paths = new DISPLAYCONFIG_PATH_INFO[pathCount];
        var modes = new DISPLAYCONFIG_MODE_INFO[modeCount];
        rc = QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, ref pathCount, paths, ref modeCount, modes, IntPtr.Zero);
        if (rc != ERROR_SUCCESS)
        {
            Console.Error.WriteLine("QueryDisplayConfig failed: " + rc);
            return 3;
        }

        int chosenIdx = -1;
        int fallbackHdrIdx = -1;
        string chosenName = "";
        bool chosenSupported = false;
        bool chosenEnabled = false;
        string chosenDetail = "";

        for (int i = 0; i < pathCount; i++)
        {
            var t = paths[i].targetInfo;
            string name = GetTargetName(t.adapterId, t.id);
            bool sup, en;
            string det;
            if (!QueryHdrStatus(t.adapterId, t.id, out sup, out en, out det))
                continue;

            if (action == "list")
            {
                Console.WriteLine(string.Format("[{0}] name=\"{1}\" supported={2} enabled={3} ({4})", i, name, sup, en, det));
                continue;
            }

            if (sup && fallbackHdrIdx < 0)
            {
                fallbackHdrIdx = i;
            }

            if (!string.IsNullOrEmpty(match) && name.IndexOf(match, StringComparison.OrdinalIgnoreCase) >= 0)
            {
                chosenIdx = i;
                chosenName = name;
                chosenSupported = sup;
                chosenEnabled = en;
                chosenDetail = det;
                break;
            }
        }

        if (action == "list")
            return 0;

        if (chosenIdx < 0 && fallbackHdrIdx >= 0)
        {
            chosenIdx = fallbackHdrIdx;
            var t = paths[chosenIdx].targetInfo;
            chosenName = GetTargetName(t.adapterId, t.id);
            QueryHdrStatus(t.adapterId, t.id, out chosenSupported, out chosenEnabled, out chosenDetail);
        }

        if (chosenIdx < 0)
        {
            Console.WriteLine("NO_HDR_DISPLAY");
            return 4;
        }

        var target = paths[chosenIdx].targetInfo;
        if (action == "status")
        {
            Console.WriteLine(chosenEnabled ? "ON" : "OFF");
            return 0;
        }
        if (action == "info")
        {
            Console.WriteLine(string.Format("name=\"{0}\" supported={1} enabled={2} ({3})", chosenName, chosenSupported, chosenEnabled, chosenDetail));
            return 0;
        }
        if (action == "on" || action == "off")
        {
            bool want = (action == "on");
            if (!chosenSupported)
            {
                Console.WriteLine("UNSUPPORTED");
                return 5;
            }
            if (chosenEnabled == want)
            {
                Console.WriteLine(want ? "ALREADY_ON" : "ALREADY_OFF");
                return 0;
            }
            int sr = SetHdrState(target.adapterId, target.id, want);
            if (sr != ERROR_SUCCESS)
            {
                Console.Error.WriteLine("SetHdrState failed: " + sr);
                return 6;
            }
            Console.WriteLine(want ? "TURNED_ON" : "TURNED_OFF");
            return 0;
        }

        Console.Error.WriteLine("Usage: win_hdr_ctl.exe [status|info|list|on|off] [monitor_name_substring]");
        return 1;
    }
}
