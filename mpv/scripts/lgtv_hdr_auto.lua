-- lgtv_hdr_auto.lua
-- 根据真实解码的视频流自动联动 Windows HDR 与 LG 电视 HDR 动态色调映射（DTM / HGiG）：
--   1. 检测到真 HDR 流（PQ / HLG / Dolby Vision）：
--      - 若启用了 manage_windows_hdr 且目标显示器当前未开 Windows HDR，则自动打开 Windows HDR
--        （使用 Win11 24H2+ 独立 HDR API，不影响 ACM/WCG）
--      - 等待电视完成 HDMI HDR 握手后，通过 LGTVcli 切换 LG 电视为动态色调映射（默认 on）
--   2. 退出 mpv、停止播放（idle）或切到 SDR 视频时：
--      - 先恢复 LG 电视为默认模式（默认 HGIG，确保电视此时仍处于 HDR 信号下）
--      - 若本次是由本脚本打开的 Windows HDR，再自动关闭还原（原本就开着则不动）

local mp = require("mp")
local msg = require("mp.msg")
local utils = require("mp.utils")
local options = require("mp.options")

local opts = {
    lgtv_cli = [[C:\Program Files\LGTV Companion\LGTVcli.exe]],
    tv_device = "Device1",
    monitor_match = "LG TV",
    hdr_dtm_mode = "on",
    restore_dtm_mode = "HGIG",
    delay_after_win_hdr_on = 2.5,
    delay_when_already_hdr = 0.6,
    manage_windows_hdr = true,
    show_osd = true,
    win_hdr_ctl = "",
}

options.read_options(opts, "lgtv_hdr_auto")

local function resolve_win_hdr_ctl()
    if opts.win_hdr_ctl and opts.win_hdr_ctl ~= "" then
        return opts.win_hdr_ctl
    end
    local local_path = mp.command_native({ "expand-path", "~~/tools/win_hdr_ctl.exe" })
    if local_path and utils.file_info(local_path) then
        return local_path
    end
    local appdata = os.getenv("APPDATA")
    if appdata and appdata ~= "" then
        local fallback = appdata .. [[\mpv\tools\win_hdr_ctl.exe]]
        if utils.file_info(fallback) then
            return fallback
        end
    end
    return local_path or ""
end

local WIN_HDR_CTL = resolve_win_hdr_ctl()

local hdr_active = false
local leaving_hdr = false
local we_enabled_win_hdr = false
local we_set_dtm = false
local shutting_down = false
local generation = 0

local probe_timer = nil
local dtm_timer = nil

local function cancel_timers()
    if probe_timer then
        probe_timer:kill()
        probe_timer = nil
    end
    if dtm_timer then
        dtm_timer:kill()
        dtm_timer = nil
    end
end

local function trim(s)
    if not s then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function run_win_hdr(action, sync, cb)
    if not opts.manage_windows_hdr or WIN_HDR_CTL == "" then
        if cb then cb({ status = -1, stdout = "DISABLED" }) end
        return nil
    end
    local cmd = {
        name = "subprocess",
        args = { WIN_HDR_CTL, action, opts.monitor_match },
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
    }
    if sync then
        local res = mp.command_native(cmd)
        if cb then cb(res) end
        return res
    else
        mp.command_native_async(cmd, function(success, res, err)
            if cb then cb(res, success, err) end
        end)
    end
end

local function run_lgtv_dtm(mode, sync, cb)
    if not opts.lgtv_cli or opts.lgtv_cli == "" then
        if cb then cb({ status = -1, stdout = "DISABLED" }) end
        return nil
    end
    local cmd = {
        name = "subprocess",
        args = { opts.lgtv_cli, "-hdrDynamicTonemapping", mode, opts.tv_device },
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
    }
    if sync then
        local res = mp.command_native(cmd)
        if cb then cb(res) end
        return res
    else
        mp.command_native_async(cmd, function(success, res, err)
            if cb then cb(res, success, err) end
        end)
    end
end

local function classify_video()
    local gamma = mp.get_property("video-params/gamma")
    local cm = mp.get_property("video-params/colormatrix")
    if not gamma and not cm then
        return nil
    end
    if gamma == "pq" or gamma == "hlg" or cm == "dolbyvision" then
        return "hdr"
    end
    return "sdr"
end

