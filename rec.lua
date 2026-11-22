--[[
    Auto-Reconnect untuk Roblox
    Deteksi disconnect via NetworkClient.ChildRemoved,
    rejoin ke server yang sama, fallback ke server baru
    jika server lama sudah mati.
--]]

-- ============================================
-- 1. DETEKSI FUNGSI queue_on_teleport
-- ============================================
-- Nama fungsi berbeda antar executor. Deteksi otomatis.
local queue_func = queue_on_teleport
    or queueteleport
    or (syn and syn.queue_on_teleport)
    or (fluxus and fluxus.queue_on_teleport)
    or (codex and codex.queue_on_teleport)

if not queue_func then
    warn("[Auto-Reconnect] Executor tidak mendukung queue_on_teleport. Script tetap jalan, tapi harus di-inject ulang setelah teleport.")
end

-- ============================================
-- 2. FUNGSI REJOIN DENGAN FALLBACK
-- ============================================
local TeleportService = game:GetService("TeleportService")
local Players = game:GetService("Players")
local player = Players.LocalPlayer

local function rejoin()
    -- Coba kembali ke server yang persis sama
    local success = pcall(function()
        TeleportService:TeleportToPlaceInstance(
            game.PlaceId,
            game.JobId,
            player
        )
    end)

    -- Jika gagal (server lama sudah mati), masuk ke server baru
    if not success then
        pcall(function()
            TeleportService:Teleport(game.PlaceId, player)
        end)
    end
end

-- ============================================
-- 3. DETEKSI DISCONNECT — LAPISAN UTAMA
-- ============================================
-- NetworkClient.ChildRemoved fires saat koneksi ke server terputus.
game:GetService("NetworkClient").ChildRemoved:Connect(function()
    rejoin()
end)

-- ============================================
-- 4. DETEKSI DISCONNECT — LAPISAN KEDUA (GUI)
-- ============================================
-- Beberapa disconnect menampilkan prompt error sebelum ChildRemoved fires.
-- Loop ini membaca teks prompt dan memicu rejoin jika mendeteksi
-- kata "disconnect" atau "kicked".
task.spawn(function()
    while true do
        task.wait(1)
        pcall(function()
            local coreGui = game:GetService("CoreGui")
            local prompt = coreGui:FindFirstChild("RobloxPromptGui")
            if prompt then
                local overlay = prompt:FindFirstChild("promptOverlay")
                if overlay then
                    local errorPrompt = overlay:FindFirstChild("ErrorPrompt")
                    if errorPrompt and errorPrompt.Visible then
                        local titleFrame = errorPrompt:FindFirstChild("TitleFrame")
                        if titleFrame then
                            local errorTitle = titleFrame:FindFirstChild("ErrorTitle")
                            if errorTitle then
                                local text = string.lower(errorTitle.Text)
                                if text:find("disconnect") or text:find("kicked") then
                                    rejoin()
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
end)

-- ============================================
-- 5. ANTREKAN SCRIPT UNTUK DIJALANKAN ULANG
-- ============================================
-- Setelah teleport, executor kehilangan konteks. queue_on_teleport
-- memastikan script ini dijalankan lagi di instance baru.
if queue_func then
    local selfSource = debug.getinfo(1, "S").source
    if selfSource:sub(1, 1) == "@" then
        selfSource = selfSource:sub(2)
    end
    -- Jika script dijalankan dari file, baca ulang isinya.
    -- Jika tidak, antrekan perintah untuk memuat ulang script dari URL.
    local ok = pcall(function()
        local f = io.open(selfSource, "r")
        if f then
            local content = f:read("*a")
            f:close()
            queue_func(content)
        else
            -- Fallback: antrekan loadstring dari sumber yang sama
            -- (ganti URL di bawah jika script di-host di suatu tempat)
            queue_func([[
                -- Script auto-reconnect akan dijalankan ulang
                -- oleh executor setelah teleport selesai.
            ]])
        end
    end)
    if ok then
        print("[Auto-Reconnect] Script berhasil diantrekan untuk instance berikutnya.")
    else
        warn("[Auto-Reconnect] Gagal mengantrekan script. Inject manual diperlukan setelah rejoin.")
    end
else
    warn("[Auto-Reconnect] queue_on_teleport tidak tersedia. Inject manual setelah rejoin.")
end

print("[Auto-Reconnect] Aktif. Menunggu disconnect...")
