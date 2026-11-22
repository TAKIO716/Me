-- ============================================
-- Auto-Reconnect v2 — Multi-Layer Detection
-- Handle disconnect + kick ke home screen
-- ============================================

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local GuiService = game:GetService("GuiService")
local player = Players.LocalPlayer

-- Fungsi queue_on_teleport (deteksi otomatis)
local queue_func = queue_on_teleport
    or queueteleport
    or (syn and syn.queue_on_teleport)
    or (fluxus and fluxus.queue_on_teleport)
    or (codex and codex.queue_on_teleport)

-- ============================================
-- 1. FUNGSI REJOIN DENGAN FALLBACK
-- ============================================
local isRejoining = false

local function rejoin()
    if isRejoining then return end
    isRejoining = true

    -- Coba kembali ke server yang sama
    local ok = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
    end)

    if not ok then
        -- Server lama sudah mati → masuk server baru di place yang sama
        pcall(function()
            TeleportService:Teleport(game.PlaceId, player)
        end)
    end
end

-- ============================================
-- 2. DETEKSI LAPISAN 1: PROMPT GUI (HOME SCREEN)
-- ============================================
-- Ini yang menangkap kasus lo terlempar ke beranda.
-- Prompt disconnect tetap muncul di CoreGui meskipun lo udah
-- nggak di dalam game session.
task.spawn(function()
    while true do
        task.wait(1)
        pcall(function()
            local promptGui = game:GetService("CoreGui"):FindFirstChild("RobloxPromptGui")
            if not promptGui then return end

            local overlay = promptGui:FindFirstChild("promptOverlay")
            if not overlay then return end

            -- Pantau ErrorTitle yang muncul belakangan
            overlay.DescendantAdded:Connect(function(desc)
                if desc.Name == "ErrorTitle" then
                    desc:GetPropertyChangedSignal("Text"):Connect(function()
                        local text = string.lower(desc.Text)
                        if text:find("disconnect")
                            or text:find("connection")
                            or text:find("lost")
                            or text:find("kicked")
                        then
                            rejoin()
                        end
                    end)
                end
            end)

            -- Cek juga jika ErrorTitle sudah ada dari awal
            local errorPrompt = overlay:FindFirstChild("ErrorPrompt")
            if errorPrompt then
                local titleFrame = errorPrompt:FindFirstChild("TitleFrame")
                if titleFrame then
                    local errorTitle = titleFrame:FindFirstChild("ErrorTitle")
                    if errorTitle and errorTitle.Visible then
                        local text = string.lower(errorTitle.Text)
                        if text:find("disconnect")
                            or text:find("connection")
                            or text:find("lost")
                            or text:find("kicked")
                        then
                            rejoin()
                        end
                    end
                end
            end
        end)
    end
end)

-- ============================================
-- 3. DETEKSI LAPISAN 2: GuiService.ErrorMessageChanged
-- ============================================
-- Ini fires saat Roblox menampilkan pesan error sistem,
-- termasuk beberapa kasus yang nggak lewat RobloxPromptGui.
GuiService.ErrorMessageChanged:Connect(function()
    rejoin()
end)

-- ============================================
-- 4. DETEKSI LAPISAN 3: NetworkClient.ChildRemoved
-- ============================================
-- Tetap dipertahankan untuk disconnect murni di level jaringan.
game:GetService("NetworkClient").ChildRemoved:Connect(function()
    rejoin()
end)

-- ============================================
-- 5. PERSISTENSI: QUEUE SCRIPT SETELAH TELEPORT
-- ============================================
if queue_func then
    local selfSource = debug.getinfo(1, "S").source
    if selfSource:sub(1, 1) == "@" then
        selfSource = selfSource:sub(2)
    end

    local ok = pcall(function()
        local f = io.open(selfSource, "r")
        if f then
            local content = f:read("*a")
            f:close()
            queue_func(content)
            print("[Auto-Reconnect] Script diantrekan untuk instance berikutnya.")
        else
            warn("[Auto-Reconnect] File script tidak ditemukan. Inject manual setelah rejoin.")
        end
    end)

    if not ok then
        warn("[Auto-Reconnect] Gagal mengantrekan script.")
    end
else
    warn("[Auto-Reconnect] queue_on_teleport tidak tersedia. Inject manual setelah rejoin.")
end

print("[Auto-Reconnect v2] Aktif. Memantau prompt GUI, GuiService, dan NetworkClient.")
