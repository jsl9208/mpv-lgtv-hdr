using System;
using System.Diagnostics;
using System.IO;

internal static class LgTvVrrInfo
{
    public static void Main(string[] args)
    {
        string lgtvCli = @"C:\Program Files\LGTV Companion\LGTVcli.exe";
        string device = "Device1";

        try
        {
            string appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            string confPath = Path.Combine(appData, @"mpv\script-opts\lgtv_hdr_auto.conf");
            if (File.Exists(confPath))
            {
                foreach (string rawLine in File.ReadAllLines(confPath))
                {
                    string line = rawLine.Trim();
                    if (line.Length == 0 || line.StartsWith("#")) continue;
                    int eq = line.IndexOf('=');
                    if (eq <= 0) continue;
                    string key = line.Substring(0, eq).Trim();
                    string val = line.Substring(eq + 1).Trim();
                    if (val.Length == 0) continue;
                    if (string.Equals(key, "lgtv_cli", StringComparison.OrdinalIgnoreCase))
                        lgtvCli = val;
                    else if (string.Equals(key, "tv_device", StringComparison.OrdinalIgnoreCase))
                        device = val;
                }
            }
        }
        catch
        {
            // Fall back to defaults if config cannot be read
        }

        if (!File.Exists(lgtvCli))
            return;

        string cliArgs = "-freesyncinfo " + QuoteArg(device);
        if (args.Length > 0 && string.Equals(args[0], "close", StringComparison.OrdinalIgnoreCase))
        {
            cliArgs = "-close_app com.webos.app.tvhotkey " + QuoteArg(device);
        }

        try
        {
            var psi = new ProcessStartInfo
            {
                FileName = lgtvCli,
                Arguments = cliArgs,
                UseShellExecute = false,
                CreateNoWindow = true,
                WindowStyle = ProcessWindowStyle.Hidden
            };
            Process.Start(psi);
        }
        catch
        {
        }
    }

    private static string QuoteArg(string s)
    {
        if (string.IsNullOrEmpty(s)) return "\"\"";
        return s.IndexOf(' ') >= 0 ? "\"" + s + "\"" : s;
    }
}