local function schedule_dtm_on(my_gen, turned_on)
    local delay = turned_on and opts.delay_after_win_hdr_on or opts.delay_when_already_hdr
    dtm_timer = mp.add_timeout(delay, function()
        dtm_timer = nil
        if shutting_down or my_gen ~= generation or not hdr_active then
            return
        end
        we_set_dtm = true
        msg.info("Switching LG TV (" .. opts.tv_device .. ") HDR Dynamic Tone Mapping -> " .. opts.hdr_dtm_mode)
        run_lgtv_dtm(opts.hdr_dtm_mode, false, function(lres)
            if lres and lres.status == 0 then
                if opts.show_osd then
                    local label = turned_on and "HDR：已开启系统 HDR & LG 动态映射" or "HDR：已切换 LG 动态映射"
                    mp.osd_message(label, 2.5)
                end
            else
                msg.warn("LGTVcli DTM switch returned status=" .. tostring(lres and lres.status))
            end
        end)
    end)
end

local function enter_hdr()
    if hdr_active or shutting_down then
        return
    end
    hdr_active = true
    leaving_hdr = false
    generation = generation + 1
    local my_gen = generation
    msg.info("HDR video detected (win_hdr_ctl=" .. WIN_HDR_CTL .. ")")

    if not opts.manage_windows_hdr then
        schedule_dtm_on(my_gen, false)
        return
    end

    run_win_hdr("on", false, function(res)
        local out = trim(res and res.stdout or "")
        local turned_on = (out == "TURNED_ON")
        if turned_on then
            we_enabled_win_hdr = true
            msg.info("Windows HDR turned ON by script")
        else
            msg.info("Windows HDR status: " .. (out ~= "" and out or "unknown"))
        end

        if shutting_down or my_gen ~= generation or not hdr_active then
            if we_enabled_win_hdr and not shutting_down then
                run_win_hdr("off", false, function()
                    we_enabled_win_hdr = false
                end)
            end
            return
        end

        schedule_dtm_on(my_gen, turned_on)
    end)
end

local function leave_hdr_async(reason)
    if leaving_hdr or shutting_down then
        return
    end
    if not hdr_active and not we_set_dtm and not we_enabled_win_hdr then
        return
    end
    hdr_active = false
    leaving_hdr = true
    generation = generation + 1
    local my_gen = generation
    cancel_timers()
    msg.info("Leaving HDR (" .. reason .. "); restoring LG " .. opts.restore_dtm_mode .. " and Windows HDR state")

    local function finish_win_hdr()
        if we_enabled_win_hdr and not shutting_down and my_gen == generation and not hdr_active then
            run_win_hdr("off", false, function()
                we_enabled_win_hdr = false
                leaving_hdr = false
            end)
        else
            leaving_hdr = false
        end
    end

    if we_set_dtm then
        run_lgtv_dtm(opts.restore_dtm_mode, false, function()
            we_set_dtm = false
            finish_win_hdr()
        end)
    else
        finish_win_hdr()
    end
end

local function schedule_check()
    if shutting_down then
        return
    end
    if probe_timer then
        probe_timer:kill()
        probe_timer = nil
    end
    probe_timer = mp.add_timeout(0.25, function()
        probe_timer = nil
        if shutting_down then
            return
        end
        local kind = classify_video()
        if kind == "hdr" then
            enter_hdr()
        elseif kind == "sdr" then
            -- 仅在明确切到 SDR 视频时还原；连播间隙 nil 不触发闪烁
            if hdr_active then
                leave_hdr_async("switched to SDR")
            end
        end
    end)
end

mp.observe_property("video-params/gamma", "string", schedule_check)
mp.observe_property("video-params/colormatrix", "string", schedule_check)
mp.observe_property("idle-active", "bool", function(_, idle)
    if idle and (hdr_active or we_set_dtm or we_enabled_win_hdr) then
        leave_hdr_async("idle")
    end
end)

mp.register_event("shutdown", function()
    shutting_down = true
    hdr_active = false
    leaving_hdr = true
    generation = generation + 1
    cancel_timers()

    if we_set_dtm then
        we_set_dtm = false
        msg.info("Shutdown: restoring LG TV (" .. opts.tv_device .. ") HDR Dynamic Tone Mapping -> " .. opts.restore_dtm_mode)
        run_lgtv_dtm(opts.restore_dtm_mode, true)
    end
    if we_enabled_win_hdr then
        we_enabled_win_hdr = false
        msg.info("Shutdown: restoring Windows HDR -> OFF")
        run_win_hdr("off", true)
    end
end)
