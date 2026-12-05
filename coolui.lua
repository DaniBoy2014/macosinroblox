local RunService = game:GetService("RunService")
local Playersvar = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui") 

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local camera = workspace.CurrentCamera

local character = player.Character or player.CharacterAdded:Wait()
local rootPart = character:WaitForChild("HumanoidRootPart")
local slap = nil
function findslap()
	local function searchForEvent(parent)
		for _, v in ipairs(parent:GetDescendants()) do
			if v.Name == "Event" and v:IsA("RemoteEvent") then
				return v.Parent
			end
		end
		return nil
	end

	-- Priority 1: Check LocalPlayer
	local localPlr = game.Players.LocalPlayer
	local slaptool = searchForEvent(localPlr.Character or localPlr.CharacterAdded:Wait()) or searchForEvent(localPlr.Backpack)

	if slaptool then return slaptool end

	-- Priority 2: Game-specific check (Silver Slap Giver)
	if game.PlaceId == 122892536380985 then
		local giver = workspace:FindFirstChild("GearGivers") and workspace.GearGivers:FindFirstChild("SilverSlapGiver")
		if giver then
			firetouchinterest(giver.MainPart, localPlr.Character.HumanoidRootPart, 1)
			task.wait(0.1)
			firetouchinterest(giver.MainPart, localPlr.Character.HumanoidRootPart, 0)
			task.wait(0.5) -- Wait for tool to be given
			slaptool = searchForEvent(localPlr.Backpack)
			if slaptool then return slaptool end
		end
	end

	-- Priority 3: "Steal" from other players
	for _, otherPlr in ipairs(game.Players:GetPlayers()) do
		if otherPlr ~= localPlr and otherPlr.Character then
			slaptool = searchForEvent(otherPlr.Character) or searchForEvent(otherPlr.Backpack)
			if slaptool then
				return slaptool
			end
		end
	end

	return nil
end

function hit(plr)
	local args = {
		"slash",
		game:GetService("Players"):WaitForChild(plr.Name).Character,
		Vector3.new(8,4,8)
	}
	task.spawn(function()
		slap.Event:FireServer(unpack(args))
	end)
end

function hardhit(plr)
	local args = {
		"slash",
		game:GetService("Players"):WaitForChild(plr.Name).Character,
		Vector3.new(50,50,50)
	}
	task.spawn(function()
		slap.Event:FireServer(unpack(args))
	end)
end

-- ==========================================
-- ASSET HOSTING
-- Everything the script downloads lives in one GitHub repo (upload the
-- coolui-github folder). Change these two lines if your repo or branch
-- name is different. Each download falls back to its old source if the
-- repo doesn't have the file yet.
-- ==========================================
-- Real's getcustomasset fails ("Failed to publish asset file") for any
-- path of 47 characters or more (seen Dec 2026), which hits long song names
-- and their covers. Such a file is loaded from a short copy instead, in
-- coolui_assets/s, named from its path and size.
local MAC_SHORT_FOLDER = "coolui_assets/s"
local function macCustomAsset(path)
	local ok, asset = pcall(getcustomasset, path)
	if ok then
		return asset
	end
	local data = isfile(path) and readfile(path) or nil
	if #path < 40 or type(data) ~= "string" then
		error(asset, 0)
	end
	local hash = 5381
	local key = path .. "|" .. #data
	for i = 1, #key do
		hash = (hash * 33 + string.byte(key, i)) % 4294967296
	end
	local short = string.format("%s/%08x.%s", MAC_SHORT_FOLDER, hash, (path:match("%.(%w+)$") or "bin"):lower())
	if not isfile(short) then
		if not isfolder("coolui_assets") then
			makefolder("coolui_assets")
		end
		if not isfolder(MAC_SHORT_FOLDER) then
			makefolder(MAC_SHORT_FOLDER)
		end
		writefile(short, data)
	end
	return getcustomasset(short)
end
-- (the copies are made again as needed, so each start begins with none)
pcall(function()
	if isfolder(MAC_SHORT_FOLDER) then
		delfolder(MAC_SHORT_FOLDER)
	end
end)

local ASSET_REPO = "DaniBoy2014/macosinroblox"
local ASSET_BRANCH = "main"
local ASSET_BASE_URL = "https://raw.githubusercontent.com/" .. ASSET_REPO .. "/" .. ASSET_BRANCH .. "/assets/"

-- Downloads from the first URL that returns a real file (GitHub answers a
-- missing file with a tiny "404: Not Found" page, which is skipped). For a
-- few minutes after a file is added to the repo, GitHub's cache can keep
-- answering "404" for it, so GitHub links get a second try with a query
-- string on the end, which the cache doesn't have yet.
local function downloadAsset(urls, minBytes)
	local lastProblem
	local tries = table.clone(urls)
	for _, url in ipairs(urls) do
		if url:find("raw.githubusercontent.com", 1, true) and not url:find("?", 1, true) then
			table.insert(tries, url .. "?v=" .. os.time())
		end
	end
	for _, url in ipairs(tries) do
		local ok, data = pcall(function()
			return game:HttpGet(url)
		end)
		if ok and type(data) == "string" and #data >= (minBytes or 1024) then
			return data
		end
		lastProblem = if ok then string.format("%s returned %d bytes", url, #tostring(data)) else tostring(data)
	end
	error("download failed: " .. tostring(lastProblem))
end

-- ==========================================
-- MUSIC PLAYER (replaces the dead ENJOY library)
-- Downloads each mp3 once, caches it in the executor
-- workspace, and plays it through a local Sound.
-- ==========================================
local MUSIC_FOLDER = "coolui_music"
local MUSIC_BACKUP_URL = "https://raw.githubusercontent.com/DaniBoy2014/music/refs/heads/main/"
local activeSounds = {}
local musicEnabled = true

-- `force`: download it again even if it's saved (Redownload). The saved file
-- is only replaced once the new one has arrived.
local function getMusicAsset(fileName, force)
	local path = MUSIC_FOLDER .. "/" .. fileName
	if force or not isfile(path) then
		local data = downloadAsset({ASSET_BASE_URL .. "music/" .. fileName, MUSIC_BACKUP_URL .. fileName})
		if not isfolder(MUSIC_FOLDER) then
			makefolder(MUSIC_FOLDER)
		end
		writefile(path, data)
	end
	return macCustomAsset(path)
end

local function playMusic(fileName, volume, looped)
	if not musicEnabled then return nil end
	local ok, assetId = pcall(getMusicAsset, fileName)
	if not ok then
		warn("[coolui] couldn't load " .. fileName .. ": " .. tostring(assetId))
		return nil
	end
	-- The UI may have closed while we were downloading
	if not musicEnabled then return nil end

	local sound = Instance.new("Sound")
	sound.Name = "coolui_" .. fileName
	sound.SoundId = assetId
	sound.Volume = volume or 1
	sound.Looped = looped == true
	sound.Parent = game:GetService("SoundService")
	sound:Play()
	table.insert(activeSounds, sound)
	return sound
end

-- fadeTime (optional): fade the volume out over this many seconds first
local function stopMusic(fadeTime)
	musicEnabled = false
	local function stopSound(sound, destroyAfter)
		if not sound.Parent then return end
		if fadeTime and fadeTime > 0 and sound.IsPlaying then
			local fade = TweenService:Create(sound, TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Volume = 0})
			fade.Completed:Once(function()
				sound:Stop()
				if destroyAfter then sound:Destroy() end
			end)
			fade:Play()
		else
			sound:Stop()
			if destroyAfter then sound:Destroy() end
		end
	end
	for _, sound in ipairs(activeSounds) do
		stopSound(sound, true)
	end
	table.clear(activeSounds)
	-- Studio copy of the shop music: stop it but keep the instance
	local shopmusic = game.SoundService:FindFirstChild("shopmusic")
	if shopmusic then
		stopSound(shopmusic, false)
	end
end

-- Warm the cache in the background so the sounds are ready on cue
task.spawn(function()
	pcall(getMusicAsset, "loadingsuccess.mp3")
	pcall(getMusicAsset, "shopmusic.mp3")
end)

-- ==========================================
-- 1. SAVE STATE & ANCHOR PLAYER
-- ==========================================
rootPart.Anchored = true

-- Anti-AFK: Roblox kicks after 20 minutes without input, which would end
-- macOS for anyone who leaves it open. Whenever Roblox reports the player
-- idle (every 2 minutes or so), a virtual right click resets the timer.
-- It's switched off again when the script ends. That click reaches buttons
-- like a real one, so right-click menus (the desktop's, Finder's) and
-- Safari's page ignore a right click for a second after it (macAntiAfk).
local macAntiAfk = {clickedAt = -math.huge}
macAntiAfk.connection = player.Idled:Connect(function()
	pcall(function()
		local VirtualUser = game:GetService("VirtualUser")
		VirtualUser:CaptureController()
		macAntiAfk.clickedAt = os.clock()
		VirtualUser:ClickButton2(Vector2.zero)
	end)
end)
-- True just after the anti-AFK's virtual right click (it isn't the user's)
function macAntiAfk.justClicked()
	return os.clock() - macAntiAfk.clickedAt < 1
end

local tempfolder = Instance.new("Folder")
tempfolder.Name = "Temp"
tempfolder.Parent = game.ReplicatedStorage

local originalLighting = {
	Ambient = game.Lighting.Ambient,
	Brightness = game.Lighting.Brightness,
	ColorShift_Bottom = game.Lighting.ColorShift_Bottom,
	ColorShift_Top = game.Lighting.ColorShift_Top,
	EnvironmentDiffuseScale = game.Lighting.EnvironmentDiffuseScale,
	EnvironmentSpecularScale = game.Lighting.EnvironmentSpecularScale,
	OutdoorAmbient = game.Lighting.OutdoorAmbient,
	ClockTime = game.Lighting.ClockTime,
	GeographicLatitude = game.Lighting.GeographicLatitude,
	ExposureCompensation = game.Lighting.ExposureCompensation,
	FogColor = game.Lighting.FogColor,
	FogEnd = game.Lighting.FogEnd,
	FogStart = game.Lighting.FogStart
}

local storedSoundVolumes = {}

-- Look through Workspace and SoundService for playing sounds
local containersToCheck = {workspace, game:GetService("SoundService")}

for _, container in ipairs(containersToCheck) do
	for _, instance in ipairs(container:GetDescendants()) do
		if instance:IsA("Sound") then
			-- Save the original volume to the dictionary
			storedSoundVolumes[instance] = instance.Volume
			-- Mute it
			instance.Volume = 0
		end
	end
end

local oldSky = game.Lighting:FindFirstChildOfClass("Sky")
if oldSky then
	oldSky.Parent = tempfolder
end

-- The game's own haze, clouds and screen effects would tint the scene
-- differently in every game (and the desktop's Liquid Glass is matched to the
-- plain scene), so they're switched off until the end
local oldAtmosphere = game.Lighting:FindFirstChildOfClass("Atmosphere")
if oldAtmosphere then
	oldAtmosphere.Parent = tempfolder
end
local disabledEffects = {}
for _, container in {game.Lighting, workspace.CurrentCamera, workspace.Terrain} do
	for _, effect in container:GetChildren() do
		if (effect:IsA("PostEffect") or effect:IsA("Clouds")) and effect.Enabled then
			effect.Enabled = false
			table.insert(disabledEffects, effect)
		end
	end
end

-- ==========================================
-- 2. CLEAR WORKSPACE & SETUP SCENE
-- ==========================================
for _, v in workspace:GetChildren() do
	if not v:IsA("Camera") and not v:IsA("Terrain") and not Players:GetPlayerFromCharacter(v) then
		task.spawn(function()
			v.Parent = tempfolder
		end)
	end
end

local campart = Instance.new("Part")
campart.Name = "CamPart"
campart.Reflectance = 0
campart.Color = Color3.fromRGB(163, 162, 165)
campart.Anchored = true
campart.Locked = false
campart.Size = Vector3.new(3, 3, 3)
campart.CanCollide = true
campart.Transparency = 1
campart.CFrame = CFrame.new(97.413063, 53.2785454, 52.6675339, 0.92602092, -0.0913926959, -0.366241306, 0.047168836, 0.990658641, -0.12794745, 0.374513596, 0.101206839, 0.921681464)
campart.Parent = workspace

local sky = Instance.new("Sky")
sky.SkyboxBk, sky.SkyboxDn, sky.SkyboxFt = "rbxassetid://792209302", "rbxassetid://792208824", "rbxassetid://792209541"
sky.SkyboxLf, sky.SkyboxRt, sky.SkyboxUp = "rbxassetid://792208652", "rbxassetid://792209063", "rbxassetid://792209747"
sky.Parent = game.Lighting

local bloom = Instance.new("BloomEffect")
bloom.Intensity, bloom.Size, bloom.Threshold = 0.5, 56, 0.2
bloom.Parent = game.Lighting

local blur = Instance.new("BlurEffect")
blur.Size = 8
blur.Parent = game.Lighting

local correction = Instance.new("ColorCorrectionEffect")
correction.Brightness, correction.Contrast, correction.Saturation = 0.07, 0.21, -0.2
correction.Parent = game.Lighting

local sunrays = Instance.new("SunRaysEffect")
sunrays.Intensity, sunrays.Spread = 0.05, 1
sunrays.Parent = game.Lighting

game.Lighting.Ambient = Color3.fromRGB(70, 70, 70)
game.Lighting.Brightness = 3
game.Lighting.ColorShift_Bottom = Color3.fromRGB(0, 0, 0)
game.Lighting.ColorShift_Top = Color3.fromRGB(0, 0, 0)
game.Lighting.EnvironmentDiffuseScale = 1
game.Lighting.EnvironmentSpecularScale = 1
game.Lighting.OutdoorAmbient = Color3.fromRGB(70, 70, 70)
game.Lighting.ClockTime = 14.5
game.Lighting.ExposureCompensation = 0.1
game.Lighting.FogColor = Color3.fromRGB(255, 255, 255)
game.Lighting.FogEnd = 100000
game.Lighting.FogStart = 0

-- ==========================================
-- 3. SETUP GUI (HIDE OLD & CREATE NEW)
-- ==========================================
local storedGuiStates = {}
for _, gui in player.PlayerGui:GetChildren() do
	if gui:IsA("ScreenGui") then
		storedGuiStates[gui] = gui.Enabled 
		gui.Enabled = false 
	end
end

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
end)

-- Roblox's own buttons in the top-left corner (its menu, chat and voice):
-- System Settings > Roblox can hide them while macOS is up. Only the buttons
-- go: Esc, / and Roblox's other keys keep working, so Esc still opens
-- Roblox's menu (Leave, Respawn) even if macOS breaks. They come back when
-- the setting is turned off, while macOS sleeps and when it shuts down.
local macTopBar = {hidden = false, watch = nil}
function macTopBar.set(hidden)
	macTopBar.hidden = hidden == true
	if macTopBar.watch then
		macTopBar.watch:Disconnect()
		macTopBar.watch = nil
	end
	local ok = pcall(function()
		local app = game:GetService("CoreGui"):FindFirstChild("TopBarApp")
		local topBar = app and app:FindFirstChild("TopBarApp")
		if not (topBar and topBar:IsA("LayerCollector")) then
			error("no top bar")
		end
		topBar.Enabled = not macTopBar.hidden
		if macTopBar.hidden then
			-- (Roblox turns it back on now and then)
			macTopBar.watch = topBar:GetPropertyChangedSignal("Enabled"):Connect(function()
				if macTopBar.hidden and topBar.Enabled then
					topBar.Enabled = false
				end
			end)
		end
	end)
	if not ok then
		-- An older top bar: Roblox's own switch for it (Esc still works)
		pcall(function()
			StarterGui:SetCore("TopbarEnabled", not macTopBar.hidden)
		end)
	end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Parent = player:WaitForChild("PlayerGui")
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
-- Stay on top of the game's own GUIs, which come back while the goodbye screen is still up
ScreenGui.DisplayOrder = 1000

local LoadingFrame = Instance.new("Frame", ScreenGui)
LoadingFrame.Name = "LoadingFrame"
LoadingFrame.AnchorPoint = Vector2.new(0.5, 0.5)
LoadingFrame.BackgroundTransparency = 1
LoadingFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
LoadingFrame.Size = UDim2.new(1, 0, 1, 0)
LoadingFrame.ZIndex = 8

local background = Instance.new("ImageLabel", LoadingFrame)
background.Name = "background"
background.AnchorPoint = Vector2.new(0.5, 0.5)
background.BackgroundTransparency = 1
background.Position = UDim2.new(0.5, 0, 0.5, 0)
background.Size = UDim2.new(1, 0, 1, 0)
background.Image = "rbxassetid://91999160841553"
background.ImageColor3 = Color3.fromRGB(85, 96, 255)
background.ImageTransparency = 1 

local Spinner = Instance.new("ImageLabel", LoadingFrame)
Spinner.Name = "Spinner"
Spinner.AnchorPoint = Vector2.new(0.5, 0.5)
Spinner.BackgroundTransparency = 1
Spinner.Position = UDim2.new(0.5, 0, 0.5, 0)
Spinner.Size = UDim2.new(0, 40, 0, 40)
Spinner.ZIndex = 4
Spinner.Image = "rbxassetid://10723433935"
Spinner.ImageTransparency = 1 

local link = Instance.new("Frame", LoadingFrame)
link.Name = "link"
link.AnchorPoint = Vector2.new(0.5, 0.5)
link.BackgroundTransparency = 1
link.Position = UDim2.new(0.5, 0, 0.5, 0)
link.Visible = false

local Description = Instance.new("TextLabel", link)
Description.Name = "Description"
Description.AnchorPoint = Vector2.new(0.5, 0.5)
Description.BackgroundTransparency = 1
Description.Position = UDim2.new(0.5, 0, 0.621, 0)
Description.Size = UDim2.new(0, 454, 0, 52)
Description.ZIndex = 2
Description.Font = Enum.Font.Unknown
Description.LineHeight = 1.100
Description.RichText = true
Description.Text = '<font color="rgb(54, 61, 162)">Lithora Studios</font>'
Description.TextColor3 = Color3.fromRGB(255, 255, 255)
Description.TextSize = 14.000
Description.TextWrapped = true
Description.TextTransparency = 1 

-- ==========================================
-- EXACT INJECTION FROM new_gui.txt
-- ==========================================
local Onboarding = Instance.new("Frame")
local Installment = Instance.new("ImageLabel")
local Studio = Instance.new("ImageLabel")
local add = Instance.new("ImageButton")
local TextLabel = Instance.new("TextLabel")
local Price = Instance.new("TextLabel")
local Header = Instance.new("TextLabel")
local Included = Instance.new("TextLabel")
local backgroundgradient = Instance.new("ImageLabel")
local Header_2 = Instance.new("TextLabel")
local Header_3 = Instance.new("TextLabel")
local close = Instance.new("TextButton")
local ShadowImage = Instance.new("ImageLabel")
local UIScale = Instance.new("UIScale")

-- ==========================================
-- WINDOW POP ANIMATION
-- Each window's rounded background is moved onto a "host" image that also
-- clips the window's contents. Only the host (and the shadow) are resized,
-- so the text and buttons never squish; they're revealed as the host grows.
-- The host can stretch past full size and settle back for a springy pop.
-- Opening: a thin line pops out on X, then the window pops open on Y.
-- Closing: the reverse (Y collapses to a line, then X).
-- ==========================================
local POP_LINE_HEIGHT = 4
local popXOpenInfo = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local popYOpenInfo = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local popYCloseInfo = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local popXCloseInfo = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local popWindows = {}

local function makePopWindow(panel, shadow)
	local fullW, fullH = panel.Size.X.Offset, panel.Size.Y.Offset
	local shadowFull = shadow.Size

	local host = Instance.new("ImageLabel")
	host.Name = panel.Name .. "Host"
	host.BackgroundTransparency = 1
	host.Image = panel.Image
	host.ImageColor3 = panel.ImageColor3
	host.ScaleType = panel.ScaleType
	host.SliceCenter = panel.SliceCenter
	host.ClipsDescendants = true
	host.AnchorPoint = panel.AnchorPoint
	host.Position = panel.Position
	host.ZIndex = panel.ZIndex
	host.Parent = panel.Parent

	-- The host draws the background now; the panel just carries the contents
	panel.ImageTransparency = 1
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Parent = host

	local window = {
		host = host,
		shadow = shadow,
		x = Instance.new("NumberValue"), -- 0 = closed, 1 = full width (overshoots past 1)
		y = Instance.new("NumberValue"), -- 0 = thin line, 1 = full height (overshoots past 1)
	}
	local function apply()
		local sx, sy = math.max(window.x.Value, 0), math.max(window.y.Value, 0)
		host.Size = UDim2.fromOffset(fullW * sx, POP_LINE_HEIGHT + (fullH - POP_LINE_HEIGHT) * sy)
		shadow.Size = UDim2.new(shadowFull.X.Scale * sx, shadowFull.X.Offset * sx, shadowFull.Y.Scale * sy, shadowFull.Y.Offset * sy)
	end
	window.x.Changed:Connect(apply)
	window.y.Changed:Connect(apply)
	apply()
	table.insert(popWindows, window)
	return window
end

local function tweenWindows(windows, axis, info, target)
	for _, window in ipairs(windows) do
		TweenService:Create(window[axis], info, {Value = target}):Play()
	end
	task.wait(info.Time)
end

-- Pops the windows closed: Y collapses to a line, then the line shrinks on X
local function popClose(windows)
	tweenWindows(windows, "y", popYCloseInfo, 0)
	tweenWindows(windows, "x", popXCloseInfo, 0)
end

Onboarding.Name = "Onboarding"
Onboarding.Parent = ScreenGui
Onboarding.AnchorPoint = Vector2.new(0.5, 0.5)
Onboarding.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Onboarding.BackgroundTransparency = 1.000
Onboarding.BorderColor3 = Color3.fromRGB(0, 0, 0)
Onboarding.BorderSizePixel = 0
Onboarding.Position = UDim2.new(0.5, 0, 0.5, 0)
Onboarding.Size = UDim2.new(0, 431, 0, 442)
Onboarding.Visible = false -- Hidden initially

Installment.Name = "Installment"
Installment.Parent = Onboarding
Installment.AnchorPoint = Vector2.new(0.5, 0.5)
Installment.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Installment.BackgroundTransparency = 1.000
Installment.BorderColor3 = Color3.fromRGB(0, 0, 0)
Installment.BorderSizePixel = 0
Installment.Position = UDim2.new(0.222,0,0.495)
Installment.Size = UDim2.new(0, 307, 0, 442) -- fixed size; its pop window host does the open/close animation
Installment.ZIndex = 3
Installment.Image = "rbxassetid://99562943404134"
Installment.ImageColor3 = Color3.fromRGB(16, 18, 22)
Installment.ScaleType = Enum.ScaleType.Slice
Installment.SliceCenter = Rect.new(366, 520, 658, 520)

Studio.Name = "Studio"
Studio.Parent = Installment
Studio.AnchorPoint = Vector2.new(0.5, 0.5)
Studio.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Studio.BackgroundTransparency = 1.000
Studio.BorderColor3 = Color3.fromRGB(0, 0, 0)
Studio.BorderSizePixel = 0
Studio.Position = UDim2.new(0.5, 0, 0.777371049, 0)
Studio.Size = UDim2.new(0, 197, 0, 19)
Studio.Image = "rbxassetid://117785155287319"
Studio.ImageTransparency = 0.500
Studio.ScaleType = Enum.ScaleType.Crop

add.Name = "add"
add.Parent = Installment
add.Active = false
add.AnchorPoint = Vector2.new(0.5, 0.5)
add.BackgroundColor3 = Color3.fromRGB(0, 76, 255)
add.BackgroundTransparency = 1.000
add.BorderColor3 = Color3.fromRGB(0, 0, 0)
add.BorderSizePixel = 0
add.Position = UDim2.new(0.5, 0, 0.86152488, 0)
add.Size = UDim2.new(0, 252, 0, 31)
add.ZIndex = 8
add.AutoButtonColor = false
add.Image = "rbxassetid://99562943404134"
add.ImageColor3 = Color3.fromRGB(0, 76, 255)
add.ScaleType = Enum.ScaleType.Slice
add.SliceCenter = Rect.new(461, 207, 563, 817)

TextLabel.Parent = add
TextLabel.AnchorPoint = Vector2.new(0.5, 0.5)
TextLabel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TextLabel.BackgroundTransparency = 1.000
TextLabel.BorderColor3 = Color3.fromRGB(0, 0, 0)
TextLabel.BorderSizePixel = 0
TextLabel.Position = UDim2.new(0.5, 0, 0.5, 0)
TextLabel.Size = UDim2.new(0.899999976, 0, 0.899999976, 0)
TextLabel.Font = Enum.Font.Unknown
TextLabel.Text = "Load macOS"
TextLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
TextLabel.TextSize = 18.000

Price.Name = "Price"
Price.Parent = Installment
Price.AnchorPoint = Vector2.new(0.5, 0.5)
Price.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Price.BackgroundTransparency = 1.000
Price.BorderColor3 = Color3.fromRGB(0, 0, 0)
Price.BorderSizePixel = 0
Price.Position = UDim2.new(0.5, 0, 0.23490043, 0)
Price.Size = UDim2.new(0, 259, 0, 54)
Price.Font = Enum.Font.Unknown
Price.Text = "R$ 0 - Final price, including tax"
Price.TextColor3 = Color3.fromRGB(255, 255, 255)
Price.TextSize = 18.000
Price.TextTransparency = 0.400
Price.TextWrapped = true

Header.Name = "Header"
Header.Parent = Installment
Header.AnchorPoint = Vector2.new(0.5, 0.5)
Header.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Header.BackgroundTransparency = 1.000
Header.BorderColor3 = Color3.fromRGB(0, 0, 0)
Header.BorderSizePixel = 0
Header.Position = UDim2.new(0.5, 0, 0.438579172, 0)
Header.Size = UDim2.new(0, 326, 0, 50)
Header.Font = Enum.Font.Unknown
Header.Text = "What's Included?"
Header.TextColor3 = Color3.fromRGB(255, 255, 255)
Header.TextSize = 26.000
Header.TextWrapped = true

Included.Name = "Included"
Included.Parent = Installment
Included.AnchorPoint = Vector2.new(0.5, 0.5)
Included.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Included.BackgroundTransparency = 1.000
Included.BorderColor3 = Color3.fromRGB(0, 0, 0)
Included.BorderSizePixel = 0
Included.Position = UDim2.new(0.5, 0, 0.552579284, 0)
Included.Size = UDim2.new(0, 324, 0, 52)
Included.ZIndex = 2
Included.Font = Enum.Font.Unknown
Included.Text = "- macOS style desktop\n- More coming soon"
Included.TextColor3 = Color3.fromRGB(255, 255, 255)
Included.TextSize = 14.000
Included.TextTransparency = 0.200
Included.TextWrapped = true

backgroundgradient.Name = "backgroundgradient"
backgroundgradient.Parent = Installment
backgroundgradient.AnchorPoint = Vector2.new(0.5, 0.5)
backgroundgradient.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
backgroundgradient.BackgroundTransparency = 1.000
backgroundgradient.BorderColor3 = Color3.fromRGB(0, 0, 0)
backgroundgradient.BorderSizePixel = 0
backgroundgradient.Position = UDim2.new(0.496519685, 0, 0.523269176, 0)
backgroundgradient.Size = UDim2.new(0.955916405, 0, 0.603886902, 0)
backgroundgradient.ZIndex = 0
backgroundgradient.Image = "rbxassetid://91558168273841"
backgroundgradient.ImageTransparency = 1.000
backgroundgradient.ScaleType = Enum.ScaleType.Crop

Header_2.Name = "Header"
Header_2.Parent = Installment
Header_2.AnchorPoint = Vector2.new(0.5, 0.5)
Header_2.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Header_2.BackgroundTransparency = 1.000
Header_2.BorderColor3 = Color3.fromRGB(0, 0, 0)
Header_2.BorderSizePixel = 0
-- Narrower and a bit higher so it stays inside the window's rounded bottom corners
Header_2.Position = UDim2.new(0.5, 0, 0.935, 0)
Header_2.Size = UDim2.new(0, 250, 0, 30)
Header_2.Font = Enum.Font.Unknown
Header_2.Text = "By clicking Load macOS you accept all Terms of Service and Privacy Policy."
Header_2.TextColor3 = Color3.fromRGB(255, 255, 255)
Header_2.TextSize = 10.000
Header_2.TextTransparency = 0.730
Header_2.TextWrapped = true

Header_3.Name = "Header"
Header_3.Parent = Installment
Header_3.AnchorPoint = Vector2.new(0.5, 0.5)
Header_3.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Header_3.BackgroundTransparency = 1.000
Header_3.BorderColor3 = Color3.fromRGB(0, 0, 0)
Header_3.BorderSizePixel = 0
Header_3.Position = UDim2.new(0.50232017, 0, 0.117312193, 0)
Header_3.Size = UDim2.new(0, 326, 0, 50)
Header_3.Font = Enum.Font.Unknown
Header_3.Text = "macOS loader"
Header_3.TextColor3 = Color3.fromRGB(255, 255, 255)
Header_3.TextSize = 26.000
Header_3.TextWrapped = true

close.Name = "close"
close.Parent = Installment
close.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
close.BackgroundTransparency = 1.000
close.BorderColor3 = Color3.fromRGB(0, 0, 0)
close.BorderSizePixel = 0
close.Position = UDim2.new(0.835266829, 0, 0.085972853, 0)
close.Size = UDim2.new(0, 46, 0, 47)
close.Font = Enum.Font.SourceSans
close.Text = "X"
close.TextColor3 = Color3.fromRGB(31, 31, 31)
close.TextSize = 58.000

ShadowImage.Name = "ShadowImage"
ShadowImage.Parent = Onboarding
ShadowImage.AnchorPoint = Vector2.new(0.5, 0.5)
ShadowImage.BackgroundTransparency = 1.000
ShadowImage.Position = UDim2.new(0.222, 0, 0.534, 0)
ShadowImage.Size = UDim2.new(1.13,0,1.5,0)
ShadowImage.ZIndex = 0
ShadowImage.Image = "rbxassetid://16389432702"
ShadowImage.ImageColor3 = Color3.fromRGB(0, 0, 0)
ShadowImage.SliceCenter = Rect.new(0, 0, 1024, 1024)

UIScale.Parent = Onboarding

-- Button Effects: hover brightens, pressing squishes + darkens,
-- releasing bounces back so every click visibly registers.
local hoverTweenInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local pressTweenInfo = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local releaseTweenInfo = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function addButtonEffects(button, baseColor, hoverColor)
	local pressColor = baseColor:Lerp(Color3.new(0, 0, 0), 0.25)
	local scale = Instance.new("UIScale")
	scale.Name = "pressScale"
	scale.Parent = button
	local hovering = false

	local function settle(tweenInfo)
		TweenService:Create(scale, tweenInfo, {Scale = if hovering then 1.03 else 1}):Play()
		TweenService:Create(button, hoverTweenInfo, {ImageColor3 = if hovering then hoverColor else baseColor}):Play()
	end

	button.MouseEnter:Connect(function()
		hovering = true
		settle(hoverTweenInfo)
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		settle(hoverTweenInfo)
	end)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, pressTweenInfo, {Scale = 0.93}):Play()
		TweenService:Create(button, pressTweenInfo, {ImageColor3 = pressColor}):Play()
	end)
	button.MouseButton1Up:Connect(function()
		settle(releaseTweenInfo)
	end)
end

addButtonEffects(add, Color3.fromRGB(0, 76, 255), Color3.fromRGB(0, 96, 255))

-- ==========================================
-- SECONDARY PANEL (HD Admin Rank Viewer)
-- ==========================================
local Installment2 = Instance.new("ImageLabel")
local Studio2 = Instance.new("ImageLabel")
local Price2 = Instance.new("TextLabel")
local backgroundgradient2 = Instance.new("ImageLabel")
local Header_Side2 = Instance.new("TextLabel")

Installment2.Name = "Installment2"
Installment2.Parent = Onboarding
Installment2.AnchorPoint = Vector2.new(0.5, 0.5)
Installment2.BackgroundTransparency = 1.000
Installment2.Position = UDim2.new(1.333, 0, 0.5, 0)
Installment2.Size = UDim2.new(0, 395, 0, 442) -- fixed size; its pop window host does the open/close animation
Installment2.ZIndex = 3
Installment2.Image = "rbxassetid://99562943404134"
Installment2.ImageColor3 = Color3.fromRGB(16, 18, 22)
Installment2.ScaleType = Enum.ScaleType.Slice
Installment2.SliceCenter = Rect.new(366, 520, 658, 520)

Studio2.Name = "Studio"
Studio2.Parent = Installment2
Studio2.AnchorPoint = Vector2.new(0.5, 0.5)
Studio2.BackgroundTransparency = 1.000
Studio2.Position = UDim2.new(0.5, 0, 0.777371049, 0)
Studio2.Size = UDim2.new(0, 197, 0, 19)
Studio2.Image = "rbxassetid://117785155287319"
Studio2.ImageTransparency = 0.500
Studio2.ScaleType = Enum.ScaleType.Crop

Price2.Name = "Price"
Price2.Parent = Installment2
Price2.AnchorPoint = Vector2.new(0.5, 0.5)
Price2.BackgroundTransparency = 1.000
Price2.Position = UDim2.new(0.5, 0, 0.23490043, 0)
Price2.Size = UDim2.new(0, 259, 0, 54)
Price2.Font = Enum.Font.Unknown
Price2.Text = "R$ 0 - Final price, including tax"
Price2.TextColor3 = Color3.fromRGB(255, 255, 255)
Price2.TextSize = 18.000
Price2.TextTransparency = 0.400
Price2.TextWrapped = true

backgroundgradient2.Name = "backgroundgradient"
backgroundgradient2.Parent = Installment2
backgroundgradient2.AnchorPoint = Vector2.new(0.5, 0.5)
backgroundgradient2.BackgroundTransparency = 1.000
backgroundgradient2.Position = UDim2.new(0.496519685, 0, 0.523269176, 0)
backgroundgradient2.Size = UDim2.new(0.955916405, 0, 0.603886902, 0)
backgroundgradient2.ZIndex = 0
backgroundgradient2.Image = "rbxassetid://91558168273841"
backgroundgradient2.ImageTransparency = 1.000
backgroundgradient2.ScaleType = Enum.ScaleType.Crop

Header_Side2.Name = "Header"
Header_Side2.Parent = Installment2
Header_Side2.AnchorPoint = Vector2.new(0.5, 0.5)
Header_Side2.BackgroundTransparency = 1.000
Header_Side2.Position = UDim2.new(0.50232017, 0, 0.117312193, 0)
Header_Side2.Size = UDim2.new(0, 326, 0, 50)
Header_Side2.Font = Enum.Font.Unknown
Header_Side2.Text = "HD admin rank viewer"
Header_Side2.TextColor3 = Color3.fromRGB(255, 255, 255)
Header_Side2.TextScaled = true
Header_Side2.TextWrapped = true

-- Gui to Lua
-- Version: 3.2

-- Instances:

local add1 = Instance.new("ImageButton")
local TextLabel = Instance.new("TextLabel")

--Properties:

add1.Name = "add"
add1.Parent = Installment2
add1.Active = false
add1.AnchorPoint = Vector2.new(0.5, 0.5)
add1.BackgroundColor3 = Color3.fromRGB(0, 76, 255)
add1.BackgroundTransparency = 1.000
add1.BorderColor3 = Color3.fromRGB(0, 0, 0)
add1.BorderSizePixel = 0
add1.Position = UDim2.new(0.511747301, 0, 0.856999993, 0)
add1.Size = UDim2.new(0, 252, 0, 31)
add1.ZIndex = 8
add1.AutoButtonColor = false
add1.Image = "rbxassetid://99562943404134"
add1.ImageColor3 = Color3.fromRGB(0, 76, 255)
add1.ScaleType = Enum.ScaleType.Slice
add1.SliceCenter = Rect.new(461, 207, 563, 817)

TextLabel.Parent = add1
TextLabel.AnchorPoint = Vector2.new(0.5, 0.5)
TextLabel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TextLabel.BackgroundTransparency = 1.000
TextLabel.BorderColor3 = Color3.fromRGB(0, 0, 0)
TextLabel.BorderSizePixel = 0
TextLabel.Position = UDim2.new(0.5, 0, 0.5, 0)
TextLabel.Size = UDim2.new(0.899999976, 0, 0.899999976, 0)
TextLabel.Font = Enum.Font.Unknown
TextLabel.Text = "Refresh"
TextLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
TextLabel.TextSize = 18.000

-- Gui to Lua
-- Version: 3.2

-- Instances:

local ShadowImage1 = Instance.new("ImageLabel")

--Properties:

ShadowImage1.Name = "ShadowImage1"
ShadowImage1.Parent = Onboarding
ShadowImage1.AnchorPoint = Vector2.new(0.5, 0.5)
ShadowImage1.BackgroundTransparency = 1.000
ShadowImage1.Position = UDim2.new(1.31, 0,0.495, 0)
ShadowImage1.Size = UDim2.new(1.381,0,1.5,0)
ShadowImage1.ZIndex = 0
ShadowImage1.Image = "rbxassetid://16389432702"
ShadowImage1.ImageColor3 = Color3.fromRGB(0, 0, 0)
ShadowImage1.SliceCenter = Rect.new(0, 0, 1024, 1024)

-- Both windows start closed and pop open in Step D
local loaderWindow = makePopWindow(Installment, ShadowImage)
local rankWindow = makePopWindow(Installment2, ShadowImage1)

-- Gui to Lua
-- Version: 3.2

-- Instances:

local Playerslist = Instance.new("ScrollingFrame")
local UIListLayout = Instance.new("UIListLayout")
local Templates = Instance.new("Folder")
local DaniBoyNov2014 = Instance.new("ImageButton")
local profile = Instance.new("ImageLabel")
local corner = Instance.new("UICorner")
local role = Instance.new("TextLabel")
local padding = Instance.new("UIPadding")
local corner_2 = Instance.new("UICorner")
local display = Instance.new("TextLabel")
local list = Instance.new("UIListLayout")
local corner_3 = Instance.new("UICorner")
local util = Instance.new("Folder")
local badge = Instance.new("Frame")
local selection = Instance.new("ImageLabel")
local scale = Instance.new("UIScale")
local padding_2 = Instance.new("UIPadding")

--Properties:

Playerslist.Name = "Playerslist"
Playerslist.Parent = Installment2
Playerslist.Active = true
Playerslist.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
Playerslist.BackgroundTransparency = 1.000
Playerslist.BorderColor3 = Color3.fromRGB(0, 0, 0)
Playerslist.BorderSizePixel = 0
Playerslist.Position = UDim2.new(0.0895411745, 0, 0.289592773, 0)
Playerslist.Size = UDim2.new(0.829787254, 0, 0.46606335, 0)

UIListLayout.Parent = Playerslist
UIListLayout.SortOrder = Enum.SortOrder.LayoutOrder

Templates.Name = "Templates"
Templates.Parent = Playerslist

-- Gui to Lua
-- Version: 3.2

-- Instances:

-- Gui to Lua
-- Version: 3.2

-- Instances:

local DaniBoyNov2014 = Instance.new("ImageButton")
local profile = Instance.new("ImageLabel")
local corner = Instance.new("UICorner")
local role = Instance.new("TextLabel")
local padding = Instance.new("UIPadding")
local corner_2 = Instance.new("UICorner")
local display = Instance.new("TextLabel")
local list = Instance.new("UIListLayout")
local corner_3 = Instance.new("UICorner")
local util = Instance.new("Folder")
local badge = Instance.new("Frame")
local selection = Instance.new("ImageLabel")
local scale = Instance.new("UIScale")
local padding_2 = Instance.new("UIPadding")

--Properties:

DaniBoyNov2014.Name = "DaniBoyNov2014"
DaniBoyNov2014.Parent = Templates
DaniBoyNov2014.AnchorPoint = Vector2.new(0.5, 1)
DaniBoyNov2014.BackgroundColor3 = Color3.fromRGB(27, 27, 27)
DaniBoyNov2014.BorderColor3 = Color3.fromRGB(0, 0, 0)
DaniBoyNov2014.BorderSizePixel = 0
DaniBoyNov2014.ClipsDescendants = true
DaniBoyNov2014.Size = UDim2.new(0.949999988, 0, 0.07, 0)
DaniBoyNov2014.AutoButtonColor = false
DaniBoyNov2014.ImageColor3 = Color3.fromRGB(27, 27, 27)
DaniBoyNov2014.ScaleType = Enum.ScaleType.Crop
DaniBoyNov2014.SliceCenter = Rect.new(512, 512, 512, 512)
DaniBoyNov2014.SliceScale = 0.040

profile.Name = "profile"
profile.Parent = DaniBoyNov2014
profile.AnchorPoint = Vector2.new(0, 0.5)
profile.BackgroundColor3 = Color3.fromRGB(34, 34, 34)
profile.BorderColor3 = Color3.fromRGB(0, 0, 0)
profile.BorderSizePixel = 0
profile.LayoutOrder = 1
profile.Position = UDim2.new(0, 0, 0.5, 0)
profile.Size = UDim2.new(0.116959065, 0, 0.588235259, 0)
profile.Image = "rbxthumb://type=AvatarHeadShot&id=3681686378&w=420&h=420"
profile.ScaleType = Enum.ScaleType.Crop

corner.CornerRadius = UDim.new(1, 0)
corner.Name = "corner"
corner.Parent = profile

-- Gui to Lua
-- Version: 3.2

-- Instances:

local roleBG = Instance.new("TextLabel")
local padding = Instance.new("UIPadding")
local corner = Instance.new("UICorner")
local role = Instance.new("TextLabel")
local padding_2 = Instance.new("UIPadding")
local corner_2 = Instance.new("UICorner")

--Properties:

roleBG.Name = "roleBG"
roleBG.Parent = DaniBoyNov2014
roleBG.AnchorPoint = Vector2.new(0.5, 0)
roleBG.BackgroundColor3 = Color3.fromRGB(41, 61, 74)
roleBG.BackgroundTransparency = 1.000
roleBG.BorderColor3 = Color3.fromRGB(0, 0, 0)
roleBG.BorderSizePixel = 0
roleBG.LayoutOrder = 3
roleBG.Position = UDim2.new(0.946619451, 0, 0.280768365, 0)
roleBG.Size = UDim2.new(0.476210892, 0, 0.438463867, 0)
roleBG.Font = Enum.Font.Unknown
roleBG.Text = ""
roleBG.TextColor3 = Color3.fromRGB(117, 137, 150)
roleBG.TextSize = 11.000
roleBG.TextXAlignment = Enum.TextXAlignment.Left

padding.Name = "padding"
padding.Parent = roleBG
padding.PaddingLeft = UDim.new(0, 8)
padding.PaddingRight = UDim.new(0, 8)

corner.CornerRadius = UDim.new(0, 20)
corner.Name = "corner"
corner.Parent = roleBG

role.Name = "role"
role.Parent = roleBG
role.AnchorPoint = Vector2.new(0.5, 0)
role.BackgroundColor3 = Color3.fromRGB(41, 61, 74)
role.BorderColor3 = Color3.fromRGB(0, 0, 0)
role.BorderSizePixel = 0
role.LayoutOrder = 3
role.Position = UDim2.new(0.5, 0, -0.0174913034, 0) -- centered so the name gets more room
role.Size = UDim2.new(0.837648153, 0, 1, 0)
role.Font = Enum.Font.Unknown
role.Text = "Owner"
role.TextColor3 = Color3.fromRGB(117, 137, 150)
role.TextSize = 11.000
role.TextXAlignment = Enum.TextXAlignment.Center

padding_2.Name = "padding"
padding_2.Parent = role
padding_2.PaddingLeft = UDim.new(0, 8)
padding_2.PaddingRight = UDim.new(0, 8)

corner_2.CornerRadius = UDim.new(0, 20)
corner_2.Name = "corner"
corner_2.Parent = role

display.Name = "display"
display.Parent = DaniBoyNov2014
display.AnchorPoint = Vector2.new(0.5, 0)
display.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
display.BackgroundTransparency = 1.000
display.BorderColor3 = Color3.fromRGB(0, 0, 0)
display.BorderSizePixel = 0
display.LayoutOrder = 2
display.Position = UDim2.new(0.5, 0, 0, 0)
display.Size = UDim2.new(0.57, 0, 0.977, 0)
display.Font = Enum.Font.Unknown
display.Text = "Account_deleted"
display.TextColor3 = Color3.fromRGB(255, 255, 255)
display.TextSize = 13.000
display.TextXAlignment = Enum.TextXAlignment.Left
display.TextTruncate = Enum.TextTruncate.AtEnd -- long names end in "..." instead of running into the badge

list.Name = "list"
list.Parent = DaniBoyNov2014
list.FillDirection = Enum.FillDirection.Horizontal
list.SortOrder = Enum.SortOrder.LayoutOrder
list.VerticalAlignment = Enum.VerticalAlignment.Center
list.Padding = UDim.new(0, 8)

corner_3.CornerRadius = UDim.new(0, 20)
corner_3.Name = "corner"
corner_3.Parent = DaniBoyNov2014

util.Name = "util"
util.Parent = DaniBoyNov2014

badge.Name = "badge"
badge.Parent = util
badge.AnchorPoint = Vector2.new(1, 0.5)
badge.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
badge.BackgroundTransparency = 1.000
badge.BorderColor3 = Color3.fromRGB(0, 0, 0)
badge.BorderSizePixel = 0
badge.Position = UDim2.new(1, 40, 0.5, 0)
badge.Size = UDim2.new(0.18,0,0.638,0)

selection.Name = "selection"
selection.Parent = badge
selection.AnchorPoint = Vector2.new(0.5, 0.5)
selection.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
selection.BackgroundTransparency = 1.000
selection.BorderColor3 = Color3.fromRGB(0, 0, 0)
selection.BorderSizePixel = 0
selection.Position = UDim2.new(0.5, 0, 0.5, 0)
selection.Size = UDim2.new(0, 20, 0, 20)
selection.Image = "rbxassetid://91811711741572"
selection.ImageColor3 = Color3.fromRGB(0, 140, 255)
selection.ImageTransparency = 1.000
selection.ScaleType = Enum.ScaleType.Fit

scale.Name = "scale"
scale.Parent = selection
scale.Scale = 0.800

-- Own instance: padding_2 above was re-declared for the role pill,
-- so reusing it here moved the role's padding onto the row.
local rowPadding = Instance.new("UIPadding")
rowPadding.Name = "padding"
rowPadding.Parent = DaniBoyNov2014
rowPadding.PaddingBottom = UDim.new(0, 8)
rowPadding.PaddingLeft = UDim.new(0, 12)
rowPadding.PaddingRight = UDim.new(0, 50)
rowPadding.PaddingTop = UDim.new(0, 8)

-- The rank window has no terms text at the bottom, so nudge everything in it
-- down to even out the space above the title and below the Refresh button
local RANK_WINDOW_CONTENT_SHIFT = 24
for _, child in ipairs(Installment2:GetChildren()) do
	if child:IsA("GuiObject") then
		child.Position += UDim2.fromOffset(0, RANK_WINDOW_CONTENT_SHIFT)
	end
end

-- Let the title fill the space the shift opened up at the top. On one line it
-- can't get much bigger without hitting the rounded edges, so it's split over
-- two lines and its scaled box runs from near the top down to the price text.
-- (Keep TextWrapped on: turning it off also turns TextScaled off.)
local RANK_WINDOW_HEIGHT = 442
local rankPriceTop = Price2.Position.Y.Scale * RANK_WINDOW_HEIGHT + Price2.Position.Y.Offset - Price2.Size.Y.Offset / 2
local rankTitleTop = 20
local rankTitleBottom = rankPriceTop - 6
Header_Side2.Text = "HD admin\nrank viewer"
Header_Side2.LineHeight = 0.9
Header_Side2.Position = UDim2.new(0.5, 0, 0, (rankTitleTop + rankTitleBottom) / 2)
Header_Side2.Size = UDim2.new(0, 330, 0, rankTitleBottom - rankTitleTop)

-- ==========================================
-- HD ADMIN RANK VIEWER
-- Supports three setups:
--  * HD Admin v1: ReplicatedStorage.HDAdminHDClient.Signals
--  * HD Admin v2: ReplicatedStorage["HD Admin"], read through its
--    clientUser stores ("ServerMembers" + "RoleInfo")
--  * Attribute ranks (e.g. HD Admin Playground): each player
--    has an "AdminRank" number attribute
-- ==========================================

-- Lets each row pop in when the list refreshes
local popScale = Instance.new("UIScale")
popScale.Name = "popScale"
popScale.Parent = DaniBoyNov2014

-- Built-in rank order used by HD Admin Playground (rank number = index).
-- Custom roles sit between built-in ranks with fractional numbers (e.g. 1.1);
-- their names only come from the server, so they show as "Custom role".
local ATTRIBUTE_RANK_NAMES = {[0] = "NonAdmin", "Free", "Member", "VIP", "Admin", "Staff", "Owner"}

local function attributeRankName(level)
	if level ~= math.floor(level) then
		return "Custom role"
	end
	return ATTRIBUTE_RANK_NAMES[level] or ("Rank " .. level)
end

local rankListConnections = {}

-- Returns { [Player] = { name = string, level = number, color = Color3? } }.
-- Players missing from the table aren't shown. Stays nil when this game
-- has no rank system we can read.
local fetchRanks = nil

local classicHD = ReplicatedStorage:FindFirstChild("HDAdminHDClient")
local hdAdminV2 = ReplicatedStorage:FindFirstChild("HD Admin")

local function getHDAdminV2ClientUser()
	local ok, clientUser = pcall(function()
		return require(hdAdminV2.Core.MainModule.Value.Modules.References.clientUser)
	end)
	if ok and type(clientUser) == "table" and type(clientUser.everyone) == "table" then
		return clientUser
	end
	warn("[coolui] couldn't read HD Admin v2: " .. tostring(clientUser))
	return nil
end

local function anyPlayerHasAttributeRank()
	for _, plr in ipairs(Players:GetPlayers()) do
		if type(plr:GetAttribute("AdminRank")) == "number" then
			return true
		end
	end
	return false
end

if classicHD then
	local Signals = classicHD:WaitForChild("Signals")

	-- Fetch the master rank list once
	-- (pcall so a failed server call can't kill the script after the world was cleared)
	local rankMap = {}
	local gotRanks, ranksInfo = pcall(function()
		return Signals:WaitForChild("RetrieveRanksInfo", 5):InvokeServer()
	end)
	if gotRanks and type(ranksInfo) == "table" and ranksInfo["Ranks"] then
		for _, rankData in pairs(ranksInfo["Ranks"]) do
			rankMap[rankData[1]] = rankData[2]
		end
	else
		warn("[coolui] couldn't fetch HD Admin ranks: " .. tostring(ranksInfo))
	end

	fetchRanks = function()
		local ranks = {}
		local ok, serverRanks = pcall(function()
			return Signals:WaitForChild("RetrieveServerRanks", 5):InvokeServer()
		end)
		if not ok or type(serverRanks) ~= "table" then
			error("HD Admin didn't return server ranks: " .. tostring(serverRanks))
		end
		for _, playerData in pairs(serverRanks) do
			local plr = playerData["Player"]
			local rankId = playerData["RankId"]
			if typeof(plr) == "Instance" and rankId ~= nil then
				ranks[plr] = {
					name = rankMap[rankId] or "NonAdmin",
					level = tonumber(rankId) or 0,
				}
			end
		end
		return ranks
	end
elseif hdAdminV2 and getHDAdminV2ClientUser() then
	local clientUser = getHDAdminV2ClientUser() -- require() is cached, so this is cheap

	fetchRanks = function()
		local ranks = {}
		local okInfo, roleInfo = clientUser.everyone:fetchAsync("RoleInfo")
		local okMembers, members = clientUser.everyone:fetchAsync("ServerMembers")
		if not okInfo or type(roleInfo) ~= "table" or not okMembers or type(members) ~= "table" then
			error("HD Admin v2 didn't return role data")
		end

		for _, plr in ipairs(Players:GetPlayers()) do
			local member = members[plr.UserId] or members[tostring(plr.UserId)]
			if type(member) == "table" then
				-- A player can hold several roles; show the highest visible one
				local best = nil
				for _, list in ipairs({member.roleKeys or {}, member.permanentRoleKeys or {}}) do
					for _, key in ipairs(list) do
						local role = roleInfo[key]
						if type(role) == "table" and not role.internal and not role.hide
							and (best == nil or (role.rank or 0) > (best.rank or 0)) then
							best = role
						end
					end
				end
				-- Rank 1 is the default "Player" role everyone gets, so skip it
				if best and (best.rank or 0) > 1 then
					ranks[plr] = {
						name = best.name or best.key or "?",
						level = best.rank or 0,
						color = if typeof(best.color) == "Color3" then best.color else nil,
					}
				end
			end
		end
		return ranks
	end
elseif anyPlayerHasAttributeRank() then
	fetchRanks = function()
		local ranks = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			local level = plr:GetAttribute("AdminRank")
			if type(level) == "number" then
				ranks[plr] = {
					name = attributeRankName(level),
					level = level,
				}
			end
		end
		return ranks
	end
end

local rowPopTweenInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) -- smooth, no bounce
local refreshing = false
local refreshQueued = false

-- Rebuilds the list. Returns how many admins are shown, or nil if it
-- couldn't refresh. animate = pop the rows in (used for manual refreshes).
local function refreshRankList(animate)
	if not fetchRanks then return nil end
	if refreshing then
		refreshQueued = true
		return nil
	end
	refreshing = true
	local ok, ranks = pcall(fetchRanks)
	refreshing = false
	if refreshQueued then
		-- Something asked for a refresh while we were busy; run it next
		refreshQueued = false
		task.defer(refreshRankList, false)
	end
	-- The UI may have closed while we were waiting on the server
	if not ScreenGui.Parent then return nil end
	if not ok then
		warn("[coolui] rank refresh failed: " .. tostring(ranks))
		return nil
	end

	for _, child in ipairs(Playerslist:GetChildren()) do
		if child:IsA("ImageButton") then
			child:Destroy()
		end
	end

	local shown = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local rank = ranks[plr]
		if rank and rank.name ~= "NonAdmin" then
			local row = DaniBoyNov2014:Clone()
			row.Name = plr.Name
			-- Highest ranks at the top (x100 because LayoutOrder is a whole
			-- number and custom roles use ranks like 1.1)
			row.LayoutOrder = -math.floor(rank.level * 100)
			row.profile.Image = "rbxthumb://type=AvatarHeadShot&id=" .. plr.UserId .. "&w=420&h=420"
			row.profile.Visible = true
			row.display.Text = plr.DisplayName
			local roleLabel = row.roleBG.role
			roleLabel.Text = rank.name
			if rank.color then
				roleLabel.TextColor3 = rank.color:Lerp(Color3.new(1, 1, 1), 0.35)
				roleLabel.BackgroundColor3 = rank.color:Lerp(Color3.new(0, 0, 0), 0.72)
			end
			row.Parent = Playerslist
			table.insert(shown, row)
		end
	end

	if animate then
		-- Pop rows in top to bottom so a refresh is easy to see
		table.sort(shown, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
		for i, row in ipairs(shown) do
			local scale = row.popScale
			scale.Scale = 0.92
			task.delay((i - 1) * 0.04, function()
				-- A newer refresh may have replaced this row already
				if scale.Parent then
					TweenService:Create(scale, rowPopTweenInfo, {Scale = 1}):Play()
				end
			end)
		end
	end

	return #shown
end

-- Refresh button: click effect + status text so you can tell it worked
local refreshLabel = add1:FindFirstChildOfClass("TextLabel")
local REFRESH_IDLE_TEXT = refreshLabel.Text
local REFRESH_IDLE_COLOR = refreshLabel.TextColor3
local refreshFeedbackId = 0

local function setRefreshStatus(text, color)
	refreshLabel.Text = text
	refreshLabel.TextColor3 = color or REFRESH_IDLE_COLOR
end

local function onRefreshClicked()
	if refreshing then return end
	refreshFeedbackId += 1
	local myId = refreshFeedbackId
	setRefreshStatus("Refreshing...")

	local started = os.clock()
	local count = refreshRankList(true)
	-- Keep "Refreshing..." up long enough to read, even when it's instant
	local elapsed = os.clock() - started
	if elapsed < 0.35 then
		task.wait(0.35 - elapsed)
	end
	if not ScreenGui.Parent or refreshFeedbackId ~= myId then return end

	if count == nil then
		setRefreshStatus("Couldn't refresh", Color3.fromRGB(255, 120, 120))
	elseif count == 0 then
		setRefreshStatus("No admins in server", Color3.fromRGB(255, 210, 120))
	else
		setRefreshStatus("Updated: " .. count .. (if count == 1 then " admin" else " admins"), Color3.fromRGB(140, 255, 170))
	end
	task.delay(1.6, function()
		if refreshFeedbackId == myId and ScreenGui.Parent then
			setRefreshStatus(REFRESH_IDLE_TEXT)
		end
	end)
end

if fetchRanks then
	addButtonEffects(add1, Color3.fromRGB(0, 76, 255), Color3.fromRGB(0, 96, 255))
	-- Fill the list right away, then keep it current
	task.spawn(refreshRankList, false)
	add1.MouseButton1Click:Connect(onRefreshClicked)
	table.insert(rankListConnections, Players.PlayerAdded:Connect(function()
		-- The server can take a few seconds to hand a new player their rank,
		-- so check soon and then once more a bit later
		task.wait(1)
		refreshRankList(false)
		task.wait(4)
		refreshRankList(false)
	end))
	table.insert(rankListConnections, Players.PlayerRemoving:Connect(function()
		-- Wait until the leaving player is out of GetPlayers()
		task.delay(0.5, refreshRankList, false)
	end))
else
	task.spawn(function()
		Header_Side2.Text = "HD Admin wasn't found, closing panel..."
		task.wait(12)
		-- Skip if the whole UI was already closed
		if not ScreenGui.Parent or not Onboarding.Visible then return end
		-- Take it out of the shared list first so the main close skips it
		table.remove(popWindows, table.find(popWindows, rankWindow))
		popClose({rankWindow})
		rankWindow.host:Destroy()
		rankWindow.shadow:Destroy()
		-- Glide the remaining window to the center
		local glide = TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
		TweenService:Create(loaderWindow.host, glide, {Position = UDim2.new(0.5, 0, 0.5, 0)}):Play()
		TweenService:Create(ShadowImage, glide, {Position = UDim2.new(0.5, 0, 0.5, 0)}):Play()
	end)
end


-- Spinner Animation Loop
local isSpinning = true
task.spawn(function()
	while isSpinning do
		if not Spinner or not Spinner.Parent then break end
		Spinner.Rotation = Spinner.Rotation + 2
		task.wait()
	end
end)

-- ==========================================
-- 4. START CAMERA SWAY
-- ==========================================
local SENSITIVITY = 0.0003 
local SMOOTHNESS = 0.05    

camera.CameraType = Enum.CameraType.Scriptable

local function updateCameraSway()
	if not campart then return end
	local centerScreenX = camera.ViewportSize.X / 2
	local centerScreenY = camera.ViewportSize.Y / 2
	local offsetAngleX = (mouse.X - centerScreenX) * SENSITIVITY
	local offsetAngleY = (mouse.Y - centerScreenY) * SENSITIVITY
	local targetCFrame = campart.CFrame * CFrame.Angles(-offsetAngleY, -offsetAngleX, 0)
	camera.CFrame = camera.CFrame:Lerp(targetCFrame, SMOOTHNESS)
end

RunService:BindToRenderStep("CustomCameraSway", Enum.RenderPriority.Camera.Value + 1, updateCameraSway)

-- ---------- Sleep ----------
-- Sleep (Apple menu) gives the game back while macOS is hidden: the world,
-- camera, lighting, sounds, the game's menus and Roblox's own UI go back to
-- how the game had them. Waking sets the scene up again the way the script
-- did at the start (anything the game changed meanwhile is picked up).
local sceneLighting = {}

local function isCooluiSound(sound)
	return sound.Name:sub(1, 7) == "coolui_" or sound.Name == "shopmusic" or sound.Name == "loadingsuccess"
end

local function sleepScene()
	RunService:UnbindFromRenderStep("CustomCameraSway")
	character = player.Character or character
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = character and character:FindFirstChildOfClass("Humanoid")
	for _, item in {sky, bloom, blur, correction, sunrays, campart} do
		item.Parent = nil
	end
	for name, value in pairs(originalLighting) do
		sceneLighting[name] = game.Lighting[name]
		game.Lighting[name] = value
	end
	for _, v in tempfolder:GetChildren() do
		pcall(function()
			v.Parent = if v:IsA("Sky") or v:IsA("Atmosphere") then game.Lighting else workspace
		end)
	end
	for _, effect in disabledEffects do
		if effect.Parent then
			effect.Enabled = true
		end
	end
	for sound, volume in pairs(storedSoundVolumes) do
		if sound.Parent then
			sound.Volume = volume
		end
	end
	table.clear(storedSoundVolumes)
	for gui, enabled in pairs(storedGuiStates) do
		if gui.Parent then
			gui.Enabled = enabled
		end
	end
	table.clear(storedGuiStates)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
	end)
	rootPart = character and character:FindFirstChild("HumanoidRootPart") or rootPart
	if rootPart then
		rootPart.Anchored = false
	end
end

-- `keepGuis`: our own ScreenGuis, which stay on
local function wakeScene(keepGuis)
	for _, v in workspace:GetChildren() do
		if not v:IsA("Camera") and not v:IsA("Terrain") and not Players:GetPlayerFromCharacter(v) then
			pcall(function()
				v.Parent = tempfolder
			end)
		end
	end
	for _, v in game.Lighting:GetChildren() do
		if v:IsA("Sky") or v:IsA("Atmosphere") then
			v.Parent = tempfolder
		end
	end
	table.clear(disabledEffects)
	for _, container in {game.Lighting, workspace.CurrentCamera, workspace.Terrain} do
		for _, effect in container:GetChildren() do
			if (effect:IsA("PostEffect") or effect:IsA("Clouds")) and effect.Enabled then
				effect.Enabled = false
				table.insert(disabledEffects, effect)
			end
		end
	end
	for name, value in pairs(sceneLighting) do
		game.Lighting[name] = value
	end
	for _, item in {sky, bloom, blur, correction, sunrays} do
		item.Parent = game.Lighting
	end
	campart.Parent = workspace
	for _, container in {workspace, game:GetService("SoundService")} do
		for _, sound in container:GetDescendants() do
			if sound:IsA("Sound") and not isCooluiSound(sound) then
				storedSoundVolumes[sound] = sound.Volume
				sound.Volume = 0
			end
		end
	end
	for _, gui in player.PlayerGui:GetChildren() do
		if gui:IsA("ScreenGui") and not keepGuis[gui] then
			storedGuiStates[gui] = gui.Enabled
			gui.Enabled = false
		end
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	character = player.Character or character
	rootPart = character and character:FindFirstChild("HumanoidRootPart") or rootPart
	if rootPart then
		rootPart.Anchored = true
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = campart.CFrame
	RunService:BindToRenderStep("CustomCameraSway", Enum.RenderPriority.Camera.Value + 1, updateCameraSway)
end

-- ==========================================
-- MACOS LOADER (Tahoe-style lock screen)
-- ==========================================
-- Optional: a direct link to a wallpaper image (.png or .jpg). Leave empty to
-- use the built-in recreation of the Tahoe wallpaper.
local MACOS_WALLPAPER_URL = ""
-- Password that unlocks the lock screen. Leave empty to accept any password.
local MACOS_PASSWORD = ""

local UserInputService = game:GetService("UserInputService")
local ContentProvider = game:GetService("ContentProvider")

local MACOS_FOLDER = "coolui_assets"
-- Roboto is the closest Roblox font to Apple's San Francisco
local MACOS_FONT = "rbxasset://fonts/families/Roboto.json"
local MACOS_ICONS = {
	wifi = "rbxassetid://103207294085786", -- full signal
	wifi2 = "rbxassetid://129119142020935", -- 2 bars
	wifi1 = "rbxassetid://72640587060825", -- 1 bar
	wifi0 = "rbxassetid://75345813057180", -- no bars
	wifiOff = "rbxassetid://78076709917160", -- off, or not connected
	ethernet = "rbxassetid://89943686239470",
	batteryUnknown = "rbxassetid://114344327318728",
	submit = "rbxassetid://10709768226", -- Lucide "arrow-right-circle"
	wallpaper = "rbxassetid://10723415040", -- Lucide "image"
	scene = "rbxassetid://10734897956", -- Lucide "mountain"
}
local macFadeInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Lock screen background: "wallpaper" (the Tahoe recreation) or "scene" (the
-- live 3D scene with the mouse-driven camera). The last choice is remembered.
local MAC_BACKGROUND_FILE = "coolui_assets/lockscreen_background.txt"
local function loadMacBackgroundChoice()
	local ok, value = pcall(function()
		return if isfile(MAC_BACKGROUND_FILE) then readfile(MAC_BACKGROUND_FILE) else nil
	end)
	return if ok and value == "scene" then "scene" else "wallpaper"
end
local function saveMacBackgroundChoice(mode)
	pcall(function()
		if not isfolder("coolui_assets") then
			makefolder("coolui_assets")
		end
		writefile(MAC_BACKGROUND_FILE, mode)
	end)
end

-- The rest of the settings, as JSON:
--   appearance     "light" or "dark" (System Settings > Appearance)
--   startupScreen  show the startup screen on Load macOS (System Settings > General)
--   booted         macOS has started before (the first start always shows it)
--   reopen         windows to reopen after Shut Down, when that was ticked
--   youtubeQuality the YouTube app's picture: "auto", or its short side in
--                  pixels (270, 360, 432 or 576)
local MAC_SETTINGS_FILE = "coolui_assets/settings.json"
local macSettings = {}
pcall(function()
	if isfile(MAC_SETTINGS_FILE) then
		local decoded = game:GetService("HttpService"):JSONDecode(readfile(MAC_SETTINGS_FILE))
		if type(decoded) == "table" then
			macSettings = decoded
		end
	end
end)
local function saveMacSettings()
	pcall(function()
		if not isfolder("coolui_assets") then
			makefolder("coolui_assets")
		end
		writefile(MAC_SETTINGS_FILE, game:GetService("HttpService"):JSONEncode(macSettings))
	end)
end

-- ---------- Groq usage (Auto-Sync) ----------
-- Groq's free plan lets Whisper hear 2 hours of audio an hour and 8 a day,
-- in up to 2,000 requests a day; past a limit it says no until it resets
-- (it never bills a free key; a key on a paid plan is billed for all of it).
-- Groq's answers only say how many requests are left today, so the audio
-- each Auto-Sync sends is counted here, in coolui_assets/groq_usage.json:
-- {sent = {{at, seconds}}, left, limit, checked} (the last 24 hours).
local macGroqUsage = {file = "coolui_assets/groq_usage.json", free = {hourSeconds = 7200, daySeconds = 28800, dayRequests = 2000}}
function macGroqUsage.load()
	local ok, data = pcall(function()
		return game:GetService("HttpService"):JSONDecode(readfile(macGroqUsage.file))
	end)
	data = if ok and type(data) == "table" then data else {}
	data.sent = if type(data.sent) == "table" then data.sent else {}
	return data
end
-- After each answer from Groq: the audio it heard (a request counts as at
-- least 10 seconds, as Groq counts it) and what its headers say
function macGroqUsage.note(seconds, headers)
	local data = macGroqUsage.load()
	local now = os.time()
	local kept = {}
	for _, entry in ipairs(data.sent) do
		if type(entry) == "table" and tonumber(entry.at) and now - entry.at < 86400 then
			table.insert(kept, entry)
		end
	end
	if seconds then
		table.insert(kept, {at = now, seconds = math.max(10, math.ceil(tonumber(seconds) or 0))})
	end
	data.sent = kept
	-- (header names come in either case)
	local lower = {}
	for name, value in pairs(type(headers) == "table" and headers or {}) do
		lower[tostring(name):lower()] = value
	end
	local left, limit = tonumber(lower["x-ratelimit-remaining-requests"]), tonumber(lower["x-ratelimit-limit-requests"])
	if left and limit then
		data.left, data.limit, data.checked = left, limit, now
	end
	pcall(function()
		writefile(macGroqUsage.file, game:GetService("HttpService"):JSONEncode(data))
	end)
end
-- {hour, day (audio seconds sent by Auto-Sync from here), left, limit,
-- checked (when Groq last said, os.time)}
function macGroqUsage.summary()
	local data = macGroqUsage.load()
	local now = os.time()
	local hour, day = 0, 0
	for _, entry in ipairs(data.sent) do
		local at, seconds = tonumber(type(entry) == "table" and entry.at), tonumber(type(entry) == "table" and entry.seconds)
		if at and seconds then
			day += if now - at < 86400 then seconds else 0
			hour += if now - at < 3600 then seconds else 0
		end
	end
	-- (Groq's count of requests left today is only good until its day turns over)
	local fresh = tonumber(data.checked) and now - data.checked < 86400
	return {hour = hour, day = day, left = if fresh then tonumber(data.left) else nil, limit = if fresh then tonumber(data.limit) else nil, checked = data.checked}
end
-- Whether an Auto-Sync of a `songSeconds` song (heard again in parts: about
-- a quarter more) still fits in the free limits, by what's been sent from here
function macGroqUsage.fitsFree(songSeconds)
	songSeconds = tonumber(songSeconds)
	if not songSeconds or songSeconds <= 0 then
		return false
	end
	local usage = macGroqUsage.summary()
	local needs = songSeconds * 1.25 + 10
	return usage.hour + needs <= macGroqUsage.free.hourSeconds and usage.day + needs <= macGroqUsage.free.daySeconds
		and (usage.left == nil or usage.left >= 10)
end
-- What's been used, in words, for the Auto-Sync prompts
function macGroqUsage.text(songSeconds)
	local usage = macGroqUsage.summary()
	local function minutes(seconds)
		return if seconds < 60 then math.round(seconds) .. " s" else string.format("%d min", math.round(seconds / 60))
	end
	local parts = {}
	if tonumber(songSeconds) and songSeconds > 0 then
		table.insert(parts, string.format("This song is %d:%02d long.", songSeconds // 60, math.floor(songSeconds % 60)))
	end
	table.insert(parts, string.format("Auto-Sync from this PC used %s of the free %s in the last hour and %s of %s in the last day.",
		minutes(usage.hour), minutes(macGroqUsage.free.hourSeconds), minutes(usage.day), minutes(macGroqUsage.free.daySeconds)))
	if usage.left and usage.limit then
		table.insert(parts, string.format("Groq says %d of %d requests are left today.", usage.left, usage.limit))
	end
	if tonumber(songSeconds) and songSeconds > 0 and not macGroqUsage.fitsFree(songSeconds) then
		table.insert(parts, "This one may go past a free limit: on the free plan Auto-Sync would then fail until the limit resets.")
	end
	return table.concat(parts, " ")
end

-- ---------- Dev hooks (testing only) ----------
-- Set getgenv().cooluiDev before running coolui (true, or a table of
-- options) and it publishes macDev, a handle into macOS, as
-- getgenv().cooluiDevHandle, and loads the test library from the workspace
-- (coolui_debug/dev/init.lua, which isn't part of this repo) as
-- getgenv().__dev. The flag is used up by that one start. Options:
--   skipLoader   straight to macOS, as if Load macOS were clicked at once
--   skipStartup  no startup screen
--   skipLock     the first lock screen unlocks itself (through the same
--                submit as pressing Enter)
-- Without the flag none of it runs: macDev is an empty table nothing reads.
local macDev = {options = {}}
pcall(function()
	local flag = getgenv().cooluiDev
	if flag == true or type(flag) == "table" then
		macDev.on = true
		macDev.options = if type(flag) == "table" then flag else {}
		getgenv().cooluiDev = nil
		getgenv().cooluiDevHandle = macDev
	end
end)

-- Ask (Spotlight) talks to Claude with the user's own API key. It's kept in
-- a file of its own in the executor's workspace (not in settings.json), only
-- ever sent to Anthropic, and never shown in full.
local macClaudeKey = {file = "coolui_assets/claude_api_key.txt"}
function macClaudeKey.read()
	local ok, key = pcall(function()
		return if isfile(macClaudeKey.file) then readfile(macClaudeKey.file) else nil
	end)
	key = if ok and type(key) == "string" then key:match("^%s*(.-)%s*$") else nil
	return if key and key ~= "" then key else nil
end
function macClaudeKey.save(key)
	return pcall(function()
		if not isfolder("coolui_assets") then
			makefolder("coolui_assets")
		end
		writefile(macClaudeKey.file, key)
	end)
end
function macClaudeKey.remove()
	pcall(function()
		if isfile(macClaudeKey.file) then
			delfile(macClaudeKey.file)
		end
	end)
end
-- Only the start and the last four characters, for showing in Settings
function macClaudeKey.masked(key)
	return key:sub(1, 7) .. "…" .. key:sub(-4)
end

local function macFont(weight)
	return Font.new(MACOS_FONT, weight)
end

-- ---------- The PC helper (macos_helper.py) ----------
-- Roblox can't see the PC it runs on. With the helper running there, macOS
-- shows the PC's real battery and network, Safari works and YouTube plays.
-- Its status is asked for every few seconds while the desktop is up (every
-- 15 while nothing answers). onChange(fn) runs fn when it changes.
local MAC_HELPER_URL = "http://127.0.0.1:8765/"
local MAC_HELPER_FILE = "https://raw.githubusercontent.com/DaniBoy2014/macosinroblox/main/macos_helper.py"
local macHelper = {status = nil, listeners = {}, generation = 0, seen = nil}
function macHelper.request(path, method, body)
	local send = (syn and syn.request) or http_request or request or (http and http.request)
	if not send then
		return nil
	end
	local ok, response = pcall(send, {Url = MAC_HELPER_URL .. path, Method = method or "GET", Body = body})
	if ok and type(response) == "table" and tonumber(response.StatusCode) and tonumber(response.StatusCode) > 0 then
		return response
	end
	return nil
end
-- The helper's JSON answer, or nil and its response (nil when it isn't running)
function macHelper.json(path)
	local response = macHelper.request(path)
	if not response or tonumber(response.StatusCode) ~= 200 then
		return nil, response
	end
	local ok, data = pcall(function()
		return game:GetService("HttpService"):JSONDecode(response.Body or "")
	end)
	return if ok and type(data) == "table" then data else nil, response
end
function macHelper.onChange(fn)
	table.insert(macHelper.listeners, fn)
	return function()
		local i = table.find(macHelper.listeners, fn)
		if i then
			table.remove(macHelper.listeners, i)
		end
	end
end
function macHelper.start()
	if macHelper.running then
		return
	end
	macHelper.running = true
	macHelper.generation += 1
	local generation = macHelper.generation
	task.spawn(function()
		local last = nil
		while macHelper.generation == generation do
			local data = macHelper.json("status")
			local fingerprint = if data then game:GetService("HttpService"):JSONEncode(data) else ""
			macHelper.status = data
			macHelper.seen = data ~= nil
			if fingerprint ~= last and macHelper.generation == generation then
				last = fingerprint
				for _, fn in ipairs(table.clone(macHelper.listeners)) do
					task.spawn(fn)
				end
			end
			task.wait(if data then 5 else 15)
		end
	end)
end
function macHelper.stop()
	macHelper.running = false
	macHelper.generation += 1
end
-- The PC's battery: a table ({percent, charging, plugged, minutes_left,
-- saver}), false when the PC has none (a desktop) or nil when it's unknown
-- (no helper)
function macHelper.battery()
	local status = macHelper.status
	if not status then
		return nil
	end
	return if type(status.battery) == "table" then status.battery else false
end

-- ---------- Wi-Fi and battery status ----------
-- Without the helper, Roblox can't see the computer's real network or
-- battery. The "Wi-Fi network" is then the game you're in, its signal bars
-- follow your ping to the server, and the battery shows as unknown. The
-- Wi-Fi switch is just for show: with it off you're "on Ethernet", since the
-- game is still connected. With the helper, both are the PC's own.
local macNetwork = {wifiOn = true, gameName = nil, listeners = {}}
task.spawn(function()
	local ok, info = pcall(function()
		return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
	end)
	macNetwork.gameName = if ok and type(info) == "table" and info.Name and info.Name ~= "" then info.Name else nil
end)

local function macGameName()
	return macNetwork.gameName or "Roblox"
end

-- {wifiOn, connected, ping (ms or nil), bars (0-3)}
local function macReadNetwork()
	local connected = true
	pcall(function()
		connected = game:GetService("NetworkClient"):FindFirstChildOfClass("ClientReplicator") ~= nil
	end)
	local ping = nil
	local ok, seconds = pcall(function()
		return player:GetNetworkPing()
	end)
	if ok and type(seconds) == "number" then
		ping = math.round(seconds * 1000)
	end
	local bars = 0
	if ping then
		bars = if ping <= 120 then 3 elseif ping <= 250 then 2 elseif ping <= 500 then 1 else 0
	end
	-- The PC's own network, from the helper (name = the Wi-Fi network's name)
	local real = macHelper.status and macHelper.status.network
	if type(real) == "table" then
		local wifi = if type(real.wifi) == "table" then real.wifi else nil
		if wifi and wifi.connected then
			local signal = tonumber(wifi.signal)
			return {
				wifiOn = true, connected = true, ping = ping, real = true, name = tostring(wifi.ssid or "Wi-Fi"), signal = signal,
				bars = if not signal then 3 elseif signal >= 70 then 3 elseif signal >= 45 then 2 elseif signal >= 20 then 1 else 0,
			}
		end
		return {wifiOn = real.wifi_on == true and not real.ethernet, connected = real.ethernet == true, ethernet = real.ethernet == true,
			ping = ping, real = true, bars = 3, name = if real.ethernet then "Ethernet" else "Not Connected"}
	end
	return {wifiOn = macNetwork.wifiOn, connected = connected, ping = ping, bars = bars}
end

-- What a network menu calls the network: the Wi-Fi network's name, the game
-- (pretend Wi-Fi) or Ethernet
local function macNetworkName(state)
	if state.real then
		return state.name
	end
	return if state.wifiOn then (macNetwork.gameName or "Roblox") else "Ethernet"
end

local function macWifiIcon(state)
	if not state.wifiOn or not state.connected then
		return MACOS_ICONS.wifiOff
	end
	return ({[0] = MACOS_ICONS.wifi0, MACOS_ICONS.wifi1, MACOS_ICONS.wifi2, MACOS_ICONS.wifi})[state.bars]
end

-- fn() runs when the Wi-Fi switch changes; returns a function that stops it
local function macOnNetwork(fn)
	table.insert(macNetwork.listeners, fn)
	return function()
		local i = table.find(macNetwork.listeners, fn)
		if i then
			table.remove(macNetwork.listeners, i)
		end
	end
end

local function macSetWifi(on)
	if macNetwork.wifiOn == on then
		return
	end
	macNetwork.wifiOn = on
	for _, fn in ipairs(table.clone(macNetwork.listeners)) do
		task.spawn(fn)
	end
end

-- The Wi-Fi icon, filling `holder`: the lit bars over a faint full icon, so
-- unlit bars show greyed out like on a Mac. set(state, showEthernet) updates
-- it; with showEthernet, Wi-Fi off but still connected shows Ethernet.
local function macWifiGlyph(holder, color)
	local back = Instance.new("ImageLabel")
	back.BackgroundTransparency = 1
	back.Size = UDim2.fromScale(1, 1)
	back.Image = MACOS_ICONS.wifi
	back.ImageColor3 = color
	back.ImageTransparency = 0.68
	back.Parent = holder
	local front = back:Clone()
	front.ImageTransparency = 0
	front.Parent = holder
	local glyph = {}
	function glyph.set(state, showEthernet)
		-- (the PC's own Ethernet always shows as Ethernet; the pretend one only in menus)
		local ethernet = state.ethernet == true or (showEthernet and not state.wifiOn and state.connected)
		front.Image = if ethernet then MACOS_ICONS.ethernet else macWifiIcon(state)
		back.Visible = not ethernet and state.wifiOn and state.connected and state.bars < 3
	end
	function glyph.setColor(value)
		back.ImageColor3 = value
		front.ImageColor3 = value
	end
	glyph.set(macReadNetwork())
	return glyph
end

-- The battery icon, filling `holder` (about twice as wide as it's tall): an
-- outline filled as far as the PC's battery is charged (red when it's low),
-- or a charging battery while it charges. set(battery) takes
-- macHelper.battery(): nil (no helper) shows the "unknown" battery.
local function macBatteryGlyph(holder, color)
	local function icon(image)
		local label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(1.6, 1.6)
		label.SizeConstraint = Enum.SizeConstraint.RelativeYY
		label.Image = image
		label.ImageColor3 = color
		label.Parent = holder
		return label
	end
	local unknown = icon(MACOS_ICONS.batteryUnknown)
	local charging = icon("rbxassetid://10709774068") -- Lucide "battery-charging"
	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.46, 0.5)
	body.Size = UDim2.new(0.86, 0, 0.84, 0)
	body.Parent = holder
	local bodyCorner = Instance.new("UICorner")
	bodyCorner.CornerRadius = UDim.new(0.3, 0)
	bodyCorner.Parent = body
	local rim = Instance.new("UIStroke")
	rim.Color = color
	rim.Transparency = 0.45
	rim.Thickness = 1
	rim.Parent = body
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.AnchorPoint = Vector2.new(0, 0.5)
	fill.Position = UDim2.new(0, 2, 0.5, 0)
	fill.BackgroundColor3 = color
	fill.Parent = body
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.25, 0)
	fillCorner.Parent = fill
	local nub = Instance.new("Frame")
	nub.BorderSizePixel = 0
	nub.AnchorPoint = Vector2.new(0, 0.5)
	nub.Position = UDim2.new(1, 1, 0.5, 0)
	nub.Size = UDim2.new(0, 2, 0.36, 0)
	nub.BackgroundColor3 = color
	nub.BackgroundTransparency = 0.45
	nub.Parent = body
	local glyph = {}
	local shown = nil
	function glyph.set(battery)
		shown = battery
		local known = type(battery) == "table"
		unknown.Visible = battery == nil
		charging.Visible = known and battery.charging == true
		body.Visible = known and battery.charging ~= true
		if known then
			local f = math.clamp(tonumber(battery.percent) or 0, 0, 100) / 100
			fill.Size = UDim2.new(f, -4 * f, 1, -4)
			fill.BackgroundColor3 = if f <= 0.2 and not battery.plugged then Color3.fromRGB(255, 69, 58)
				elseif battery.saver then Color3.fromRGB(255, 204, 0)
				else color
		end
	end
	function glyph.setColor(value)
		color = value
		unknown.ImageColor3, charging.ImageColor3, rim.Color, nub.BackgroundColor3 = value, value, value, value
		glyph.set(shown)
	end
	glyph.set(macHelper.battery())
	return glyph
end

-- "87%, charging" and the like, for menus
local function macBatteryText(battery)
	if battery == nil then
		return "Unknown"
	elseif battery == false then
		return "No battery"
	end
	return math.floor(tonumber(battery.percent) or 0) .. "%"
end


-- ---------- Soft glow image, generated as a PNG at runtime ----------
-- Roblox has no radial gradients, so the wallpaper's soft shapes use this
-- white-to-transparent circle, tinted and stretched.
local MAC_CRC_TABLE = {}
for i = 0, 255 do
	local c = i
	for _ = 1, 8 do
		if bit32.band(c, 1) == 1 then
			c = bit32.bxor(0xEDB88320, bit32.rshift(c, 1))
		else
			c = bit32.rshift(c, 1)
		end
	end
	MAC_CRC_TABLE[i] = c
end

local function macCrc32(s)
	local c = 0xFFFFFFFF
	for i = 1, #s do
		c = bit32.bxor(MAC_CRC_TABLE[bit32.band(bit32.bxor(c, s:byte(i)), 0xFF)], bit32.rshift(c, 8))
	end
	return bit32.bxor(c, 0xFFFFFFFF)
end

local function macAdler32(s)
	local a, b = 1, 0
	for i = 1, #s do
		a = (a + s:byte(i)) % 65521
		b = (b + a) % 65521
	end
	return b * 65536 + a
end

local function macPngChunk(kind, data)
	return string.pack(">I4", #data) .. kind .. data .. string.pack(">I4", macCrc32(kind .. data))
end

-- PNG from raw scanlines (each row already starts with its filter byte).
-- The image data is stored uncompressed: no deflate needed, just framing.
local function macMakePng(width, height, colorType, raw)
	local parts = {"\120\1"} -- zlib header
	local pos, total = 1, #raw
	repeat
		local len = math.min(65535, total - pos + 1)
		local final = pos + len > total
		table.insert(parts, (if final then "\1" else "\0") .. string.pack("<I2<I2", len, bit32.bxor(len, 0xFFFF)))
		table.insert(parts, string.sub(raw, pos, pos + len - 1))
		pos += len
	until final
	table.insert(parts, string.pack(">I4", macAdler32(raw)))
	return "\137PNG\r\n\26\n"
		.. macPngChunk("IHDR", string.pack(">I4>I4", width, height) .. string.char(8, colorType, 0, 0, 0))
		.. macPngChunk("IDAT", table.concat(parts))
		.. macPngChunk("IEND", "")
end

local function makeGlowPng(size)
	local rows = table.create(size)
	for y = 0, size - 1 do
		local row = table.create(size + 1)
		row[1] = "\0" -- PNG filter type: none
		for x = 0, size - 1 do
			local dx = (x + 0.5) / size * 2 - 1
			local dy = (y + 0.5) / size * 2 - 1
			local t = 1 - math.min(1, math.sqrt(dx * dx + dy * dy))
			local alpha = math.floor(255 * t * t * (3 - 2 * t) + 0.5) -- smoothstep falloff
			row[#row + 1] = "\255" .. string.char(alpha)
		end
		rows[y + 1] = table.concat(row)
	end
	return macMakePng(size, size, 4, table.concat(rows)) -- 4 = gray + alpha
end

local function ensureMacFolder()
	if not isfolder(MACOS_FOLDER) then
		makefolder(MACOS_FOLDER)
	end
end

-- Every image this session has made (or found already made), with how to
-- make it again: System Settings > General > Redownload remakes them all
local macMadeImages = {list = {}, seen = {}}
function macMadeImages.remember(path, make)
	if not macMadeImages.seen[path] then
		macMadeImages.seen[path] = true
		table.insert(macMadeImages.list, {path = path, make = make})
	end
end

local function getMacGlowAsset()
	local path = MACOS_FOLDER .. "/softglow.png"
	macMadeImages.remember(path, getMacGlowAsset)
	if not isfile(path) then
		ensureMacFolder()
		writefile(path, makeGlowPng(128))
	end
	return macCustomAsset(path)
end

-- A smooth white disc with a slightly darker rim (tinted to each traffic
-- light's color). As an image it can stretch into a true oval, which a
-- rounded frame can't (its ends would be half circles on a straight middle).
local macDiscId = nil
local MAC_DISC_FILL = 27 / 32 -- how much of the image the disc spans
local function getMacDiscAsset()
	if macDiscId then
		return macDiscId
	end
	-- Small (close to the buttons' size on screen), so shrinking it doesn't
	-- leave a ragged edge, and with a clear margin: Roblox cuts the edges of a
	-- rotated image off sharply, which would notch a disc that touched them
	local path = MACOS_FOLDER .. "/disc_v3.png"
	macMadeImages.remember(path, function()
		macDiscId = nil
		getMacDiscAsset()
	end)
	if not isfile(path) then
		local size = 32
		local radius = MAC_DISC_FILL * size / 2 - 0.5
		local rows = table.create(size)
		for y = 0, size - 1 do
			local row = table.create(size + 1)
			row[1] = "\0"
			for x = 0, size - 1 do
				local d = math.sqrt((x + 0.5 - size / 2) ^ 2 + (y + 0.5 - size / 2) ^ 2)
				local coverage = math.clamp(radius - d + 0.5, 0, 1)
				-- The outermost pixels shade toward 82% for the rim
				local rim = math.clamp((d - (radius - 2)) / 1, 0, 1)
				local value = 1 - 0.18 * rim
				row[x + 2] = string.char(math.floor(value * 255 + 0.5), math.floor(coverage * 255 + 0.5))
			end
			rows[y + 1] = table.concat(row)
		end
		ensureMacFolder()
		writefile(path, macMakePng(size, size, 4, table.concat(rows))) -- 4 = gray + alpha
	end
	macDiscId = macCustomAsset(path)
	return macDiscId
end

local function getMacWallpaperAsset(force)
	if MACOS_WALLPAPER_URL == "" then
		return nil
	end
	local ext = if MACOS_WALLPAPER_URL:lower():match("%.jpe?g") then "jpg" else "png"
	local path = MACOS_FOLDER .. "/wallpaper." .. ext
	local urlPath = MACOS_FOLDER .. "/wallpaper_url.txt"
	-- Re-download only when the link changes (or Redownload asks)
	if force or not (isfile(path) and isfile(urlPath) and readfile(urlPath) == MACOS_WALLPAPER_URL) then
		local data = game:HttpGet(MACOS_WALLPAPER_URL)
		if #data < 1024 then
			error("wallpaper download looks broken (" .. #data .. " bytes)")
		end
		ensureMacFolder()
		writefile(path, data)
		writefile(urlPath, MACOS_WALLPAPER_URL)
	end
	return macCustomAsset(path)
end

-- System sounds, from the asset repo (assets/sounds/): the startup chime
-- plays on the startup screen, the log-in sound when you unlock the desktop,
-- the boop with every notification banner (Breeze when the PC helper
-- connects), and Ask's three: when a question is sent, when Claude starts
-- working on it, and when the answer comes. Saved next to the other assets,
-- so Music doesn't list them as songs.
local macSounds = {
	startup = "startup_chime.wav", login = "volume_mount.wav", notify = "boop.mp3", sync = "breeze.mp3",
	askLoading = "ask_loading.mp3", askGenerating = "ask_generating.mp3", askResponding = "ask_responding.mp3",
}
-- The ones macOS works without (a missing one is just quiet)
macSounds.optional = {macSounds.notify, macSounds.sync, macSounds.askLoading, macSounds.askGenerating, macSounds.askResponding}
function macSounds.get(fileName, force)
	local path = MACOS_FOLDER .. "/sound_" .. fileName
	if force or not isfile(path) then
		-- (the boop is tiny, under GitHub's 404-page size that downloadAsset skips by default)
		local data = downloadAsset({ASSET_BASE_URL .. "sounds/" .. fileName}, 1000)
		local mp3 = fileName:lower():match("%.mp3$") ~= nil
		local good = if mp3 then data:sub(1, 3) == "ID3" or data:byte(1) == 255 else data:sub(1, 4) == "RIFF"
		if not good then
			error(fileName .. " download looks broken (" .. #data .. " bytes)")
		end
		ensureMacFolder()
		writefile(path, data)
	end
	return macCustomAsset(path)
end
-- Plays one without waiting (downloading it first if it isn't saved yet).
-- Returns a handle whose stop(fade) cuts it off, or fades it out over `fade` s.
function macSounds.play(fileName, volume)
	local handle = {stopped = false}
	function handle.stop(fade)
		handle.stopped = true
		local sound = handle.sound
		if sound and sound.Parent then
			if fade then
				TweenService:Create(sound, TweenInfo.new(fade), {Volume = 0}):Play()
				game:GetService("Debris"):AddItem(sound, fade)
			else
				sound:Destroy()
			end
		end
	end
	task.spawn(function()
		local ok, id = pcall(macSounds.get, fileName)
		if not ok then
			warn("[coolui] couldn't play " .. fileName .. ": " .. tostring(id))
			return
		end
		if handle.stopped then
			return
		end
		local sound = Instance.new("Sound")
		sound.Name = "coolui_mac_sound"
		sound.SoundId = id
		sound.Volume = volume or 0.5
		sound.Parent = game:GetService("SoundService")
		handle.sound = sound
		sound:Play()
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		game:GetService("Debris"):AddItem(sound, 15)
	end)
	return handle
end

-- ---------- Wallpaper ----------
-- Recreates the look of the Tahoe wallpaper: a blue-to-beige sky with a big
-- blue glass wave sweeping from the bottom-left to the top-right. Everything
-- is described by this one table, which both builds the UI and powers
-- macWallpaperSampler (the exact color at any pixel, used by Liquid Glass).
local MAC_WALL = {
	-- Top-to-bottom sky gradient
	sky = {
		{0, Color3.fromRGB(100, 155, 215)}, {0.22, Color3.fromRGB(160, 170, 204)}, {0.4, Color3.fromRGB(212, 200, 160)},
		{0.75, Color3.fromRGB(206, 200, 166)}, {1, Color3.fromRGB(175, 196, 212)},
	},
	-- Soft glows {centerX, centerY, width, height (screen scale), color, transparency, rotation}
	skyGlows = {
		{0.07, 0.55, 0.5, 0.22, Color3.fromRGB(30, 150, 205), 0.05, -6}, -- teal hill
		{0.05, 0.68, 0.55, 0.15, Color3.fromRGB(35, 108, 215), 0.2, -4},
	},
	-- The wave is the inside of a huge circle off the bottom-right corner,
	-- fitted to the wave edge in the reference (sizes in screen heights)
	wave = {centerX = 4.139, centerY = 5.257, radius = 6.0, color = Color3.fromRGB(22, 92, 220)},
	waveGlows = {
		{0.63, 0.6, 0.55, 0.75, Color3.fromRGB(100, 170, 235), 0.35, -25}, -- light hump in the middle
		{0.93, 0.82, 0.42, 1.1, Color3.fromRGB(200, 214, 225), 0, -32}, -- pale shape, bottom-right
		{0.22, 1.03, 0.62, 0.42, Color3.fromRGB(175, 200, 222), 0, 8}, -- pale shape, bottom-left
		{0.86, 0.1, 0.62, 0.17, Color3.fromRGB(150, 215, 215), 0.2, -22}, -- cyan streak, top-right
		{0.97, 0.3, 0.42, 0.17, Color3.fromRGB(85, 175, 230), 0.3, -25},
		{0.47, 0.45, 0.45, 0.22, Color3.fromRGB(10, 60, 200), 0.45, -38}, -- deep blue along the edge
	},
	-- Rings around the wave's edge, bottom to top: start this far inside the
	-- edge and run outward for `thickness` (screen heights)
	rings = {
		{inset = 0.024, thickness = 0.016, color = Color3.fromRGB(10, 65, 205), transparency = 0.5}, -- deep band
		{inset = 0.006, thickness = 0.006, color = Color3.fromRGB(70, 145, 235), transparency = 0.35}, -- edge light
		{inset = 0, thickness = 0.0024, color = Color3.fromRGB(232, 243, 255), transparency = 0.1}, -- bright glass rim
	},
}

-- `offsetScale` (optional): a function giving the UIScale the wallpaper sits
-- under, for small previews inside the scaled desktop
local function buildMacWallpaper(parent, glowId, imageId, offsetScale)
	local wall = Instance.new("Frame")
	wall.Name = "Wallpaper"
	wall.Size = UDim2.fromScale(1, 1)
	wall.BackgroundColor3 = Color3.new(1, 1, 1)
	wall.BorderSizePixel = 0
	wall.ClipsDescendants = true
	wall.Parent = parent

	if imageId then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.ScaleType = Enum.ScaleType.Crop
		image.Image = imageId
		image.Parent = wall
		return wall
	end

	local skyKeypoints = {}
	for _, p in ipairs(MAC_WALL.sky) do
		table.insert(skyKeypoints, ColorSequenceKeypoint.new(p[1], p[2]))
	end
	local skyGradient = Instance.new("UIGradient")
	skyGradient.Rotation = 90
	skyGradient.Color = ColorSequence.new(skyKeypoints)
	skyGradient.Parent = wall

	local function glow(zIndex, spec)
		if not glowId then return end
		local g = Instance.new("ImageLabel")
		g.BackgroundTransparency = 1
		g.Image = glowId
		g.ImageColor3 = spec[5]
		g.ImageTransparency = spec[6]
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Position = UDim2.fromScale(spec[1], spec[2])
		g.Size = UDim2.fromScale(spec[3], spec[4])
		g.Rotation = spec[7] or 0
		g.ZIndex = zIndex
		g.Parent = wall
	end
	local function circle(name, zIndex)
		local c = Instance.new("Frame")
		c.Name = name
		c.BorderSizePixel = 0
		c.AnchorPoint = Vector2.new(0.5, 0.5)
		c.ZIndex = zIndex
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = c
		c.Parent = wall
		return c
	end

	for _, spec in ipairs(MAC_WALL.skyGlows) do
		glow(1, spec)
	end
	local wave = circle("Wave", 2)
	wave.BackgroundColor3 = MAC_WALL.wave.color
	for _, spec in ipairs(MAC_WALL.waveGlows) do
		glow(3, spec)
	end
	local rings = {}
	for i, spec in ipairs(MAC_WALL.rings) do
		local ring = circle("Ring" .. i, 3 + i)
		ring.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Color = spec.color
		stroke.Transparency = spec.transparency
		pcall(function()
			stroke.BorderStrokePosition = Enum.BorderStrokePosition.Outer -- grows outward from the circle
		end)
		stroke.Parent = ring
		rings[i] = {frame = ring, stroke = stroke, spec = spec}
	end

	local w = MAC_WALL.wave
	local function layout()
		local h = wall.AbsoluteSize.Y / (if offsetScale then offsetScale() else 1)
		local center = UDim2.fromOffset(w.centerX * h, w.centerY * h)
		wave.Size = UDim2.fromOffset(2 * w.radius * h, 2 * w.radius * h)
		wave.Position = center
		for _, ring in ipairs(rings) do
			local radius = (w.radius - ring.spec.inset) * h
			ring.frame.Size = UDim2.fromOffset(2 * radius, 2 * radius)
			ring.frame.Position = center
			ring.stroke.Thickness = math.max(1, ring.spec.thickness * h)
		end
	end
	layout()
	wall:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	return wall
end

-- Returns a function (x, y) -> r, g, b (0-1) giving the wallpaper's color at
-- a pixel, for a wallpaper of size width x height. Mirrors buildMacWallpaper.
local function macWallpaperSampler(width, height)
	local function prepGlows(list)
		local prepared = {}
		for _, spec in ipairs(list) do
			local rotation = math.rad(spec[7] or 0)
			table.insert(prepared, {
				x = spec[1] * width, y = spec[2] * height,
				invHalfW = 2 / (spec[3] * width), invHalfH = 2 / (spec[4] * height),
				cos = math.cos(rotation), sin = math.sin(rotation),
				r = spec[5].R, g = spec[5].G, b = spec[5].B,
				alpha = 1 - spec[6],
			})
		end
		return prepared
	end
	local skyGlows, waveGlows = prepGlows(MAC_WALL.skyGlows), prepGlows(MAC_WALL.waveGlows)
	local sky = MAC_WALL.sky
	local w = MAC_WALL.wave
	local waveX, waveY, waveRadius = w.centerX * height, w.centerY * height, w.radius * height
	local waveR, waveG, waveB = w.color.R, w.color.G, w.color.B
	local rings = {}
	for _, spec in ipairs(MAC_WALL.rings) do
		local inner = (w.radius - spec.inset) * height
		table.insert(rings, {
			inner = inner, outer = inner + math.max(1, spec.thickness * height),
			r = spec.color.R, g = spec.color.G, b = spec.color.B, alpha = 1 - spec.transparency,
		})
	end

	local function blendGlows(list, x, y, r, g, b)
		for _, glow in ipairs(list) do
			local dx, dy = x - glow.x, y - glow.y
			local u = (dx * glow.cos + dy * glow.sin) * glow.invHalfW
			local v = (dy * glow.cos - dx * glow.sin) * glow.invHalfH
			local d2 = u * u + v * v
			if d2 < 1 then
				local t = 1 - math.sqrt(d2)
				local a = t * t * (3 - 2 * t) * glow.alpha
				r += (glow.r - r) * a
				g += (glow.g - g) * a
				b += (glow.b - b) * a
			end
		end
		return r, g, b
	end

	return function(x, y)
		local t = math.clamp(y / height, 0, 1)
		local r, g, b
		for i = 2, #sky do
			if t <= sky[i][1] or i == #sky then
				local a, c = sky[i - 1], sky[i]
				local f = math.clamp((t - a[1]) / (c[1] - a[1]), 0, 1)
				r = a[2].R + (c[2].R - a[2].R) * f
				g = a[2].G + (c[2].G - a[2].G) * f
				b = a[2].B + (c[2].B - a[2].B) * f
				break
			end
		end
		r, g, b = blendGlows(skyGlows, x, y, r, g, b)
		local dx, dy = x - waveX, y - waveY
		local dist = math.sqrt(dx * dx + dy * dy)
		if dist <= waveRadius then
			r, g, b = waveR, waveG, waveB
		end
		r, g, b = blendGlows(waveGlows, x, y, r, g, b)
		for _, ring in ipairs(rings) do
			if dist >= ring.inner and dist <= ring.outer then
				r += (ring.r - r) * ring.alpha
				g += (ring.g - g) * ring.alpha
				b += (ring.b - b) * ring.alpha
			end
		end
		return r, g, b
	end
end

-- ---------- Liquid Glass ----------
-- Apple's Liquid Glass: a rim that bends and magnifies what's behind it (with
-- color fringing), a lightly frosted interior, and a bright fresnel rim with
-- glare glints. The math follows boatbomber's GlassmorphicUI (MPL-2.0,
-- github.com/boatbomber/GlassmorphicUI). GlassmorphicUI re-samples the screen
-- and re-renders every frame; here the backdrop is our own wallpaper, so each
-- glass shape is rendered once into a PNG and then costs nothing per frame.
-- Works for rounded frames (bakeMacGlass) and for text (the clock digits).
local MAC_GLASS = {
	thickness = 0.35, -- how far the lensing rim reaches in (fraction of the short side)
	refraction = 2.1, -- refractive index; 1 = no bending
	aberration = 0.2, -- color fringing in the rim
	frost = 0.06, -- blur radius (fraction of the short side)
	tint = Color3.new(1, 1, 1),
	tintAlpha = 0.12,
	fresnelSize = 0.1, fresnelHardness = 0.4, fresnelIntensity = 0.25,
	glareSize = 0.2, glareHardness = 0.4, glareIntensity = 0.7,
	glareConvergence = 0.9, glareOpposite = 0.5, glareAngle = -50,
}
-- Glass for text: lengths are fractions of the font size in pixels
local MAC_TEXT_GLASS = {
	thickness = 0.07, refraction = 2.1, aberration = 0.25, frost = 0.04, room = 0.08,
	tint = Color3.new(1, 1, 1), tintAlpha = 0.42,
	fresnelReach = 0.035, fresnelHardness = 0.4, fresnelIntensity = 0.5,
	glareReach = 0.055, glareHardness = 0.4, glareIntensity = 0.9,
	glareConvergence = 0.9, glareOpposite = 0.5, glareAngle = -50,
}
-- Glass for the Wi-Fi and battery menus: the Dock's clear glass, with the
-- lengths scaled down so the rim is about as wide as the Dock's (the menus
-- are about twice as tall), plus a little more frost behind the text
-- Spotlight's search bar: a capsule of glass with a strong lensing rim. Only
-- lightly tinted: a gradient over it darkens the top (see openSpotlight).
local MAC_SPOTLIGHT_GLASS = {
	thickness = 0.34, refraction = 2.1, aberration = 0.22,
	frost = 0.12,
	tint = Color3.fromRGB(14, 12, 12), tintAlpha = 0.3,
	fresnelSize = 0.1, fresnelHardness = 0.4, fresnelIntensity = 0.3,
	glareSize = 0.2, glareHardness = 0.4, glareIntensity = 0.55,
	glareConvergence = 0.9, glareOpposite = 0.5, glareAngle = -50,
}
local MAC_MENU_GLASS = {
	thickness = 0.18, refraction = 2.1, aberration = 0.2,
	frost = 0.05,
	tint = Color3.new(1, 1, 1), tintAlpha = 0.12,
	fresnelSize = 0.05, fresnelHardness = 0.4, fresnelIntensity = 0.25,
	glareSize = 0.1, glareHardness = 0.4, glareIntensity = 0.7,
	glareConvergence = 0.9, glareOpposite = 0.5, glareAngle = -50,
}
-- Over the bright 3D sky clear glass all but disappears, so there the menus
-- use the frosted glass macOS gives its menus: a light tint, more blur, and
-- dark text
local MAC_MENU_FROSTED_GLASS = {
	thickness = 0.18, refraction = 2.1, aberration = 0.2,
	frost = 0.1,
	tint = Color3.fromRGB(246, 246, 248), tintAlpha = 0.55,
	fresnelSize = 0.05, fresnelHardness = 0.4, fresnelIntensity = 0.3,
	glareSize = 0.1, glareHardness = 0.4, glareIntensity = 0.6,
	glareConvergence = 0.9, glareOpposite = 0.5, glareAngle = -50,
}
local MAC_GLASS_DISPLACEMENT = 0.05 * math.sqrt(2) * 1000 -- px per unit of bend
local MAC_GLASS_VERSION = 4 -- bump when the look changes so cached images refresh

local macSamplers = {}
local function macSamplerFor(width, height)
	local key = width .. "x" .. height
	macSamplers[key] = macSamplers[key] or macWallpaperSampler(width, height)
	return macSamplers[key]
end

-- The optics of one glass pixel, shared by the baked glass and the live glass
-- on the 3D scene. Returns optics(depth, nx, ny, reach) -> bend, light:
-- how far (px) the rim shifts what's seen through it, and how much rim light
-- (fresnel glow plus glare glints, 0-1) it catches. `depth` is how deep the
-- pixel is inside the shape, (nx, ny) its outward normal, and `reach` how far
-- a fetch may go (see p.reach). `p` holds pixel lengths (see macRoundedRectGlass).
local function macGlassOptics(p)
	local invRefraction = 1 / p.refraction
	local thickness = p.thickness
	local function edgeFactor(depth)
		if depth < 0 or depth >= thickness then
			return 0
		end
		local x = 1 - depth / thickness
		local sinI = x * x
		return math.tan(math.asin(sinI) - math.asin(sinI * invRefraction))
	end
	local maxScale = edgeFactor(0) * MAC_GLASS_DISPLACEMENT
	local function rimFactor(depth, k, hardness)
		local base = 1 + hardness - depth * k
		if base <= 0 then
			return 0
		end
		local b2 = base * base
		return math.min(b2 * b2 * base, 1)
	end
	local glareExponent = 0.1 + p.glareConvergence * 2
	local glareBias = math.rad(p.glareAngle) - math.pi / 4
	return function(depth, nx, ny, reach)
		local scale = edgeFactor(depth) * MAC_GLASS_DISPLACEMENT
		if maxScale > reach then
			scale = scale * math.max(0, reach) / maxScale
		end
		local wf = if p.fresnelK then rimFactor(depth, p.fresnelK, p.fresnelHardness) * p.fresnelIntensity * 0.7 else 0
		local wg = 0
		if p.glareK and (nx ~= 0 or ny ~= 0) then
			local geo = rimFactor(depth, p.glareK, p.glareHardness)
			if geo > 0 then
				local angle = math.atan2(-ny, nx)
				if angle < 0 then
					angle += 2 * math.pi
				end
				local a = (angle + glareBias) * 2
				local farside = (a > 1.5 * math.pi and a < 3.5 * math.pi) or a < -0.5 * math.pi
				local af = (0.5 + math.sin(a) * 0.5) * 1.2 * (if farside then p.glareOpposite else 1) * p.glareIntensity
				wg = math.clamp(af ^ glareExponent, 0, 1) * geo
			end
		end
		return scale, wf + wg - wf * wg
	end
end

-- The shared glass shader. `shapeAt(px, py)` gives, for pixel (px, py) of the
-- w x h image, how deep inside the shape it is (negative outside) and the
-- outward surface normal. `p` holds pixel lengths (see the wrappers below).
-- Returns the PNG file contents.
local function renderMacGlass(x0, y0, w, h, shapeAt, sample, p)
	local optics = macGlassOptics(p)
	local tintR, tintG, tintB = p.tint.R * p.tintAlpha, p.tint.G * p.tintAlpha, p.tint.B * p.tintAlpha
	local keep = 1 - p.tintAlpha

	-- Backdrop grid over the shape (plus room for the blur), sampled once and
	-- frosted with a separable gaussian
	local blurRadius = math.max(1, p.blur)
	local step = p.step
	local margin = math.ceil(blurRadius) + 2 * step
	local gridX, gridY = x0 - margin, y0 - margin
	local gridW = math.ceil((w + 2 * margin) / step) + 1
	local gridH = math.ceil((h + 2 * margin) / step) + 1
	local channels = {table.create(gridW * gridH), table.create(gridW * gridH), table.create(gridW * gridH)}
	for j = 0, gridH - 1 do
		for i = 0, gridW - 1 do
			local r, g, b = sample(gridX + i * step, gridY + j * step)
			local index = j * gridW + i + 1
			channels[1][index], channels[2][index], channels[3][index] = r, g, b
		end
	end
	local sigma = blurRadius / 3 / step
	if sigma > 0.3 then
		local kernelRadius = math.ceil(sigma * 3)
		local weights, total = {}, 0
		for k = -kernelRadius, kernelRadius do
			local weight = math.exp(-(k * k) / (2 * sigma * sigma))
			weights[k] = weight
			total += weight
		end
		for k = -kernelRadius, kernelRadius do
			weights[k] /= total
		end
		for c = 1, 3 do
			local src, tmp = channels[c], table.create(gridW * gridH)
			for j = 0, gridH - 1 do
				for i = 0, gridW - 1 do
					local sum = 0
					for k = -kernelRadius, kernelRadius do
						sum += src[j * gridW + math.clamp(i + k, 0, gridW - 1) + 1] * weights[k]
					end
					tmp[j * gridW + i + 1] = sum
				end
			end
			for j = 0, gridH - 1 do
				for i = 0, gridW - 1 do
					local sum = 0
					for k = -kernelRadius, kernelRadius do
						sum += tmp[math.clamp(j + k, 0, gridH - 1) * gridW + i + 1] * weights[k]
					end
					src[j * gridW + i + 1] = sum
				end
			end
		end
	end
	-- Bilinear read of one channel from the frosted grid at a screen position
	local function fetch(channel, x, y)
		local fx = math.clamp((x - gridX) / step, 0, gridW - 1.001)
		local fy = math.clamp((y - gridY) / step, 0, gridH - 1.001)
		local ix, iy = math.floor(fx), math.floor(fy)
		local tx, ty = fx - ix, fy - iy
		local data = channels[channel]
		local i00 = iy * gridW + ix + 1
		local top = data[i00] + (data[i00 + 1] - data[i00]) * tx
		local bottom = data[i00 + gridW] + (data[i00 + gridW + 1] - data[i00 + gridW]) * tx
		return top + (bottom - top) * ty
	end

	local aberrationR, aberrationB = 1 + p.aberration, 1 - p.aberration
	local rows = table.create(h)
	local char, floor = string.char, math.floor
	for py = 0, h - 1 do
		local row = table.create(w + 1)
		row[1] = "\0"
		for px = 0, w - 1 do
			local depth, nx, ny = shapeAt(px, py)
			local coverage = math.clamp(depth + 0.5, 0, 1)
			if coverage <= 0 then
				row[px + 2] = "\255\255\255\0"
			else
				-- Refraction: rim pixels show content from further inside
				local scale, white = optics(depth, nx, ny, p.reach(px, py, nx, ny))
				local x, y = x0 + px + 0.5, y0 + py + 0.5
				local r, g, b
				if scale > 0 then
					local dx, dy = -nx * scale, -ny * scale
					r = fetch(1, x + dx * aberrationR, y + dy * aberrationR)
					g = fetch(2, x + dx, y + dy)
					b = fetch(3, x + dx * aberrationB, y + dy * aberrationB)
				else
					r, g, b = fetch(1, x, y), fetch(2, x, y), fetch(3, x, y)
				end
				r, g, b = r * keep + tintR, g * keep + tintG, b * keep + tintB
				-- Rim light: fresnel glow plus two glare glints, mixed toward white
				r, g, b = r + (1 - r) * white, g + (1 - g) * white, b + (1 - b) * white
				row[px + 2] = char(
					floor(math.clamp(r, 0, 1) * 255 + 0.5),
					floor(math.clamp(g, 0, 1) * 255 + 0.5),
					floor(math.clamp(b, 0, 1) * 255 + 0.5),
					floor(coverage * 255 + 0.5)
				)
			end
		end
		rows[py + 1] = table.concat(row)
	end
	return macMakePng(w, h, 6, table.concat(rows)) -- 6 = RGBA
end

-- Shape and pixel lengths of a w x h rounded-rect glass (a pill by default):
-- returns shapeAt, p for renderMacGlass / macGlassOptics
local function macRoundedRectGlass(w, h, opts)
	local minAxis = math.min(w, h)
	local halfMin = minAxis / 2
	local radius = math.min(opts.cornerRadius or halfMin, halfMin)
	local halfW, halfH = w / 2, h / 2
	local innerX, innerY = halfW - radius, halfH - radius
	local room = 0.9 * halfMin
	local function rimK(size)
		return if size > 0 then (500 / size) ^ 2 / 1500 else nil
	end
	return function(px, py)
		local lx, ly = px + 0.5 - halfW, py + 0.5 - halfH
		local sx, sy = if lx < 0 then -1 else 1, if ly < 0 then -1 else 1
		local qx, qy = math.abs(lx) - innerX, math.abs(ly) - innerY
		if qx > 0 and qy > 0 then
			local len = math.sqrt(qx * qx + qy * qy)
			return radius - len, qx / len * sx, qy / len * sy
		elseif qx > qy then
			return radius - qx, sx, 0
		end
		return radius - qy, 0, sy
	end, {
		thickness = math.clamp(opts.thickness * minAxis, 1, minAxis),
		refraction = opts.refraction, aberration = opts.aberration,
		blur = opts.frost * minAxis,
		-- Fine enough that sharp backdrop edges (like the wave's rim) don't stair-step
		step = math.clamp(math.floor(minAxis / 32), 1, 4),
		-- Fetches may reach through the center to `room` beyond it, no further
		reach = function(px, py, nx, ny)
			return (px + 0.5 - halfW) * nx + (py + 0.5 - halfH) * ny + room
		end,
		tint = opts.tint, tintAlpha = opts.tintAlpha,
		fresnelK = rimK(opts.fresnelSize * minAxis), fresnelHardness = opts.fresnelHardness, fresnelIntensity = opts.fresnelIntensity,
		glareK = rimK(opts.glareSize * minAxis), glareHardness = opts.glareHardness, glareIntensity = opts.glareIntensity,
		glareConvergence = opts.glareConvergence, glareOpposite = opts.glareOpposite, glareAngle = opts.glareAngle,
	}
end

-- Glass for a rounded rect (a pill by default) at x0, y0, size w x h
local function renderMacGlassPng(x0, y0, w, h, sample, opts)
	local shapeAt, p = macRoundedRectGlass(w, h, opts or MAC_GLASS)
	return renderMacGlass(x0, y0, w, h, shapeAt, sample, p)
end

-- Just the rim light of a w x h rounded-rect glass, as white with alpha. The
-- live glass on the 3D scene only redraws what's behind it; this sharp layer
-- goes on top. Cached by size, since it doesn't depend on the backdrop.
local function bakeMacGlassRim(name, w, h, opts)
	w, h = math.max(2, math.round(w)), math.max(2, math.round(h))
	local path = string.format("%s/glassrim_v%d_%s_%dx%d_r%d.png", MACOS_FOLDER, MAC_GLASS_VERSION, name, w, h, math.round((opts.cornerRadius or 0) * 10))
	macMadeImages.remember(path, function()
		bakeMacGlassRim(name, w, h, opts)
	end)
	if not isfile(path) then
		local shapeAt, p = macRoundedRectGlass(w, h, opts)
		local optics = macGlassOptics(p)
		local rows = table.create(h)
		for py = 0, h - 1 do
			local row = table.create(w + 1)
			row[1] = "\0"
			for px = 0, w - 1 do
				local depth, nx, ny = shapeAt(px, py)
				local coverage = math.clamp(depth + 0.5, 0, 1)
				local alpha = 0
				if coverage > 0 then
					local _, white = optics(depth, nx, ny, p.reach(px, py, nx, ny))
					alpha = math.floor(white * coverage * 255 + 0.5)
				end
				row[px + 2] = "\255" .. string.char(alpha)
			end
			rows[py + 1] = table.concat(row)
		end
		ensureMacFolder()
		writefile(path, macMakePng(w, h, 4, table.concat(rows))) -- 4 = gray + alpha
	end
	return macCustomAsset(path)
end

-- Renders glass for a rect of a width x height wallpaper and returns an asset
-- id for an ImageLabel covering exactly that rect. Use for any frame that sits
-- on the wallpaper.
local function bakeMacGlass(name, x0, y0, w, h, width, height, opts)
	x0, y0, w, h = math.round(x0), math.round(y0), math.max(2, math.round(w)), math.max(2, math.round(h))
	local path = string.format("%s/glass_v%d_%s_%dx%d_%dx%d_%d_%d.png", MACOS_FOLDER, MAC_GLASS_VERSION, name, width, height, w, h, x0, y0)
	macMadeImages.remember(path, function()
		bakeMacGlass(name, x0, y0, w, h, width, height, opts)
	end)
	if not isfile(path) then
		ensureMacFolder()
		writefile(path, renderMacGlassPng(x0, y0, w, h, macSamplerFor(width, height), opts))
	end
	return macCustomAsset(path)
end

-- Where the lock screen's password field sits on a width x height screen
-- (mirrors the field's Position/Size in showMacLockScreen)
local function macPasswordFieldRect(width, height)
	local w, h = 0.17 * height, 0.032 * height
	return width * 0.5 - w / 2, height * 0.946 - h / 2, w, h
end

-- ---------- Liquid Glass text ----------
-- Glass needs each letter's real outline, which TextLabels don't expose. So
-- the clock downloads the open-source Inter Bold font (SIL Open Font License,
-- the closest free match to Apple's SF Pro) and reads the digit outlines
-- straight from the TrueType file.
-- The font comes from the asset repo (assets/fonts/Inter-Bold.ttf); this is the backup
local MACOS_CLOCK_FONT_BACKUP_URL = "https://cdn.jsdelivr.net/fontsource/fonts/inter@latest/latin-700-normal.ttf"
local MAC_CLOCK_CENTER_Y = 0.192 -- clock's vertical center (fraction of screen height)
local MAC_CLOCK_DIGIT_HEIGHT = 0.102 -- digit height (fraction of screen height), as in Tahoe
local macClockFont = nil -- parsed font, loaded by loadMacClockFont

-- Minimal TrueType reader: glyph outlines and advance widths, nothing more
local function parseTrueType(data)
	local function u8(o) return string.byte(data, o + 1) end
	local function i8(o) return (string.unpack(">i1", data, o + 1)) end
	local function u16(o) return (string.unpack(">I2", data, o + 1)) end
	local function i16(o) return (string.unpack(">i2", data, o + 1)) end
	local function u32(o) return (string.unpack(">I4", data, o + 1)) end

	local tables = {}
	for i = 0, u16(4) - 1 do
		local record = 12 + 16 * i
		tables[string.sub(data, record + 1, record + 4)] = u32(record + 8)
	end
	local head, hhea, hmtx = tables.head, tables.hhea, tables.hmtx
	local cmap, loca, glyf = tables.cmap, tables.loca, tables.glyf
	assert(head and hhea and hmtx and cmap and loca and glyf, "not a TrueType font")
	local unitsPerEm = u16(head + 18)
	local longLoca = i16(head + 50) == 1
	local numHMetrics = u16(hhea + 34)

	local format4
	for i = 0, u16(cmap + 2) - 1 do
		local offset = cmap + u32(cmap + 4 + 8 * i + 4)
		if u16(offset) == 4 then
			format4 = offset
			break
		end
	end
	assert(format4, "font has no format 4 character map")
	local segCountX2 = u16(format4 + 6)
	local ends = format4 + 14
	local starts = ends + segCountX2 + 2
	local deltas = starts + segCountX2
	local rangeOffsets = deltas + segCountX2

	local function glyphIndex(code)
		for seg = 0, segCountX2 / 2 - 1 do
			if code <= u16(ends + 2 * seg) then
				local start = u16(starts + 2 * seg)
				if code < start then
					return 0
				end
				local delta = i16(deltas + 2 * seg)
				local rangeOffset = u16(rangeOffsets + 2 * seg)
				if rangeOffset == 0 then
					return (code + delta) % 65536
				end
				local g = u16(rangeOffsets + 2 * seg + rangeOffset + 2 * (code - start))
				return if g == 0 then 0 else (g + delta) % 65536
			end
		end
		return 0
	end

	local function glyphOffsets(g)
		if longLoca then
			return glyf + u32(loca + 4 * g), glyf + u32(loca + 4 * g + 4)
		end
		return glyf + u16(loca + 2 * g) * 2, glyf + u16(loca + 2 * g + 2) * 2
	end

	-- Appends the glyph's contours (lists of {x, y, onCurve}, font units) to `contours`
	local function readGlyph(g, contours, dx, dy, scale, depth)
		local o, finish = glyphOffsets(g)
		if finish <= o or depth > 4 then return end
		local numContours = i16(o)
		if numContours >= 0 then
			local endPoints = {}
			for c = 0, numContours - 1 do
				endPoints[c + 1] = u16(o + 10 + 2 * c)
			end
			local numPoints = (endPoints[numContours] or -1) + 1
			local p = o + 10 + 2 * numContours
			p += 2 + u16(p) -- skip the hinting instructions
			local flags = {}
			while #flags < numPoints do
				local flag = u8(p)
				p += 1
				table.insert(flags, flag)
				if bit32.band(flag, 8) ~= 0 then -- repeated flag
					local count = u8(p)
					p += 1
					for _ = 1, count do
						table.insert(flags, flag)
					end
				end
			end
			local xs, ys = {}, {}
			local v = 0
			for i = 1, numPoints do
				local f = flags[i]
				if bit32.band(f, 2) ~= 0 then
					local b = u8(p)
					p += 1
					v += if bit32.band(f, 16) ~= 0 then b else -b
				elseif bit32.band(f, 16) == 0 then
					v += i16(p)
					p += 2
				end
				xs[i] = v
			end
			v = 0
			for i = 1, numPoints do
				local f = flags[i]
				if bit32.band(f, 4) ~= 0 then
					local b = u8(p)
					p += 1
					v += if bit32.band(f, 32) ~= 0 then b else -b
				elseif bit32.band(f, 32) == 0 then
					v += i16(p)
					p += 2
				end
				ys[i] = v
			end
			local first = 1
			for c = 1, numContours do
				local contour = {}
				for i = first, endPoints[c] + 1 do
					table.insert(contour, {xs[i] * scale + dx, ys[i] * scale + dy, bit32.band(flags[i], 1) ~= 0})
				end
				first = endPoints[c] + 2
				if #contour > 1 then
					table.insert(contours, contour)
				end
			end
		else
			-- Composite glyph (like ":"): place each component (offset + scale)
			local p = o + 10
			repeat
				local flag = u16(p)
				local component = u16(p + 2)
				p += 4
				local a, b
				if bit32.band(flag, 1) ~= 0 then
					a, b = i16(p), i16(p + 2)
					p += 4
				else
					a, b = i8(p), i8(p + 1)
					p += 2
				end
				local s = 1
				if bit32.band(flag, 8) ~= 0 then
					s = i16(p) / 16384
					p += 2
				elseif bit32.band(flag, 64) ~= 0 then
					s = i16(p) / 16384
					p += 4
				elseif bit32.band(flag, 128) ~= 0 then
					s = i16(p) / 16384
					p += 8
				end
				if bit32.band(flag, 2) == 0 then
					a, b = 0, 0 -- point-matched placement isn't supported
				end
				readGlyph(component, contours, dx + a * scale, dy + b * scale, scale * s, depth + 1)
			until bit32.band(flag, 32) == 0
		end
	end

	return {
		unitsPerEm = unitsPerEm,
		-- Returns the character's contours (font units, y up) and advance width
		glyph = function(character)
			local g = glyphIndex(utf8.codepoint(character))
			local contours = {}
			readGlyph(g, contours, 0, 0, 1, 0)
			return contours, u16(hmtx + 4 * math.min(g, numHMetrics - 1))
		end,
	}
end

local function loadMacClockFont(force)
	if macClockFont and not force then
		return macClockFont
	end
	local path = MACOS_FOLDER .. "/clockfont_inter700.ttf"
	if force or not isfile(path) then
		local data = downloadAsset({ASSET_BASE_URL .. "fonts/Inter-Bold.ttf", MACOS_CLOCK_FONT_BACKUP_URL}, 10000)
		if string.sub(data, 1, 4) ~= "\0\1\0\0" then
			error("clock font download looks broken (" .. #data .. " bytes)")
		end
		ensureMacFolder()
		writefile(path, data)
	end
	macClockFont = parseTrueType(readfile(path))
	return macClockFont
end

-- Signed-distance field of a glyph at a pixel size: for each pixel, how deep
-- inside the letter it is (negative outside) and the outward normal. Exact
-- within `band` px of the outline (where glass bends light), flat further in.
local function macGlyphField(contours, unitsPerEm, fontPx, band)
	local s = fontPx / unitsPerEm
	local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
	for _, contour in ipairs(contours) do
		for _, pt in ipairs(contour) do
			minX, maxX = math.min(minX, pt[1]), math.max(maxX, pt[1])
			minY, maxY = math.min(minY, pt[2]), math.max(maxY, pt[2])
		end
	end
	if minX == math.huge then
		return nil -- empty glyph (a space)
	end
	local margin = 3
	local w = math.ceil((maxX - minX) * s) + 2 * margin
	local h = math.ceil((maxY - minY) * s) + 2 * margin
	local offX, offY = margin - minX * s, margin + maxY * s -- pixel = (fx * s + offX, offY - fy * s)

	-- Flatten the outline (straight lines + quadratic curves) into segments
	local segments = {}
	local function addSegment(x1, y1, x2, y2)
		if x1 ~= x2 or y1 ~= y2 then
			table.insert(segments, {x1, y1, x2, y2})
		end
	end
	for _, contour in ipairs(contours) do
		local points = {}
		for i, pt in ipairs(contour) do
			points[i] = {pt[1] * s + offX, offY - pt[2] * s, pt[3]}
		end
		-- Two off-curve points in a row imply an on-curve point between them
		local expanded = {}
		local n = #points
		for i = 1, n do
			local current, nextPoint = points[i], points[i % n + 1]
			table.insert(expanded, current)
			if not current[3] and not nextPoint[3] then
				table.insert(expanded, {(current[1] + nextPoint[1]) / 2, (current[2] + nextPoint[2]) / 2, true})
			end
		end
		local m = #expanded
		local start
		for i = 1, m do
			if expanded[i][3] then
				start = i
				break
			end
		end
		if start then
			local i = start
			local x, y = expanded[start][1], expanded[start][2]
			local guard = 0
			repeat
				local j = i % m + 1
				local q = expanded[j]
				if q[3] then
					addSegment(x, y, q[1], q[2])
					x, y, i = q[1], q[2], j
				else
					local k = j % m + 1
					local e = expanded[k]
					local length = math.abs(q[1] - x) + math.abs(q[2] - y) + math.abs(e[1] - q[1]) + math.abs(e[2] - q[2])
					local steps = math.clamp(math.ceil(length / 3), 2, 16)
					local lx, ly = x, y
					for t = 1, steps do
						local u = t / steps
						local a, b, c = (1 - u) * (1 - u), 2 * (1 - u) * u, u * u
						local cx, cy = a * x + b * q[1] + c * e[1], a * y + b * q[2] + c * e[2]
						addSegment(lx, ly, cx, cy)
						lx, ly = cx, cy
					end
					x, y, i = e[1], e[2], k
				end
				guard += 1
			until i == start or guard > m + 2
		end
	end

	-- Nearest outline point for every pixel within `band` of a segment
	local count = w * h
	local best, toX, toY = table.create(count, math.huge), table.create(count, 0), table.create(count, 0)
	for _, sg in ipairs(segments) do
		local x1, y1, x2, y2 = sg[1], sg[2], sg[3], sg[4]
		local ex, ey = x2 - x1, y2 - y1
		local len2 = ex * ex + ey * ey
		local ix0 = math.max(0, math.floor(math.min(x1, x2) - band))
		local ix1 = math.min(w - 1, math.ceil(math.max(x1, x2) + band))
		local iy0 = math.max(0, math.floor(math.min(y1, y2) - band))
		local iy1 = math.min(h - 1, math.ceil(math.max(y1, y2) + band))
		for iy = iy0, iy1 do
			local cy = iy + 0.5
			local rowStart = iy * w + 1
			for ix = ix0, ix1 do
				local cx = ix + 0.5
				local t = ((cx - x1) * ex + (cy - y1) * ey) / len2
				if t < 0 then
					t = 0
				elseif t > 1 then
					t = 1
				end
				local qx, qy = x1 + ex * t - cx, y1 + ey * t - cy
				local d2 = qx * qx + qy * qy
				local index = rowStart + ix
				if d2 < best[index] then
					best[index], toX[index], toY[index] = d2, qx, qy
				end
			end
		end
	end

	-- Inside/outside by scanline (non-zero winding), then signed depth + normal
	local depth, normalX, normalY = table.create(count, 0), table.create(count, 0), table.create(count, 0)
	for iy = 0, h - 1 do
		local cy = iy + 0.5
		local crossings = {}
		for _, sg in ipairs(segments) do
			local y1, y2 = sg[2], sg[4]
			if (y1 <= cy and cy < y2) or (y2 <= cy and cy < y1) then
				table.insert(crossings, {sg[1] + (cy - y1) * (sg[3] - sg[1]) / (y2 - y1), if y2 > y1 then 1 else -1})
			end
		end
		table.sort(crossings, function(a, b)
			return a[1] < b[1]
		end)
		local winding, ci = 0, 1
		for ix = 0, w - 1 do
			local cx = ix + 0.5
			while crossings[ci] and crossings[ci][1] <= cx do
				winding += crossings[ci][2]
				ci += 1
			end
			local index = iy * w + ix + 1
			local inside = winding ~= 0
			local d = math.sqrt(best[index])
			if d == math.huge then
				depth[index] = if inside then band + 1 else -(band + 1)
			else
				depth[index] = if inside then d else -d
				if d > 1e-6 then
					-- toward the outline is outward for inside pixels
					local sign = if inside then 1 / d else -1 / d
					normalX[index], normalY[index] = toX[index] * sign, toY[index] * sign
				end
			end
		end
	end
	return {w = w, h = h, originX = offX, baselineY = offY, depth = depth, normalX = normalX, normalY = normalY}
end

-- Where each clock character goes for `text` on a width x height screen
local function macClockLayout(text, width, height)
	local font = loadMacClockFont()
	local zero = font.glyph("0")
	local digitTop = 0
	for _, contour in ipairs(zero) do
		for _, pt in ipairs(contour) do
			digitTop = math.max(digitTop, pt[2])
		end
	end
	local digitHeight = MAC_CLOCK_DIGIT_HEIGHT * height
	local fontPx = math.round(digitHeight / (digitTop / font.unitsPerEm))
	local scale = fontPx / font.unitsPerEm
	local baselineY = height * MAC_CLOCK_CENTER_Y + digitHeight / 2
	local advances, total = {}, 0
	for i = 1, #text do
		local _, advance = font.glyph(string.sub(text, i, i))
		advances[i] = advance * scale
		total += advances[i]
	end
	local placements, x = {}, width / 2 - total / 2
	for i = 1, #text do
		table.insert(placements, {char = string.sub(text, i, i), fontPx = fontPx, originX = x, baselineY = baselineY})
		x += advances[i]
	end
	return placements
end

local macGlyphFields = {}
-- Renders one clock character in glass at its screen spot. Returns the asset
-- id and the image's position and size, or nil for an empty glyph.
local function bakeMacClockGlyph(placement, width, height)
	local font = loadMacClockFont()
	local fontPx = placement.fontPx
	local band = math.ceil(math.max(MAC_TEXT_GLASS.thickness, MAC_TEXT_GLASS.fresnelReach, MAC_TEXT_GLASS.glareReach) * fontPx) + 2
	local key = placement.char .. "_" .. fontPx
	local field = macGlyphFields[key]
	if field == nil then
		local contours = font.glyph(placement.char)
		field = macGlyphField(contours, font.unitsPerEm, fontPx, band) or false
		macGlyphFields[key] = field
	end
	if not field then
		return nil
	end
	local x0 = math.round(placement.originX - field.originX)
	local y0 = math.round(placement.baselineY - field.baselineY)
	local name = if placement.char == ":" then "colon" else placement.char
	local path = string.format("%s/glass_v%d_clock_%s_%d_%dx%d_%d_%d.png", MACOS_FOLDER, MAC_GLASS_VERSION, name, fontPx, width, height, x0, y0)
	macMadeImages.remember(path, function()
		bakeMacClockGlyph(placement, width, height)
	end)
	if not isfile(path) then
		local t = MAC_TEXT_GLASS
		local w, depthMap, normalX, normalY = field.w, field.depth, field.normalX, field.normalY
		local room = t.room * fontPx
		ensureMacFolder()
		writefile(path, renderMacGlass(x0, y0, field.w, field.h, function(px, py)
			local index = py * w + px + 1
			return depthMap[index], normalX[index], normalY[index]
		end, macSamplerFor(width, height), {
			thickness = t.thickness * fontPx, refraction = t.refraction, aberration = t.aberration,
			blur = t.frost * fontPx, step = 2,
			reach = function()
				return room
			end,
			tint = t.tint, tintAlpha = t.tintAlpha,
			fresnelK = (1 + t.fresnelHardness) / (t.fresnelReach * fontPx), fresnelHardness = t.fresnelHardness, fresnelIntensity = t.fresnelIntensity,
			glareK = (1 + t.glareHardness) / (t.glareReach * fontPx), glareHardness = t.glareHardness, glareIntensity = t.glareIntensity,
			glareConvergence = t.glareConvergence, glareOpposite = t.glareOpposite, glareAngle = t.glareAngle,
		}))
	end
	return macCustomAsset(path), x0, y0, field.w, field.h
end

-- ---------- Lock screen ----------
-- Shows the lock screen on the session's ScreenGui (see createMacSession) and
-- returns once it's unlocked. `boot`: fade in from black (Restart); the first
-- lock screen fades in out of the loader instead.
local function showMacLockScreen(session, boot)
	local gui = session.gui
	local assets = session.assets

	local alive = true
	local connections = {}

	local backgroundMode = session.mode

	local ui = Instance.new("Frame")
	ui.Name = "LockScreen"
	ui.BackgroundTransparency = 1
	ui.Size = UDim2.fromScale(1, 1)
	ui.ZIndex = 3
	ui.Parent = gui

	local function label(text, weight, centerY, height, width)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, centerY)
		l.Size = UDim2.fromScale(width, height)
		l.FontFace = macFont(weight)
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = Color3.new(1, 1, 1)
		l.Parent = ui
		return l
	end

	-- Date and the big glass clock
	local dateLabel = label("", Enum.FontWeight.SemiBold, 0.107, 0.034, 0.5)
	dateLabel.TextTransparency = 0.04
	-- Roblox caps text at size 100, so the clock is drawn at 100 and scaled up
	-- to match Tahoe (digits about 10% of the screen height)
	local clock = label("", Enum.FontWeight.Bold, 0.192, 0, 0)
	clock.TextScaled = false
	clock.TextSize = 100
	clock.Size = UDim2.fromOffset(420, 118)
	clock.TextTransparency = 0.06
	local clockScale = Instance.new("UIScale")
	clockScale.Parent = clock
	local function layoutClock()
		clockScale.Scale = gui.AbsoluteSize.Y * 0.1435 / 100
	end
	layoutClock()
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutClock))
	local clockGlass = Instance.new("UIGradient")
	clockGlass.Rotation = 90
	clockGlass.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(208, 222, 242))
	clockGlass.Transparency = NumberSequence.new(0, 0.28)
	clockGlass.Parent = clock
	local clockRim = Instance.new("UIStroke")
	clockRim.Color = Color3.new(1, 1, 1)
	clockRim.Transparency = 0.55
	clockRim.Thickness = 1.5
	clockRim.Parent = clock

	-- Liquid Glass clock: every digit is real glass, rendered from the font's
	-- outlines against the wallpaper. Falls back to the text clock above if
	-- the font couldn't load (or a custom wallpaper image is in use).
	local glassClock = Instance.new("Frame")
	glassClock.Name = "GlassClock"
	glassClock.BackgroundTransparency = 1
	glassClock.Size = UDim2.fromScale(1, 1)
	glassClock.Parent = ui
	local glassClockOn = assets.clockFont == true and assets.glow ~= nil and assets.wallpaper == nil
	local glassClockKey = nil
	local glassDigits = {}
	-- The glass is rendered against the wallpaper, so over the 3D scene the
	-- frosted text clock is used instead. `time`: crossfade the two clocks
	-- (along with the background) instead of switching at once.
	local clockFade = 0
	local function applyClockStyle(time)
		local useGlass = glassClockOn and backgroundMode == "wallpaper"
		clockFade += 1
		local fadeId = clockFade
		local function settle()
			glassClock.Visible = useGlass
			clock.Visible = not useGlass
			for _, image in ipairs(glassDigits) do
				image.ImageTransparency = 0
			end
			clock.TextTransparency = 0.06
			clockRim.Transparency = 0.55
		end
		if not time or (glassClock.Visible == useGlass and clock.Visible ~= useGlass) then
			settle()
			return
		end
		local info = TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		local glassTarget = if useGlass then 0 else 1
		if useGlass then
			for _, image in ipairs(glassDigits) do
				image.ImageTransparency = 1
			end
		else
			clock.TextTransparency = 1
			clockRim.Transparency = 1
		end
		glassClock.Visible = true
		clock.Visible = true
		for _, image in ipairs(glassDigits) do
			TweenService:Create(image, info, {ImageTransparency = glassTarget}):Play()
		end
		TweenService:Create(clock, info, {TextTransparency = if useGlass then 1 else 0.06}):Play()
		TweenService:Create(clockRim, info, {Transparency = if useGlass then 1 else 0.55}):Play()
		task.delay(time, function()
			if fadeId == clockFade and alive then
				settle()
			end
		end)
	end
	applyClockStyle()
	local function useTextClock(reason)
		warn("[coolui] glass clock unavailable, using the text clock: " .. tostring(reason))
		glassClockOn = false
		applyClockStyle()
	end
	local function updateGlassClock()
		if not glassClockOn then return end
		local size = gui.AbsoluteSize
		local text = DateTime.now():FormatLocalTime("h:mm", "en-us")
		local key = text .. "@" .. size.X .. "x" .. size.Y
		if key == glassClockKey then return end
		glassClockKey = key
		task.spawn(function()
			local ok, results = pcall(function()
				local placed = {}
				for _, placement in ipairs(macClockLayout(text, size.X, size.Y)) do
					local id, x, y, w, h = bakeMacClockGlyph(placement, size.X, size.Y)
					if id then
						table.insert(placed, {id, x, y, w, h})
					end
					task.wait() -- spread any new renders over several frames
				end
				return placed
			end)
			if glassClockKey ~= key or not alive then return end -- a newer time/size took over
			if not ok then
				useTextClock(results)
				return
			end
			for i, r in ipairs(results) do
				local image = glassDigits[i]
				if not image then
					image = Instance.new("ImageLabel")
					image.BackgroundTransparency = 1
					image.Parent = glassClock
					glassDigits[i] = image
				end
				image.Image = r[1]
				image.Position = UDim2.fromOffset(r[2], r[3])
				image.Size = UDim2.fromOffset(r[4], r[5])
			end
			for i = #results + 1, #glassDigits do
				glassDigits[i]:Destroy()
				glassDigits[i] = nil
			end
		end)
	end

	local function updateClock()
		local now = DateTime.now()
		clock.Text = now:FormatLocalTime("h:mm", "en-us")
		dateLabel.Text = now:FormatLocalTime("ddd MMM D", "en-us")
		updateGlassClock()
	end
	updateClock()
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateGlassClock))
	task.spawn(function()
		while alive do
			task.wait(1)
			if alive then
				updateClock()
			end
		end
	end)

	-- Top-right status items: keyboard input source, Wi-Fi, battery
	local statusBar = Instance.new("Frame")
	statusBar.BackgroundTransparency = 1
	statusBar.AnchorPoint = Vector2.new(1, 0)
	statusBar.Position = UDim2.new(1, -14, 0, 6)
	statusBar.Size = UDim2.fromScale(0.4, 0.022)
	statusBar.Parent = ui
	local statusList = Instance.new("UIListLayout")
	statusList.FillDirection = Enum.FillDirection.Horizontal
	statusList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	statusList.VerticalAlignment = Enum.VerticalAlignment.Center
	statusList.SortOrder = Enum.SortOrder.LayoutOrder
	statusList.Padding = UDim.new(0, 12)
	statusList.Parent = statusBar
	local inputSource = Instance.new("TextLabel")
	inputSource.BackgroundTransparency = 1
	inputSource.AutomaticSize = Enum.AutomaticSize.X
	inputSource.Size = UDim2.fromScale(0, 1)
	inputSource.FontFace = macFont(Enum.FontWeight.SemiBold)
	inputSource.Text = "U.S."
	inputSource.TextColor3 = Color3.new(1, 1, 1)
	inputSource.LayoutOrder = 1
	inputSource.Parent = statusBar
	local wifiHolder = Instance.new("Frame")
	wifiHolder.BackgroundTransparency = 1
	wifiHolder.Size = UDim2.fromScale(0.78, 0.78)
	wifiHolder.SizeConstraint = Enum.SizeConstraint.RelativeYY
	wifiHolder.LayoutOrder = 2
	wifiHolder.Parent = statusBar
	local wifiGlyph = macWifiGlyph(wifiHolder, Color3.new(1, 1, 1))
	-- The PC's battery with the PC helper running (none on a desktop PC),
	-- otherwise the "unknown" battery
	local battery = Instance.new("Frame")
	battery.BackgroundTransparency = 1
	battery.Size = UDim2.fromScale(1.5, 0.62)
	battery.SizeConstraint = Enum.SizeConstraint.RelativeYY
	battery.LayoutOrder = 3
	battery.Parent = statusBar
	local batteryGlyph = macBatteryGlyph(battery, Color3.new(1, 1, 1))
	macHelper.start()
	task.spawn(function()
		while alive do
			task.wait(1)
			if alive then
				wifiGlyph.set(macReadNetwork())
				local level = macHelper.battery()
				batteryGlyph.set(level)
				battery.Visible = level ~= false
			end
		end
	end)
	local function layoutStatus()
		inputSource.TextSize = math.max(10, math.floor(gui.AbsoluteSize.Y * 0.016))
	end
	layoutStatus()
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutStatus))

	-- Bottom: profile picture, name, and the password hint/field
	local avatar = Instance.new("ImageLabel")
	avatar.AnchorPoint = Vector2.new(0.5, 0.5)
	avatar.Position = UDim2.fromScale(0.5, 0.873)
	avatar.Size = UDim2.fromScale(0.052, 0.052)
	avatar.SizeConstraint = Enum.SizeConstraint.RelativeYY
	avatar.BackgroundColor3 = Color3.fromRGB(175, 188, 205)
	avatar.BorderSizePixel = 0
	avatar.Image = assets.avatar or ""
	avatar.Parent = ui
	local avatarCorner = Instance.new("UICorner")
	avatarCorner.CornerRadius = UDim.new(1, 0)
	avatarCorner.Parent = avatar

	local nameLabel = label(player.DisplayName, Enum.FontWeight.Bold, 0.915, 0.0145, 0.4)
	local hint = label("Touch ID or Enter Password", Enum.FontWeight.Medium, 0.937, 0.0125, 0.4)
	hint.TextTransparency = 0.12

	-- Password field: a Liquid Glass pill that appears when you click or press a key
	-- (position/size must match macPasswordFieldRect)
	local field = Instance.new("Frame")
	field.AnchorPoint = Vector2.new(0.5, 0.5)
	field.Position = UDim2.fromScale(0.5, 0.946)
	field.Size = UDim2.fromScale(0.17, 0.032)
	field.SizeConstraint = Enum.SizeConstraint.RelativeYY
	field.BackgroundColor3 = Color3.new(1, 1, 1)
	field.Visible = false
	field.Parent = ui
	local fieldCorner = Instance.new("UICorner")
	fieldCorner.CornerRadius = UDim.new(1, 0)
	fieldCorner.Parent = field
	local fieldRim = Instance.new("UIStroke")
	fieldRim.Color = Color3.new(1, 1, 1)
	fieldRim.Parent = field

	-- The glass is rendered once against the wallpaper. With a custom wallpaper
	-- image we can't know what's behind it, so that falls back to a frosted pill.
	local glassPane = Instance.new("ImageLabel")
	glassPane.Name = "GlassPane"
	glassPane.BackgroundTransparency = 1
	glassPane.Size = UDim2.fromScale(1, 1)
	glassPane.ZIndex = 0
	glassPane.Parent = field
	local glassReady = false
	-- Fill, rim and glass-pane transparency: Liquid Glass on the wallpaper,
	-- a frosted pill over the 3D scene (or when the glass isn't available)
	local function fieldStyle()
		if glassReady and backgroundMode == "wallpaper" then
			return 1, 1, 0
		end
		return 0.78, 0.6, 1
	end
	local function setGlass(id)
		glassPane.Image = id
		glassReady = true
	end
	local function bakeFieldGlass()
		if assets.wallpaper or not assets.glow then return end
		local size = gui.AbsoluteSize
		local ok, id = pcall(function()
			if assets.fieldGlass and assets.fieldGlass.size == size then
				return assets.fieldGlass.id
			end
			local x, y, w, h = macPasswordFieldRect(size.X, size.Y)
			return bakeMacGlass("field", x, y, w, h, size.X, size.Y)
		end)
		if ok then
			setGlass(id)
		else
			warn("[coolui] liquid glass failed: " .. tostring(id))
		end
	end
	bakeFieldGlass()
	-- `time`: crossfade to the new style along with the background
	local function applyFieldStyle(time)
		local fill, rim, pane = fieldStyle()
		if time then
			local info = TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			TweenService:Create(field, info, {BackgroundTransparency = fill}):Play()
			TweenService:Create(fieldRim, info, {Transparency = rim}):Play()
			TweenService:Create(glassPane, info, {ImageTransparency = pane}):Play()
			return
		end
		field.BackgroundTransparency = fill
		fieldRim.Transparency = rim
		glassPane.ImageTransparency = pane
	end
	applyFieldStyle()
	-- Re-render the glass if the screen size changes
	local rebakeQueued = false
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if rebakeQueued then return end
		rebakeQueued = true
		task.delay(0.4, function()
			rebakeQueued = false
			if alive then
				bakeFieldGlass()
			end
		end)
	end))

	local box = Instance.new("TextBox")
	box.BackgroundTransparency = 1
	box.Size = UDim2.fromScale(1, 1)
	box.ClearTextOnFocus = false
	box.Text = ""
	box.PlaceholderText = "Enter Password"
	box.PlaceholderColor3 = Color3.fromRGB(232, 238, 250)
	box.TextColor3 = Color3.new(1, 1, 1)
	box.FontFace = macFont(Enum.FontWeight.Medium)
	box.TextScaled = true
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = field
	local boxPadding = Instance.new("UIPadding")
	boxPadding.PaddingLeft = UDim.new(0.09, 0)
	boxPadding.PaddingRight = UDim.new(0.2, 0)
	boxPadding.PaddingTop = UDim.new(0.24, 0)
	boxPadding.PaddingBottom = UDim.new(0.24, 0)
	boxPadding.Parent = box

	local submit = Instance.new("ImageButton")
	submit.BackgroundTransparency = 1
	submit.AnchorPoint = Vector2.new(1, 0.5)
	submit.Position = UDim2.new(1, -4, 0.5, 0)
	submit.Size = UDim2.fromScale(0.76, 0.76)
	submit.SizeConstraint = Enum.SizeConstraint.RelativeYY
	submit.Image = MACOS_ICONS.submit
	submit.ImageColor3 = Color3.new(1, 1, 1)
	submit.ImageTransparency = 0.15
	submit.Visible = false
	submit.Parent = field

	-- Mask what's typed with dots; the real characters are kept in `typed`
	local DOT = "•"
	local typed = {}
	local masking = false
	local function setMasked()
		masking = true
		box.Text = string.rep(DOT, #typed)
		box.CursorPosition = #box.Text + 1
		masking = false
		submit.Visible = #typed > 0
	end
	table.insert(connections, box:GetPropertyChangedSignal("Text"):Connect(function()
		if masking then return end
		local text = box.Text
		local newChars = text:gsub(DOT, "")
		local _, dotCount = text:gsub(DOT, "")
		while #typed > dotCount do
			table.remove(typed)
		end
		for _, code in utf8.codes(newChars) do
			table.insert(typed, utf8.char(code))
		end
		setMasked()
	end))

	local fieldShown = false
	local unlocked = false
	local fieldHome = field.Position

	local function showField()
		if unlocked then return end
		if not fieldShown then
			fieldShown = true
			hint.Visible = false
			field.Visible = true
			local fill, rim, pane = fieldStyle()
			field.BackgroundTransparency = 1
			fieldRim.Transparency = 1
			glassPane.ImageTransparency = 1
			TweenService:Create(field, TweenInfo.new(0.2), {BackgroundTransparency = fill}):Play()
			TweenService:Create(fieldRim, TweenInfo.new(0.2), {Transparency = rim}):Play()
			TweenService:Create(glassPane, TweenInfo.new(0.2), {ImageTransparency = pane}):Play()
		end
		box:CaptureFocus()
	end
	local function hideField()
		fieldShown = false
		table.clear(typed)
		setMasked()
		box:ReleaseFocus()
		field.Visible = false
		hint.Visible = true
	end
	-- The macOS "wrong password" shake
	local function shake()
		task.spawn(function()
			for _, dx in ipairs({-14, 12, -9, 7, -4, 0}) do
				TweenService:Create(field, TweenInfo.new(0.05), {Position = fieldHome + UDim2.fromOffset(dx, 0)}):Play()
				task.wait(0.05)
			end
		end)
	end
	local function submitPassword()
		if unlocked then return end
		local entered = table.concat(typed)
		if #typed == 0 or (MACOS_PASSWORD ~= "" and entered ~= MACOS_PASSWORD) then
			table.clear(typed)
			setMasked()
			shake()
			box:CaptureFocus()
			return
		end
		unlocked = true
		box:ReleaseFocus()
	end
	table.insert(connections, box.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			submitPassword()
		end
	end))
	table.insert(connections, submit.MouseButton1Click:Connect(submitPassword))
	-- Background switch (bottom-right): Tahoe wallpaper <-> the live 3D scene
	local switch = Instance.new("TextButton")
	switch.Name = "BackgroundSwitch"
	switch.AutoButtonColor = false
	switch.Text = ""
	switch.AnchorPoint = Vector2.new(1, 1)
	switch.Position = UDim2.new(1, -18, 1, -18)
	switch.Size = UDim2.fromScale(0.15, 0.034)
	switch.SizeConstraint = Enum.SizeConstraint.RelativeYY
	switch.BackgroundColor3 = Color3.new(1, 1, 1)
	switch.BackgroundTransparency = 0.8
	switch.Parent = ui
	local switchCorner = Instance.new("UICorner")
	switchCorner.CornerRadius = UDim.new(1, 0)
	switchCorner.Parent = switch
	local switchRim = Instance.new("UIStroke")
	switchRim.Color = Color3.new(1, 1, 1)
	switchRim.Transparency = 0.6
	switchRim.Parent = switch
	local switchIcon = Instance.new("ImageLabel")
	switchIcon.BackgroundTransparency = 1
	switchIcon.AnchorPoint = Vector2.new(0, 0.5)
	switchIcon.Position = UDim2.fromScale(0.08, 0.5)
	switchIcon.Size = UDim2.fromScale(0.58, 0.58)
	switchIcon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	switchIcon.ImageColor3 = Color3.new(1, 1, 1)
	switchIcon.Parent = switch
	local switchLabel = Instance.new("TextLabel")
	switchLabel.BackgroundTransparency = 1
	switchLabel.AnchorPoint = Vector2.new(0, 0.5)
	switchLabel.Position = UDim2.fromScale(0.25, 0.5)
	switchLabel.Size = UDim2.fromScale(0.68, 0.46)
	switchLabel.FontFace = macFont(Enum.FontWeight.Medium)
	switchLabel.TextScaled = true
	switchLabel.TextXAlignment = Enum.TextXAlignment.Left
	switchLabel.TextColor3 = Color3.new(1, 1, 1)
	switchLabel.Parent = switch
	local function updateSwitch()
		-- Shows what clicking switches to
		if backgroundMode == "wallpaper" then
			switchIcon.Image = MACOS_ICONS.scene
			switchLabel.Text = "Show 3D scene"
		else
			switchIcon.Image = MACOS_ICONS.wallpaper
			switchLabel.Text = "Show wallpaper"
		end
	end
	table.insert(connections, switch.MouseEnter:Connect(function()
		TweenService:Create(switch, TweenInfo.new(0.15), {BackgroundTransparency = 0.68}):Play()
	end))
	table.insert(connections, switch.MouseLeave:Connect(function()
		TweenService:Create(switch, TweenInfo.new(0.15), {BackgroundTransparency = 0.8}):Play()
	end))

	-- The 3D scene's sky is nearly white, so a soft shade at the top keeps the
	-- white date, clock and status icons readable (3D scene only)
	local sceneShade = Instance.new("Frame")
	sceneShade.Name = "SceneShade"
	sceneShade.BackgroundColor3 = Color3.new(0, 0, 0)
	sceneShade.BorderSizePixel = 0
	sceneShade.Size = UDim2.fromScale(1, 1)
	sceneShade.ZIndex = 0
	sceneShade.Parent = ui
	local shadeGradient = Instance.new("UIGradient")
	shadeGradient.Rotation = 90
	shadeGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(0.22, 0.62),
		NumberSequenceKeypoint.new(0.45, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	shadeGradient.Parent = sceneShade

	-- The session swaps the wallpaper and the 3D scene; the lock screen restyles
	-- its clock, password field and shade to match, crossfading along with it
	local function applyBackground(mode, animate)
		backgroundMode = mode
		updateSwitch()
		local shadeTransparency = if mode == "wallpaper" then 1 else 0
		if not animate then
			sceneShade.BackgroundTransparency = shadeTransparency
			applyClockStyle()
			applyFieldStyle()
			return
		end
		TweenService:Create(sceneShade, TweenInfo.new(session.fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {BackgroundTransparency = shadeTransparency}):Play()
		applyClockStyle(session.fadeTime)
		applyFieldStyle(session.fadeTime)
	end
	applyBackground(backgroundMode, false)
	local stopBackground = session.onBackground(applyBackground)
	table.insert(connections, switch.MouseButton1Click:Connect(function()
		if unlocked then return end
		task.spawn(session.setBackground, if backgroundMode == "wallpaper" then "scene" else "wallpaper", true)
	end))

	table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
		if unlocked then return end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			-- Clicks on buttons (like the background switch) don't open the field
			if processed then return end
			showField()
		elseif kind == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.Escape then
				if fieldShown then
					hideField()
				end
			elseif not fieldShown then
				showField()
			end
		end
	end))

	-- Coming in: out of the loader (its backdrop fades away), up from black
	-- (Restart), or over the desktop's background (Lock Screen, Log Out) -
	-- while the date and clock settle into place
	if session.veil then
		local veil = session.veil
		session.veil = nil
		local fade = TweenService:Create(veil, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {ImageTransparency = 1})
		fade:Play()
		fade.Completed:Once(function()
			veil:Destroy()
		end)
	elseif boot then
		session.cover.BackgroundTransparency = 0
		TweenService:Create(session.cover, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundTransparency = 1}):Play()
	else
		-- The whole lock screen fades in as one layer, then goes back to plain frames
		local fader = Instance.new("CanvasGroup")
		fader.BackgroundTransparency = 1
		fader.Size = UDim2.fromScale(1, 1)
		fader.ZIndex = ui.ZIndex
		fader.GroupTransparency = 1
		fader.Parent = gui
		ui.Parent = fader
		local fade = TweenService:Create(fader, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {GroupTransparency = 0})
		fade:Play()
		fade.Completed:Once(function()
			if ui.Parent == fader then
				ui.Parent = gui
			end
			fader:Destroy()
		end)
	end
	local settle = TweenInfo.new(1.1, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	local clockHome, dateHome = clock.Position, dateLabel.Position
	clock.Position = clockHome - UDim2.fromScale(0, 0.02)
	dateLabel.Position = dateHome - UDim2.fromScale(0, 0.02)
	glassClock.Position = UDim2.fromScale(0, -0.02)
	TweenService:Create(clock, settle, {Position = clockHome}):Play()
	TweenService:Create(dateLabel, settle, {Position = dateHome}):Play()
	TweenService:Create(glassClock, settle, {Position = UDim2.fromScale(0, 0)}):Play()

	-- (dev hooks: unlock without typing. The password goes in as if it had
	-- been typed, then the same submit as pressing Enter runs.)
	local lockHooks = {}
	function lockHooks.unlock()
		if not unlocked then
			table.clear(typed)
			for _, code in utf8.codes(if MACOS_PASSWORD ~= "" then MACOS_PASSWORD else "dev") do
				table.insert(typed, utf8.char(code))
			end
			setMasked()
			submitPassword()
		end
		return unlocked
	end
	macDev.lockScreen = lockHooks
	if macDev.options.skipLock and not macDev.skippedLock then
		macDev.skippedLock = true -- (only the first: lock() must stay locked)
		task.defer(lockHooks.unlock)
	end

	repeat
		task.wait()
	until unlocked or not gui.Parent
	if macDev.lockScreen == lockHooks then
		macDev.lockScreen = nil
	end

	-- Unlock: the lock screen lifts away and the wallpaper eases forward; the
	-- desktop then settles it back as the menu bar and Dock slide in
	clockFade += 1 -- a clock crossfade still finishing mustn't undo the lift
	local lift = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, l in ipairs({dateLabel, clock, nameLabel, hint}) do
		TweenService:Create(l, lift, {TextTransparency = 1, Position = l.Position - UDim2.fromScale(0, 0.03)}):Play()
	end
	TweenService:Create(glassClock, lift, {Position = UDim2.fromScale(0, -0.03)}):Play()
	for _, image in ipairs(glassDigits) do
		TweenService:Create(image, lift, {ImageTransparency = 1}):Play()
	end
	TweenService:Create(clockRim, lift, {Transparency = 1}):Play()
	TweenService:Create(avatar, lift, {ImageTransparency = 1, BackgroundTransparency = 1}):Play()
	TweenService:Create(field, lift, {BackgroundTransparency = 1}):Play()
	TweenService:Create(fieldRim, lift, {Transparency = 1}):Play()
	TweenService:Create(glassPane, lift, {ImageTransparency = 1}):Play()
	TweenService:Create(box, lift, {TextTransparency = 1}):Play()
	TweenService:Create(submit, lift, {ImageTransparency = 1}):Play()
	TweenService:Create(switch, lift, {BackgroundTransparency = 1}):Play()
	TweenService:Create(sceneShade, lift, {BackgroundTransparency = 1}):Play()
	TweenService:Create(switchRim, lift, {Transparency = 1}):Play()
	TweenService:Create(switchIcon, lift, {ImageTransparency = 1}):Play()
	TweenService:Create(switchLabel, lift, {TextTransparency = 1}):Play()
	-- The status icons fade too; the desktop's menu bar brings its own
	for _, item in ipairs(statusBar:GetDescendants()) do
		if item:IsA("TextLabel") then
			TweenService:Create(item, lift, {TextTransparency = 1}):Play()
		elseif item:IsA("ImageLabel") then
			TweenService:Create(item, lift, {ImageTransparency = 1}):Play()
		end
	end
	TweenService:Create(session.wallScale, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1.03}):Play()
	task.wait(0.45)

	alive = false
	stopBackground()
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	ui:Destroy()
end

-- ==========================================
-- MACOS DESKTOP
-- After unlocking: a menu bar, a Liquid Glass Dock and working apps (Finder
-- for the executor's workspace folder, Notes, Terminal, Music, System
-- Settings). Works on both backgrounds: on the wallpaper the Dock's glass is
-- rendered once; over the 3D scene it is redrawn live as the camera moves.
-- ==========================================
local AssetService = game:GetService("AssetService")

local MAC_DESKTOP_ICONS = {
	apple = "rbxassetid://10709761889",
	finder = "rbxassetid://10734964441", -- Lucide "smile"
	folder = "rbxassetid://10723387563",
	file = "rbxassetid://10723374641",
	fileText = "rbxassetid://10723367380",
	fileImage = "rbxassetid://10723357790",
	fileAudio = "rbxassetid://10723355148",
	fileCode = "rbxassetid://10723356507",
	music = "rbxassetid://10734905958",
	play = "rbxassetid://10734923549",
	pause = "rbxassetid://10734919336",
	skipForward = "rbxassetid://10734961809",
	skipBack = "rbxassetid://10734961526",
	settings = "rbxassetid://10734950309",
	terminal = "rbxassetid://10734982144",
	notes = "rbxassetid://10734972463", -- Lucide "sticky-note"
	trash = "rbxassetid://10747362241", -- Lucide "trash-2"
	close = "rbxassetid://10747384394", -- Lucide "x"
	minus = "rbxassetid://10734896206",
	plus = "rbxassetid://10734924532",
	back = "rbxassetid://10709791281", -- Lucide "chevron-left"
	forward = "rbxassetid://10709791437", -- Lucide "chevron-right"
	home = "rbxassetid://10723407389",
	laptop = "rbxassetid://10723423881",
	image = "rbxassetid://10723415040",
	search = "rbxassetid://10734943674",
	check = "rbxassetid://10709790644",
	info = "rbxassetid://10723415903",
	wifi = MACOS_ICONS.wifi,
	battery = "rbxassetid://10709774206", -- Lucide "battery-full" (the Battery settings icon)
	compass = "rbxassetid://10709811445", -- Safari
	globe = "rbxassetid://10723404337",
	reload = "rbxassetid://10734940654", -- Lucide "rotate-cw"
	folderPlus = "rbxassetid://10723386531",
	filePlus = "rbxassetid://10723365877",
	copy = "rbxassetid://10709812159",
	pencil = "rbxassetid://10734919691",
	putBack = "rbxassetid://10709813185", -- Lucide "corner-up-left"
	eyeOff = "rbxassetid://10723346871",
	hash = "rbxassetid://10723405975",
	link = "rbxassetid://10723426722",
}

-- Light and Dark appearance (System Settings > Appearance). Switching walks
-- the desktop and swaps each color for its counterpart by value, so every
-- color here has to differ from every other color the desktop uses. That's
-- why `surface` is 254 rather than pure white and `line` is (0, 0, 1) rather
-- than pure black: white and black also mean things that don't change (text
-- on blue, shadows).
local MAC_PALETTES = {
	light = {
		ink = Color3.fromRGB(29, 29, 31), -- text
		inkSoft = Color3.fromRGB(118, 118, 124), -- secondary text
		window = Color3.fromRGB(247, 247, 249),
		sidebar = Color3.fromRGB(233, 234, 238),
		menu = Color3.fromRGB(240, 240, 243),
		zebra = Color3.fromRGB(244, 245, 247), -- every other list row
		surface = Color3.fromRGB(254, 254, 254), -- Finder's list, Notes, settings groups
		line = Color3.fromRGB(0, 0, 1), -- hairlines, outlines and hover tints (used see-through)
		unlit = Color3.fromRGB(206, 206, 210), -- traffic lights of inactive windows
		toggleOff = Color3.fromRGB(214, 214, 220),
		track = Color3.fromRGB(222, 222, 226), -- progress bars
		trackFill = Color3.fromRGB(120, 120, 126),
		preview = Color3.fromRGB(236, 236, 240), -- behind images in Preview
		glyph = Color3.fromRGB(96, 98, 106), -- large grey icons
	},
	dark = {
		ink = Color3.fromRGB(235, 235, 240),
		inkSoft = Color3.fromRGB(152, 152, 160),
		window = Color3.fromRGB(38, 38, 42),
		sidebar = Color3.fromRGB(50, 50, 55),
		menu = Color3.fromRGB(46, 46, 51),
		zebra = Color3.fromRGB(45, 45, 49),
		surface = Color3.fromRGB(31, 31, 35),
		line = Color3.fromRGB(255, 255, 254),
		unlit = Color3.fromRGB(80, 80, 86),
		toggleOff = Color3.fromRGB(73, 73, 79),
		track = Color3.fromRGB(66, 66, 72),
		trackFill = Color3.fromRGB(174, 174, 180),
		preview = Color3.fromRGB(33, 33, 37),
		glyph = Color3.fromRGB(172, 174, 182),
	},
}

local MAC_COLORS = {
	accent = Color3.fromRGB(0, 122, 255),
	terminalText = Color3.fromRGB(232, 232, 232),
	terminalError = Color3.fromRGB(255, 120, 110),
	terminalAccent = Color3.fromRGB(120, 220, 140),
}
local function macUsePalette(name)
	for key, value in pairs(MAC_PALETTES[name] or MAC_PALETTES.light) do
		MAC_COLORS[key] = value
	end
end
macUsePalette(if macSettings.appearance == "dark" then "dark" else "light")

-- The desktop is laid out in points for a screen this many points tall,
-- then scaled to the real screen
local MAC_DESK = {
	height = 1080,
	menuHeight = 30,
	dockIcon = 56, dockPadding = 8, dockGap = 6, dockSeparator = 17, dockBottom = 8, dockRadius = 22,
	titleBar = 52, windowRadius = 16, shadowBlur = 44,
}

-- Two icons the Lucide set doesn't have, for the Dock: a stopwatch (Timer)
-- and a speech bubble (Chat). Drawn once as white on clear, 16 samples a
-- pixel so the edges are smooth.
do
	local function drawIcon(name, inside)
		local path = MACOS_FOLDER .. "/icon_" .. name .. "_v1.png"
		local function make()
			if isfile(path) then
				return
			end
			local size = 64
			local rows = table.create(size)
			for y = 0, size - 1 do
				local row = table.create(size + 1)
				row[1] = "\0"
				for x = 0, size - 1 do
					local hits = 0
					for sy = 0, 3 do
						for sx = 0, 3 do
							if inside(x + (sx + 0.5) / 4, y + (sy + 0.5) / 4) then
								hits += 1
							end
						end
					end
					row[x + 2] = "\255" .. string.char(math.floor(hits / 16 * 255 + 0.5))
				end
				rows[y + 1] = table.concat(row)
			end
			ensureMacFolder()
			writefile(path, macMakePng(size, size, 4, table.concat(rows)))
		end
		macMadeImages.remember(path, make)
		local ok, id = pcall(function()
			make()
			return macCustomAsset(path)
		end)
		return if ok then id else MAC_DESKTOP_ICONS.apple
	end
	local function segmentDistance(px, py, ax, ay, bx, by)
		local dx, dy = bx - ax, by - ay
		local t = math.clamp(((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy), 0, 1)
		return math.sqrt((px - ax - t * dx) ^ 2 + (py - ay - t * dy) ^ 2)
	end
	MAC_DESKTOP_ICONS.timer = drawIcon("timer", function(x, y)
		local d = math.sqrt((x - 32) ^ 2 + (y - 37) ^ 2)
		return (d >= 17 and d <= 22.5) -- the face's rim
			or segmentDistance(x, y, 32, 37, 38.5, 26) <= 2.4 -- the hand
			or d <= 3.4 -- its pivot
			or (math.abs(x - 32) <= 5.5 and y >= 6 and y <= 10.5) -- the button on top
			or (math.abs(x - 32) <= 2 and y >= 9 and y <= 15.5) -- and its stem
			or segmentDistance(x, y, 46.5, 20, 50.5, 16) <= 2.3 -- the side button
	end)
	MAC_DESKTOP_ICONS.chat = drawIcon("chat", function(x, y)
		local ex, ey = (x - 32) / 25, (y - 29) / 19
		if ex * ex + ey * ey <= 1 then
			return true
		end
		-- The tail, down to the bottom left
		local function side(ax, ay, bx, by)
			return (bx - ax) * (y - ay) - (by - ay) * (x - ax)
		end
		local a, b, c = side(15, 38, 10, 54), side(10, 54, 29, 44), side(29, 44, 15, 38)
		return (a >= 0 and b >= 0 and c >= 0) or (a <= 0 and b <= 0 and c <= 0)
	end)
end

-- Dock apps, left to right (the Trash goes after a separator)
local MAC_APPS = {
	{id = "finder", name = "Finder", icon = MAC_DESKTOP_ICONS.finder, top = Color3.fromRGB(110, 198, 255), bottom = Color3.fromRGB(18, 110, 238)},
	{id = "notes", name = "Notes", icon = MAC_DESKTOP_ICONS.notes, top = Color3.fromRGB(255, 228, 120), bottom = Color3.fromRGB(247, 184, 34)},
	{id = "chat", name = "Chat", icon = MAC_DESKTOP_ICONS.chat, top = Color3.fromRGB(104, 232, 116), bottom = Color3.fromRGB(28, 188, 62)},
	{id = "music", name = "Music", icon = MAC_DESKTOP_ICONS.music, top = Color3.fromRGB(255, 110, 132), bottom = Color3.fromRGB(236, 34, 76)},
	{id = "lyrics", name = "Lyric Studio", icon = MAC_DESKTOP_ICONS.fileText, top = Color3.fromRGB(196, 132, 255), bottom = Color3.fromRGB(122, 60, 226)},
	{id = "youtube", name = "YouTube", icon = MAC_DESKTOP_ICONS.play, top = Color3.fromRGB(255, 78, 78), bottom = Color3.fromRGB(214, 0, 24)},
	{id = "safari", name = "Safari", icon = MAC_DESKTOP_ICONS.compass, top = Color3.fromRGB(90, 200, 255), bottom = Color3.fromRGB(0, 112, 230)},
	{id = "timer", name = "Timer", icon = MAC_DESKTOP_ICONS.timer, top = Color3.fromRGB(255, 184, 72), bottom = Color3.fromRGB(255, 122, 0)},
	{id = "terminal", name = "Terminal", icon = MAC_DESKTOP_ICONS.terminal, top = Color3.fromRGB(76, 76, 82), bottom = Color3.fromRGB(26, 26, 30)},
	{id = "settings", name = "System Settings", icon = MAC_DESKTOP_ICONS.settings, top = Color3.fromRGB(178, 180, 188), bottom = Color3.fromRGB(110, 112, 122)},
}
local MAC_TRASH = {
	id = "trash", name = "Trash", icon = MAC_DESKTOP_ICONS.trash,
	top = Color3.fromRGB(238, 240, 244), bottom = Color3.fromRGB(196, 200, 210), glyph = Color3.fromRGB(88, 92, 102),
}
-- Menu bar names for windows that aren't Dock apps
local MAC_APP_NAMES = {about = "Finder", preview = "Preview"}
for _, app in ipairs(MAC_APPS) do
	MAC_APP_NAMES[app.id] = app.name
end

-- Where the Dock sits on a width x height screen, in pixels, plus its corner
-- radius (mirrors the Dock in createMacDesktop, so the loader can pre-render
-- its glass)
local function macDockRect(width, height)
	local d = MAC_DESK
	local s = height / d.height
	local w = (2 * d.dockPadding + (#MAC_APPS + 1) * d.dockIcon + (#MAC_APPS - 1) * d.dockGap + d.dockSeparator) * s
	local h = (d.dockIcon + 2 * d.dockPadding) * s
	return (width - w) / 2, height - d.dockBottom * s - h, w, h, d.dockRadius * s
end

-- ---------- Small UI helpers ----------
local function macNew(className, props)
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	instance.Parent = props.Parent
	return instance
end

local function macCorner(parent, radius)
	return macNew("UICorner", {CornerRadius = if typeof(radius) == "UDim" then radius else UDim.new(0, radius), Parent = parent})
end

local function macStroke(parent, color, transparency, thickness)
	return macNew("UIStroke", {
		Color = color, Transparency = transparency, Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = parent,
	})
end

local function macLabel(parent, text, size, weight, color, props)
	local label = macNew("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextSize = size, FontFace = macFont(weight or Enum.FontWeight.Regular),
		TextColor3 = color or MAC_COLORS.ink, TextXAlignment = Enum.TextXAlignment.Left, Parent = parent,
	})
	for key, value in pairs(props or {}) do
		label[key] = value
	end
	return label
end

local function macButton(parent, props)
	local button = macNew("TextButton", {AutoButtonColor = false, Text = "", BackgroundTransparency = 1, BorderSizePixel = 0, Parent = parent})
	for key, value in pairs(props or {}) do
		button[key] = value
	end
	return button
end

local function macImage(parent, image, size, color, props)
	local icon = macNew("ImageLabel", {
		BackgroundTransparency = 1, Image = image, ImageColor3 = color or Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(size, size), Parent = parent,
	})
	for key, value in pairs(props or {}) do
		icon[key] = value
	end
	return icon
end

-- A macOS-style app icon: a rounded square with a gradient and a glyph
local function macAppTile(parent, app, size)
	local tile = macNew("Frame", {Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = parent})
	macCorner(tile, UDim.new(0.24, 0))
	macNew("UIGradient", {Rotation = 90, Color = ColorSequence.new(app.top, app.bottom), Parent = tile})
	macStroke(tile, Color3.new(0, 0, 0), 0.88, 1)
	macImage(tile, app.icon, math.round(size * 0.56), app.glyph or Color3.new(1, 1, 1), {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	})
	return tile
end

-- A macOS switch; onChange(on) runs when it's clicked
local function macToggle(parent, on, onChange)
	local track = macButton(parent, {
		Size = UDim2.fromOffset(34, 20), BackgroundTransparency = 0,
		BackgroundColor3 = if on then MAC_COLORS.accent else MAC_COLORS.toggleOff,
	})
	macCorner(track, UDim.new(1, 0))
	local knob = macNew("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, if on then 16 else 2, 0.5, 0), Size = UDim2.fromOffset(16, 16), Parent = track,
	})
	macCorner(knob, UDim.new(1, 0))
	macStroke(knob, Color3.new(0, 0, 0), 0.9, 1)
	local toggle = {button = track, on = on}
	function toggle.set(value)
		if value == toggle.on then
			return
		end
		toggle.on = value
		local info = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(track, info, {BackgroundColor3 = if value then MAC_COLORS.accent else MAC_COLORS.toggleOff}):Play()
		TweenService:Create(knob, info, {Position = UDim2.new(0, if value then 16 else 2, 0.5, 0)}):Play()
	end
	track.MouseButton1Click:Connect(function()
		toggle.set(not toggle.on)
		onChange(toggle.on)
	end)
	return toggle
end

-- ---------- Live glass on the 3D scene ----------
-- Everything in the world is hidden while this UI is up, so the 3D scene is
-- just the skybox seen through the moving camera (plus blur and color
-- effects). That makes real Liquid Glass over it cheap: each glass pixel
-- looks up the sky in its own view direction, no screen capture needed. The
-- six sky images are read once (EditableImage), shrunk, and color-graded to
-- match the scene's effects.
local MAC_SKY_FACE_SIZE = 256
-- Approximates the scene's ColorCorrection and exposure on the raw sky
-- How the skybox looks once Roblox has rendered it with the scene's lighting,
-- fitted to screenshots. The bloom brightens the bright sky a lot; here it's
-- approximated per pixel (brightness above `bloomThreshold` is boosted).
local MAC_SCENE_GRADE = {exposure = 0.52, brightness = -0.15, contrast = 0.02, saturation = -0.07, bloom = 1.17, bloomThreshold = 0.3}
local macSky = nil -- {size = n, Ft = buffer, ...}: RGB bytes per face

local function macGradeSceneColor(r, g, b)
	local grade = MAC_SCENE_GRADE
	local gain = 2 ^ grade.exposure
	r, g, b = r * gain, g * gain, b * gain
	local gray = r * 0.299 + g * 0.587 + b * 0.114
	local saturation = 1 + grade.saturation
	r, g, b = gray + (r - gray) * saturation, gray + (g - gray) * saturation, gray + (b - gray) * saturation
	local contrast = 1 + grade.contrast
	r = (r - 0.5) * contrast + 0.5 + grade.brightness
	g = (g - 0.5) * contrast + 0.5 + grade.brightness
	b = (b - 0.5) * contrast + 0.5 + grade.brightness
	r, g, b = math.clamp(r, 0, 1), math.clamp(g, 0, 1), math.clamp(b, 0, 1)
	local glow = grade.bloom * math.max(0, r * 0.299 + g * 0.587 + b * 0.114 - grade.bloomThreshold)
	return math.min(1, r + glow), math.min(1, g + glow), math.min(1, b + glow)
end

-- Reads the six images of `skyInstance` (a Sky) into macSky
local function loadMacSky(skyInstance)
	local n = MAC_SKY_FACE_SIZE
	local faces = {size = n}
	local readu8, writeu8 = buffer.readu8, buffer.writeu8
	for _, name in ipairs({"Ft", "Bk", "Lf", "Rt", "Up", "Dn"}) do
		local image = AssetService:CreateEditableImageAsync(Content.fromUri(skyInstance["Skybox" .. name]))
		local size = image.Size
		local source = image:ReadPixelsBuffer(Vector2.zero, size)
		image:Destroy()
		local w, h = size.X, size.Y
		local stepX, stepY = w / n, h / n
		local out = buffer.create(n * n * 3)
		for j = 0, n - 1 do
			-- Average 2x2 samples spread over each source block
			local y0 = math.floor(j * stepY)
			local y1 = math.min(h - 1, math.floor((j + 0.5) * stepY))
			for i = 0, n - 1 do
				local x0 = math.floor(i * stepX)
				local x1 = math.min(w - 1, math.floor((i + 0.5) * stepX))
				local a, b, c, d = (y0 * w + x0) * 4, (y0 * w + x1) * 4, (y1 * w + x0) * 4, (y1 * w + x1) * 4
				local r = (readu8(source, a) + readu8(source, b) + readu8(source, c) + readu8(source, d)) / 1020
				local g = (readu8(source, a + 1) + readu8(source, b + 1) + readu8(source, c + 1) + readu8(source, d + 1)) / 1020
				local bl = (readu8(source, a + 2) + readu8(source, b + 2) + readu8(source, c + 2) + readu8(source, d + 2)) / 1020
				r, g, bl = macGradeSceneColor(r, g, bl)
				local o = (j * n + i) * 3
				writeu8(out, o, r * 255 + 0.5)
				writeu8(out, o + 1, g * 255 + 0.5)
				writeu8(out, o + 2, bl * 255 + 0.5)
			end
			if j % 64 == 63 then
				task.wait()
			end
		end
		faces[name] = out
	end
	macSky = faces
end

-- Sky color (0-255 per channel) in world direction (x, y, z). Roblox's
-- skybox layout, measured in game: Ft faces -Z, Bk +Z, Lf +X, Rt -X; Up and
-- Dn have their image's right edge toward -Z.
local function macSkyColor(sky, x, y, z)
	local ax, ay, az = math.abs(x), math.abs(y), math.abs(z)
	local face, s, t
	if ax >= ay and ax >= az then
		if x > 0 then
			face, s, t = sky.Lf, z / x, y / x
		else
			face, s, t = sky.Rt, z / x, -y / x
		end
	elseif ay >= az then
		if y > 0 then
			face, s, t = sky.Up, -z / y, x / y
		else
			face, s, t = sky.Dn, z / y, x / y
		end
	elseif z < 0 then
		face, s, t = sky.Ft, -x / z, -y / z
	else
		face, s, t = sky.Bk, -x / z, y / z
	end
	local n = sky.size
	local fx = (s + 1) * 0.5 * n - 0.5
	local fy = (1 - t) * 0.5 * n - 0.5
	if fx < 0 then fx = 0 elseif fx > n - 1.001 then fx = n - 1.001 end
	if fy < 0 then fy = 0 elseif fy > n - 1.001 then fy = n - 1.001 end
	local ix, iy = fx // 1, fy // 1
	local tx, ty = fx - ix, fy - iy
	local o = (iy * n + ix) * 3
	local o2 = o + n * 3
	local readu8 = buffer.readu8
	local a, b = readu8(face, o), readu8(face, o2)
	local top = a + (readu8(face, o + 3) - a) * tx
	local red = top + (b + (readu8(face, o2 + 3) - b) * tx - top) * ty
	a, b = readu8(face, o + 1), readu8(face, o2 + 1)
	top = a + (readu8(face, o + 4) - a) * tx
	local green = top + (b + (readu8(face, o2 + 4) - b) * tx - top) * ty
	a, b = readu8(face, o + 2), readu8(face, o2 + 2)
	top = a + (readu8(face, o + 5) - a) * tx
	local blue = top + (b + (readu8(face, o2 + 5) - b) * tx - top) * ty
	return red, green, blue
end

local MAC_LIVE_GLASS = {
	resolution = 0.35, -- of screen pixels: what's behind the glass is soft, so this is plenty
	gridStep = 8, -- screen pixels between sky lookups (interpolated in between)
	minTurn = math.rad(0.03), -- camera turn that triggers a redraw
	maxRate = 40, -- redraws per second, at most
}

-- Live Liquid Glass drawn into `target` (an ImageLabel with a UICorner for
-- its outline). Only the bent, frosted backdrop is drawn here; the tint and
-- the sharp rim light are separate layers on top. The optics are worked out
-- once per size, so a redraw is just sky lookups and interpolation.
local function createMacLiveGlass(target, opts)
	local live = {enabled = false}
	local editable, pixels, ow, oh
	local model = nil
	local R, G, B, T = {}, {}, {}, {}
	local lastLook, lastFov, lastOrigin, lastRender = nil, nil, nil, 0
	local minTurnCos = math.cos(MAC_LIVE_GLASS.minTurn)
	local dirty = true

	function live.layout(newOpts)
		opts = newOpts or opts
		local size = target.AbsoluteSize
		local w, h = math.max(2, math.round(size.X)), math.max(2, math.round(size.Y))
		local nw = math.max(2, math.ceil(w * MAC_LIVE_GLASS.resolution))
		local nh = math.max(2, math.ceil(h * MAC_LIVE_GLASS.resolution))
		if not editable or nw ~= ow or nh ~= oh then
			if editable then
				editable:Destroy()
			end
			editable = AssetService:CreateEditableImage({Size = Vector2.new(nw, nh)})
			target.ImageContent = Content.fromObject(editable)
			ow, oh = nw, nh
			pixels = buffer.create(ow * oh * 4)
			for k = 0, ow * oh - 1 do
				buffer.writeu8(pixels, k * 4 + 3, 255)
			end
		end
		local shapeAt, p = macRoundedRectGlass(w, h, opts)
		local optics = macGlassOptics(p)
		local step = MAC_LIVE_GLASS.gridStep
		local blur = math.max(1, p.blur)
		local margin = math.ceil(blur) + 2 * step
		local gw = math.ceil((w + 2 * margin) / step) + 1
		local gh = math.ceil((h + 2 * margin) / step) + 1
		-- Where each output pixel reads the backdrop grid, per color channel
		-- (the channels bend by slightly different amounts: color fringing)
		local count = ow * oh
		local index, fracX, fracY = {}, {}, {}
		for c = 1, 3 do
			index[c], fracX[c], fracY[c] = table.create(count), table.create(count), table.create(count)
		end
		local bends = {1 + p.aberration, 1, 1 - p.aberration}
		for j = 0, oh - 1 do
			for i = 0, ow - 1 do
				local px, py = (i + 0.5) / ow * w, (j + 0.5) / oh * h
				local depth, nx, ny = shapeAt(px - 0.5, py - 0.5)
				local scale = 0
				if depth > -0.5 then
					scale = optics(depth, nx, ny, p.reach(px - 0.5, py - 0.5, nx, ny))
				end
				local k = j * ow + i + 1
				for c = 1, 3 do
					local gx = math.clamp((px - nx * scale * bends[c] + margin) / step, 0, gw - 1.001)
					local gy = math.clamp((py - ny * scale * bends[c] + margin) / step, 0, gh - 1.001)
					local ix, iy = math.floor(gx), math.floor(gy)
					index[c][k] = iy * gw + ix + 1
					fracX[c][k] = gx - ix
					fracY[c][k] = gy - iy
				end
			end
		end
		-- Gaussian weights for the frost, in grid steps (skipped when tiny)
		local weights, radius = nil, 0
		local sigma = blur / 3 / step
		if sigma > 0.3 then
			radius = math.ceil(sigma * 3)
			weights = {}
			local total = 0
			for k = -radius, radius do
				weights[k] = math.exp(-(k * k) / (2 * sigma * sigma))
				total += weights[k]
			end
			for k = -radius, radius do
				weights[k] /= total
			end
		end
		model = {gw = gw, gh = gh, margin = margin, step = step, index = index, fracX = fracX, fracY = fracY, weights = weights, radius = radius}
		dirty = true
	end

	local function frost(channel)
		local m = model
		local weights, radius, gw, gh = m.weights, m.radius, m.gw, m.gh
		for j = 0, gh - 1 do
			local row = j * gw
			for i = 0, gw - 1 do
				local sum = 0
				for k = -radius, radius do
					local x = i + k
					if x < 0 then x = 0 elseif x >= gw then x = gw - 1 end
					sum += channel[row + x + 1] * weights[k]
				end
				T[row + i + 1] = sum
			end
		end
		for j = 0, gh - 1 do
			for i = 0, gw - 1 do
				local sum = 0
				for k = -radius, radius do
					local y = j + k
					if y < 0 then y = 0 elseif y >= gh then y = gh - 1 end
					sum += T[y * gw + i + 1] * weights[k]
				end
				channel[j * gw + i + 1] = sum
			end
		end
	end

	-- Where the glass is on screen. AbsolutePosition is measured from below
	-- Roblox's top bar, but the camera's viewport starts at the very top, so
	-- go by the ScreenGui's origin (which sits at -inset when it ignores the
	-- inset)
	local function screenPosition()
		local screenGui = target:FindFirstAncestorOfClass("ScreenGui")
		return if screenGui then target.AbsolutePosition - screenGui.AbsolutePosition else target.AbsolutePosition
	end

	local function render(camera)
		local m = model
		local cf = camera.CFrame
		local viewport = camera.ViewportSize
		local tanY = math.tan(math.rad(camera.FieldOfView) / 2)
		local tanX = tanY * viewport.X / viewport.Y
		local look, right, up = cf.LookVector, cf.RightVector, cf.UpVector
		local lx, ly, lz = look.X, look.Y, look.Z
		local rx, ry, rz = right.X, right.Y, right.Z
		local ux, uy, uz = up.X, up.Y, up.Z
		local origin = screenPosition()
		local x0, y0 = origin.X - m.margin, origin.Y - m.margin
		local sky, step, gw = macSky, m.step, m.gw
		-- The sky behind each grid point, from the camera ray through it
		local n = 0
		for j = 0, m.gh - 1 do
			local v = (1 - 2 * (y0 + j * step) / viewport.Y) * tanY
			local bx, by, bz = lx + ux * v, ly + uy * v, lz + uz * v
			for i = 0, gw - 1 do
				local u = (2 * (x0 + i * step) / viewport.X - 1) * tanX
				n += 1
				R[n], G[n], B[n] = macSkyColor(sky, bx + rx * u, by + ry * u, bz + rz * u)
			end
		end
		if m.weights then
			frost(R)
			frost(G)
			frost(B)
		end
		local iR, iG, iB = m.index[1], m.index[2], m.index[3]
		local xR, xG, xB = m.fracX[1], m.fracX[2], m.fracX[3]
		local yR, yG, yB = m.fracY[1], m.fracY[2], m.fracY[3]
		local writeu8 = buffer.writeu8
		local buf = pixels
		for k = 1, ow * oh do
			local i, tx, ty = iR[k], xR[k], yR[k]
			local a, c = R[i], R[i + gw]
			local top = a + (R[i + 1] - a) * tx
			local red = top + (c + (R[i + gw + 1] - c) * tx - top) * ty
			i, tx, ty = iG[k], xG[k], yG[k]
			a, c = G[i], G[i + gw]
			top = a + (G[i + 1] - a) * tx
			local green = top + (c + (G[i + gw + 1] - c) * tx - top) * ty
			i, tx, ty = iB[k], xB[k], yB[k]
			a, c = B[i], B[i + gw]
			top = a + (B[i + 1] - a) * tx
			local blue = top + (c + (B[i + gw + 1] - c) * tx - top) * ty
			local o = (k - 1) * 4
			writeu8(buf, o, red + 0.5)
			writeu8(buf, o + 1, green + 0.5)
			writeu8(buf, o + 2, blue + 0.5)
		end
		editable:WritePixelsBuffer(Vector2.zero, Vector2.new(ow, oh), buf)
	end

	-- Call every frame; redraws only when the camera turned or the glass moved
	function live.update(camera)
		if not live.enabled or not macSky or not model then
			return
		end
		local look = camera.CFrame.LookVector
		local fov = camera.FieldOfView
		local origin = screenPosition()
		local now = os.clock()
		if not dirty and lastLook then
			if now - lastRender < 1 / MAC_LIVE_GLASS.maxRate then
				return
			end
			if look:Dot(lastLook) > minTurnCos and fov == lastFov and origin == lastOrigin then
				return
			end
		end
		dirty = false
		lastLook, lastFov, lastOrigin, lastRender = look, fov, origin, now
		render(camera)
	end

	function live.invalidate()
		dirty = true
	end

	function live.destroy()
		live.enabled = false
		model = nil
		if editable then
			editable:Destroy()
			editable = nil
		end
	end

	live.layout()
	return live
end

-- ---------- Startup screen ----------
-- The Apple logo over a progress bar on black, like a Mac starting up. It
-- shows the first time macOS ever starts, on every Restart, and on Load
-- macOS when it's switched on (System Settings > General).
-- `fadeIn`: start see-through and fade to black (over the loader); otherwise
-- it starts black (over the black restart cover).
local function createMacBootScreen(parent, zIndex, fadeIn)
	local frame = Instance.new("Frame")
	frame.Name = "Startup"
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BackgroundTransparency = if fadeIn then 1 else 0
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = zIndex
	frame.Parent = parent
	local logo = Instance.new("ImageLabel")
	logo.BackgroundTransparency = 1
	logo.Image = MAC_DESKTOP_ICONS.apple
	logo.ImageTransparency = 1
	logo.AnchorPoint = Vector2.new(0.5, 0.5)
	logo.Position = UDim2.fromScale(0.5, 0.44)
	logo.Size = UDim2.fromScale(0.085, 0.085)
	logo.SizeConstraint = Enum.SizeConstraint.RelativeYY
	logo.ZIndex = zIndex + 1
	logo.Parent = frame
	local track = Instance.new("Frame")
	track.BackgroundColor3 = Color3.new(1, 1, 1)
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Position = UDim2.fromScale(0.5, 0.56)
	track.Size = UDim2.fromScale(0.16, 0.0045)
	track.SizeConstraint = Enum.SizeConstraint.RelativeYY
	track.ZIndex = zIndex + 1
	track.Parent = frame
	local fill = track:Clone()
	fill.AnchorPoint = Vector2.zero
	fill.Position = UDim2.fromScale(0, 0)
	fill.Size = UDim2.fromScale(0, 1)
	fill.SizeConstraint = Enum.SizeConstraint.RelativeXY
	fill.ZIndex = zIndex + 2
	fill.Parent = track
	for _, bar in {track, fill} do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = bar
	end
	-- What it's doing, under the bar (only Redownload uses these)
	local function statusLine(offsetY, textSize)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, 0.56, offsetY)
		label.Size = UDim2.new(0.8, 0, 0, textSize + 6)
		label.FontFace = macFont(Enum.FontWeight.Medium)
		label.TextSize = textSize
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextTransparency = 1
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.Text = ""
		label.ZIndex = zIndex + 1
		label.Parent = frame
		return label
	end
	local statusLabel = statusLine(22, 15)
	local fileLabel = statusLine(44, 13)

	local boot = {}
	local fadeInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	-- Fades in (to black first, if asked) and shows the logo and bar, with
	-- the startup chime; yields
	function boot.show()
		if fadeIn then
			local black = TweenService:Create(frame, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {BackgroundTransparency = 0})
			black:Play()
			black.Completed:Wait()
			task.wait(0.3)
		end
		macSounds.play(macSounds.startup)
		TweenService:Create(logo, fadeInfo, {ImageTransparency = 0}):Play()
		task.wait(0.4)
		TweenService:Create(track, fadeInfo, {BackgroundTransparency = 0.72}):Play()
		TweenService:Create(fill, fadeInfo, {BackgroundTransparency = 0}):Play()
		task.wait(0.5)
	end
	-- `title` ("Downloading music 1/2") and `detail` (the file's name)
	function boot.setStatus(title, detail)
		statusLabel.Text = title or ""
		fileLabel.Text = detail or ""
		if statusLabel.TextTransparency == 1 then
			TweenService:Create(statusLabel, fadeInfo, {TextTransparency = 0.08}):Play()
			TweenService:Create(fileLabel, fadeInfo, {TextTransparency = 0.5}):Play()
		end
	end
	function boot.setProgress(fraction, time)
		TweenService:Create(fill, TweenInfo.new(time or 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
		}):Play()
	end
	-- Fills the bar in uneven steps over `duration` seconds, like a real boot; yields
	function boot.run(duration)
		local steps = {0.12, 0.3, 0.36, 0.58, 0.7, 0.86, 0.94, 1}
		for _, fraction in ipairs(steps) do
			local pause = duration / #steps * (0.6 + math.random() * 0.8)
			boot.setProgress(fraction, pause * 0.7)
			task.wait(pause)
		end
	end
	-- The logo and bar fade away, leaving black; yields
	function boot.hide()
		task.wait(0.35)
		local out = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(logo, out, {ImageTransparency = 1}):Play()
		TweenService:Create(track, out, {BackgroundTransparency = 1}):Play()
		TweenService:Create(fill, out, {BackgroundTransparency = 1}):Play()
		TweenService:Create(statusLabel, out, {TextTransparency = 1}):Play()
		TweenService:Create(fileLabel, out, {TextTransparency = 1}):Play()
		task.wait(0.55)
	end
	-- (boot.ownGui: a ScreenGui made just for it, removed too)
	function boot.destroy()
		frame:Destroy()
		if boot.ownGui then
			boot.ownGui:Destroy()
		end
	end
	return boot
end

-- ---------- Session ----------
-- One ScreenGui shared by the lock screen and the desktop, plus the
-- background (wallpaper or 3D scene) that both sit on
local function createMacSession(assets, fromStartupScreen)
	local gui = macNew("ScreenGui", {
		Name = "macOS", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 1001,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui"),
	})
	local session = {gui = gui, assets = assets, mode = loadMacBackgroundChoice(), fadeTime = 0.45}
	macDev.session = session
	local listeners = {}
	session.wall = buildMacWallpaper(gui, assets.glow, assets.wallpaper)
	session.wallScale = macNew("UIScale", {Parent = session.wall})
	-- Black cover for restarting
	session.cover = macNew("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, ZIndex = 50, Parent = gui,
	})
	-- A copy of the loader's opaque backdrop on top, so macOS is built out of
	-- sight; the first lock screen fades it away, straight out of the loader.
	-- After the startup screen it's built behind black instead.
	if fromStartupScreen then
		session.cover.BackgroundTransparency = 0
	else
		session.veil = background:Clone()
		session.veil.ImageTransparency = 0
		session.veil.ZIndex = 51
		session.veil.Parent = gui
	end

	-- fn(mode, animate) runs whenever the background changes. When animated,
	-- the crossfade takes session.fadeTime.
	function session.onBackground(fn)
		table.insert(listeners, fn)
		return function()
			local i = table.find(listeners, fn)
			if i then
				table.remove(listeners, i)
			end
		end
	end

	local switching = false
	function session.setBackground(mode, animate)
		if switching then
			return
		end
		if mode ~= session.mode then
			saveMacBackgroundChoice(mode)
		end
		session.mode = mode
		local showWall = mode == "wallpaper"
		-- The Lithora backdrop in the main UI would dim the 3D scene, so clear it
		local backdropTransparency = if showWall then 0.1 else 1
		for _, fn in ipairs(table.clone(listeners)) do
			task.spawn(fn, mode, animate)
		end
		if not animate then
			session.wall.Visible = showWall
			-- Also as a tween, which stops any fade still running on the backdrop
			background.ImageTransparency = backdropTransparency
			TweenService:Create(background, TweenInfo.new(0), {ImageTransparency = backdropTransparency}):Play()
			return
		end
		switching = true
		-- Crossfade: the wallpaper rides in a CanvasGroup just for the fade
		local info = TweenInfo.new(session.fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		local fader = macNew("CanvasGroup", {
			BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
			GroupTransparency = if showWall then 1 else 0, Parent = gui,
		})
		session.wall.Visible = true
		session.wall.Parent = fader
		TweenService:Create(background, info, {ImageTransparency = backdropTransparency}):Play()
		local fade = TweenService:Create(fader, info, {GroupTransparency = if showWall then 0 else 1})
		fade:Play()
		fade.Completed:Wait()
		session.wall.Parent = gui
		session.wall.Visible = showWall
		fader:Destroy()
		switching = false
	end

	function session.fadeCover(transparency, time)
		local fade = TweenService:Create(session.cover, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {BackgroundTransparency = transparency})
		fade:Play()
		fade.Completed:Wait()
	end

	session.setBackground(session.mode, false)
	return session
end

-- ---------- Desktop ----------
local MAC_NOTES_FILE = MACOS_FOLDER .. "/Notes.txt"
local MAC_TRASH_PATH = "::trash"
local MAC_TEXT_EXTENSIONS = {
	txt = true, lua = true, luau = true, json = true, md = true, log = true, cfg = true, ini = true,
	csv = true, xml = true, html = true, css = true, js = true, toml = true, yaml = true, yml = true,
}
local MAC_IMAGE_EXTENSIONS = {png = true, jpg = true, jpeg = true}
local MAC_AUDIO_EXTENSIONS = {mp3 = true, ogg = true, wav = true}

local function macExtension(name)
	return (name:match("%.([%w]+)$") or ""):lower()
end

-- Kind text and icon for a file in Finder
local function macFileKind(name, isFolder)
	if isFolder then
		return "Folder", MAC_DESKTOP_ICONS.folder
	end
	local ext = macExtension(name)
	if MAC_IMAGE_EXTENSIONS[ext] then
		return ext:upper() .. " image", MAC_DESKTOP_ICONS.fileImage
	elseif MAC_AUDIO_EXTENSIONS[ext] then
		return ext:upper() .. " audio", MAC_DESKTOP_ICONS.fileAudio
	elseif ext == "sound" then
		return "Roblox sound", MAC_DESKTOP_ICONS.fileAudio
	elseif ext == "lua" or ext == "luau" then
		return "Luau script", MAC_DESKTOP_ICONS.fileCode
	elseif ext == "ttf" or ext == "otf" then
		return "Font", MAC_DESKTOP_ICONS.file
	elseif MAC_TEXT_EXTENSIONS[ext] then
		return "Plain text", MAC_DESKTOP_ICONS.fileText
	end
	return if ext ~= "" then ext:upper() .. " file" else "Document", MAC_DESKTOP_ICONS.file
end

-- Entries of a workspace folder ("" = the workspace itself), folders first
local function macListFolder(path)
	local entries = {}
	for _, item in ipairs(listfiles(path)) do
		local itemPath = item:gsub("\\", "/"):gsub("^%./", ""):gsub("/$", "")
		local ok, folder = pcall(isfolder, itemPath)
		table.insert(entries, {name = itemPath:match("([^/]+)$") or itemPath, path = itemPath, folder = ok and folder == true})
	end
	table.sort(entries, function(a, b)
		if a.folder ~= b.folder then
			return a.folder
		end
		return a.name:lower() < b.name:lower()
	end)
	return entries
end

-- A song in Music can be a Roblox sound instead of a file: a "<name>.sound"
-- file holding its id (like rbxassetid://1837849285). Returns the id, or nil.
local function macSoundId(path)
	local ok, data = pcall(readfile, path)
	local id = ok and type(data) == "string" and data:match("(%d+)") or nil
	return if id and #id >= 3 then id else nil
end
-- The SoundId a song plays from: its Roblox sound, or its file
local function macSongAsset(song)
	if song.sound then
		return song.sound
	end
	return macCustomAsset(song.path)
end

-- ---------- Files: new folders and text files, renaming, the Trash ----------
-- Finder and the desktop work on the executor's workspace folder. The
-- desktop shows the "Desktop" folder in it. Moving to the Trash moves an item
-- into coolui_assets/Trash and remembers where it came from (.trash.json),
-- so it can be put back; Empty Trash deletes it for good. The executor can't
-- rename, so renaming and moving copy and then delete.
local MAC_DESKTOP_FOLDER = "Desktop"
local MAC_TRASH_FOLDER = MACOS_FOLDER .. "/Trash"
local MAC_TRASH_INDEX = MAC_TRASH_FOLDER .. "/.trash.json"
local macFiles = {listeners = {}}

function macFiles.isFile(path)
	local ok, yes = pcall(isfile, path)
	return ok and yes == true
end
function macFiles.isFolder(path)
	local ok, yes = pcall(isfolder, path)
	return ok and yes == true
end
function macFiles.exists(path)
	return macFiles.isFile(path) or macFiles.isFolder(path)
end
function macFiles.parent(path)
	return path:match("^(.*)/[^/]+$") or ""
end
function macFiles.name(path)
	return path:match("([^/]+)$") or path
end
function macFiles.join(folder, name)
	return if folder == "" then name else folder .. "/" .. name
end
-- What's in a folder, without hidden files (names starting with a dot)
function macFiles.list(folder)
	local entries = {}
	for _, entry in ipairs(macListFolder(folder)) do
		if entry.name:sub(1, 1) ~= "." then
			table.insert(entries, entry)
		end
	end
	return entries
end
-- A name that isn't taken in `folder`: "untitled folder", "untitled folder 2"…
function macFiles.freeName(folder, base, extension)
	local suffix = if extension and extension ~= "" then "." .. extension else ""
	local name = base .. suffix
	local n = 2
	while macFiles.exists(macFiles.join(folder, name)) do
		name = base .. " " .. n .. suffix
		n += 1
	end
	return name
end
-- nil if `name` can be a file name, else why not
function macFiles.badName(name)
	if name == "" or name:match("^%s*$") then
		return "A name can't be empty."
	elseif name == "." or name == ".." or name:sub(1, 1) == "." then
		return "Names starting with a dot are hidden, so pick another."
	elseif name:find('[/\\:%*%?"<>|]') then
		return 'A name can\'t have / \\ : * ? " < > or | in it.'
	elseif #name > 120 then
		return "That name is too long."
	end
	return nil
end
function macFiles.changed()
	for _, fn in ipairs(table.clone(macFiles.listeners)) do
		task.spawn(fn)
	end
end
function macFiles.onChange(fn)
	table.insert(macFiles.listeners, fn)
	return function()
		local i = table.find(macFiles.listeners, fn)
		if i then
			table.remove(macFiles.listeners, i)
		end
	end
end
-- Copies a file or a whole folder
function macFiles.copy(from, to)
	if macFiles.isFolder(from) then
		makefolder(to)
		for _, entry in ipairs(macListFolder(from)) do
			macFiles.copy(entry.path, macFiles.join(to, entry.name))
		end
	else
		writefile(to, readfile(from))
	end
end
function macFiles.remove(path)
	if macFiles.isFolder(path) then
		delfolder(path)
	elseif macFiles.isFile(path) then
		delfile(path)
	end
end
-- Moves (or renames) a file or folder; returns its new path, or nil and why
function macFiles.move(from, to)
	if from == to then
		return to
	elseif to:sub(1, #from + 1) == from .. "/" then
		return nil, "A folder can't go inside itself."
	elseif macFiles.exists(to) then
		return nil, "There's already something called “" .. macFiles.name(to) .. "” there."
	end
	local ok, problem = pcall(function()
		macFiles.copy(from, to)
		macFiles.remove(from)
	end)
	if not ok then
		pcall(macFiles.remove, to)
		return nil, "It couldn't be moved: " .. tostring(problem)
	end
	macFiles.changed()
	return to
end
function macFiles.rename(path, name)
	name = name:match("^%s*(.-)%s*$")
	local problem = macFiles.badName(name)
	if problem then
		return nil, problem
	end
	local target = macFiles.join(macFiles.parent(path), name)
	if target:lower() == path:lower() and target ~= path then
		-- (only the case changes: through a temporary name)
		local temp = path .. ".renaming"
		local moved, why = macFiles.move(path, temp)
		if not moved then
			return nil, why
		end
		return macFiles.move(temp, target)
	end
	return macFiles.move(path, target)
end
function macFiles.newFolder(folder)
	local path = macFiles.join(folder, macFiles.freeName(folder, "untitled folder"))
	makefolder(path)
	macFiles.changed()
	return path
end
function macFiles.newTextFile(folder)
	local path = macFiles.join(folder, macFiles.freeName(folder, "untitled", "txt"))
	writefile(path, "")
	macFiles.changed()
	return path
end
function macFiles.duplicate(path)
	local folder, name = macFiles.parent(path), macFiles.name(path)
	local base, extension = name, nil
	if macFiles.isFile(path) then
		base, extension = name:match("^(.+)%.([^.]+)$")
		base = base or name
	end
	local target = macFiles.join(folder, macFiles.freeName(folder, base .. " copy", extension))
	local ok, problem = pcall(macFiles.copy, path, target)
	if not ok then
		return nil, "It couldn't be copied: " .. tostring(problem)
	end
	macFiles.changed()
	return target
end

-- The Trash: {[name in the Trash] = where it came from}
function macFiles.trashIndex()
	local ok, index = pcall(function()
		return game:GetService("HttpService"):JSONDecode(readfile(MAC_TRASH_INDEX))
	end)
	return if ok and type(index) == "table" then index else {}
end
local function saveTrashIndex(index)
	pcall(function()
		writefile(MAC_TRASH_INDEX, game:GetService("HttpService"):JSONEncode(index))
	end)
end
function macFiles.inTrash(path)
	return path:sub(1, #MAC_TRASH_FOLDER + 1) == MAC_TRASH_FOLDER .. "/"
end
function macFiles.trash(path)
	if path == MAC_TRASH_FOLDER or MAC_TRASH_FOLDER:sub(1, #path + 1) == path .. "/" or path == MACOS_FOLDER then
		return nil, "That folder holds the Trash (and macOS's own files), so it can't go in the Trash."
	end
	if not macFiles.isFolder(MAC_TRASH_FOLDER) then
		pcall(function()
			if not isfolder(MACOS_FOLDER) then
				makefolder(MACOS_FOLDER)
			end
			makefolder(MAC_TRASH_FOLDER)
		end)
	end
	local name = macFiles.name(path)
	local base, extension = name, nil
	if macFiles.isFile(path) then
		base, extension = name:match("^(.+)%.([^.]+)$")
		base = base or name
	end
	local inside = macFiles.freeName(MAC_TRASH_FOLDER, base, extension)
	local moved, problem = macFiles.move(path, macFiles.join(MAC_TRASH_FOLDER, inside))
	if not moved then
		return nil, problem
	end
	local index = macFiles.trashIndex()
	index[inside] = path
	saveTrashIndex(index)
	return moved
end
function macFiles.putBack(path)
	local name = macFiles.name(path)
	local index = macFiles.trashIndex()
	local origin = index[name]
	if type(origin) ~= "string" then
		return nil, "macOS doesn't know where “" .. name .. "” came from. Drag it out in Finder instead."
	end
	local folder = macFiles.parent(origin)
	if folder ~= "" and not macFiles.isFolder(folder) then
		pcall(makefolder, folder)
	end
	if macFiles.exists(origin) then
		origin = macFiles.join(folder, macFiles.freeName(folder, (macFiles.name(origin):gsub("%.[^.]+$", "")) .. " (put back)", macFiles.name(origin):match("%.([^.]+)$")))
	end
	local moved, problem = macFiles.move(path, origin)
	if moved then
		index[name] = nil
		saveTrashIndex(index)
	end
	return moved, problem
end
function macFiles.trashCount()
	local ok, entries = pcall(macFiles.list, MAC_TRASH_FOLDER)
	return if ok then #entries else 0
end
-- Deletes for good what's in the Trash (or just `path`, one item in it)
function macFiles.deleteForGood(path)
	local index = macFiles.trashIndex()
	local items = if path then {{path = path, name = macFiles.name(path)}} else (select(2, pcall(macFiles.list, MAC_TRASH_FOLDER)) or {})
	for _, entry in ipairs(type(items) == "table" and items or {}) do
		pcall(macFiles.remove, entry.path)
		index[entry.name] = nil
	end
	saveTrashIndex(index)
	macFiles.changed()
end

-- ---------- The music library on GitHub ----------
-- The repo's music folder is a music tree like coolui_music: category folders
-- with an info.json, songs and pictures. Every start (Load macOS) and every
-- Restart reads what's in it (music-index.json, which a GitHub Action keeps
-- up to date) and downloads what's new or changed into coolui_music. Songs
-- you add yourself stay, and a file from
-- GitHub you delete stays deleted until it changes on GitHub (or Redownload).
-- What came from GitHub is remembered in coolui_assets/music_library.json.
local macMusicLibrary = {file = MACOS_FOLDER .. "/music_library.json", folder = "music", lastResult = nil}
do
	local HttpService = game:GetService("HttpService")

	local function getJson(url)
		local send = request or http_request
		local body
		if send then
			local response = send({
				Url = url, Method = "GET",
				Headers = {["User-Agent"] = "macOS-in-Roblox", Accept = "application/vnd.github+json"},
			})
			if type(response) ~= "table" or (response.StatusCode or 200) >= 300 then
				error("GitHub answered " .. tostring(type(response) == "table" and response.StatusCode or "nothing"), 0)
			end
			body = response.Body
		else
			body = game:HttpGet(url)
		end
		return HttpService:JSONDecode(body)
	end

	-- A repo path as a URL (spaces and the like escaped)
	local function urlPath(path)
		return (path:gsub("[^%w%-%._~/]", function(character)
			return string.format("%%%02X", string.byte(character))
		end))
	end

	local function readState()
		local ok, state = pcall(function()
			return HttpService:JSONDecode(readfile(macMusicLibrary.file))
		end)
		if ok and type(state) == "table" and type(state.files) == "table" then
			return state
		end
		return {files = {}}
	end

	local function fileSize(path)
		local ok, data = pcall(readfile, path)
		return if ok and type(data) == "string" then #data else -1
	end

	-- A file's id the way git names it (sha1 of "blob <size>\0<data>"), so a
	-- copy already here can be matched exactly; nil when the executor can't
	-- hash, or for big files (songs), which go by size instead
	local function gitSha(path, size)
		local hash = type(crypt) == "table" and crypt.hash
		if type(hash) ~= "function" or size < 0 or size > 4 * 1024 * 1024 then
			return nil
		end
		local ok, digest = pcall(function()
			local data = readfile(path)
			return hash("blob " .. #data .. "\0" .. data, "sha1")
		end)
		return if ok and type(digest) == "string" and #digest == 40 then digest:lower() else nil
	end

	-- What's in the music tree. First music-index.json from raw.githubusercontent
	-- (a GitHub Action writes it after every change, and raw files have no
	-- hourly limit), else GitHub's API, which allows only 60 requests an hour
	-- per internet address. Returns {sha, tree = {{path, sha, size}}, commit?}.
	local function listMusic()
		local okIndex, index = pcall(getJson, ("https://raw.githubusercontent.com/%s/%s/music-index.json?t=%d"):format(ASSET_REPO, ASSET_BRANCH, os.time()))
		if okIndex and type(index) == "table" and type(index.version) == "string" and type(index.files) == "table" then
			local tree = {}
			for _, file in ipairs(index.files) do
				if type(file) == "table" and type(file.path) == "string" and type(file.sha) == "string" then
					table.insert(tree, {type = "blob", path = macMusicLibrary.folder .. "/" .. file.path, sha = file.sha, size = tonumber(file.size)})
				end
			end
			return {sha = "index:" .. index.version, tree = tree, commit = if type(index.commit) == "string" and #index.commit == 40 then index.commit else nil}
		end
		local okApi, listing = pcall(getJson, ("https://api.github.com/repos/%s/git/trees/%s?recursive=1"):format(ASSET_REPO, ASSET_BRANCH))
		if okApi then
			return listing
		end
		error(tostring(listing) .. (if tostring(listing):find("403") then " (GitHub's hourly limit; it resets within an hour)" else ""), 0)
	end

	-- Downloads what's new on GitHub. `report(done, total, file)` says what
	-- it's downloading; `everything` gets every file again (Redownload). Yields.
	-- Returns {added = {paths}, updated = {paths}, failed = count}; errors if
	-- GitHub can't be reached.
	function macMusicLibrary.sync(report, everything)
		local state = if everything then {files = {}} else readState()
		local listing = listMusic()
		local result = {added = {}, updated = {}, failed = 0}
		if not everything and listing.sha and state.version == listing.sha then
			return result -- nothing has changed on GitHub since the last check
		end
		local prefix = macMusicLibrary.folder .. "/"
		local wanted = {}
		for _, item in ipairs(listing.tree or {}) do
			if item.type == "blob" and type(item.path) == "string" and item.path:sub(1, #prefix) == prefix then
				local relative = item.path:sub(#prefix + 1)
				local localPath = MUSIC_FOLDER .. "/" .. relative
				local checked, exists = pcall(isfile, localPath)
				exists = checked and exists == true
				local known = state.files[relative]
				local same = false
				if known == item.sha then
					continue -- already here (or deleted here on purpose)
				elseif not known and exists then
					-- (put here some other way, like Lyric Studio: the same file, or an older one?)
					local size = fileSize(localPath)
					local sha = if size == item.size then gitSha(localPath, size) else nil
					same = size == item.size and (sha == nil or sha == item.sha)
				end
				if same then
					state.files[relative] = item.sha -- the same file was already here
				else
					table.insert(wanted, {path = item.path, relative = relative, localPath = localPath, sha = item.sha, size = item.size, new = not exists})
				end
			end
		end
		for i, file in ipairs(wanted) do
			if report then
				report(i - 1, #wanted, file.relative)
			end
			-- (from the commit the index describes when it says; otherwise the
			-- ?v= makes GitHub's cache fetch this exact version)
			local ok, data = pcall(function()
				if listing.commit then
					return game:HttpGet(("https://raw.githubusercontent.com/%s/%s/%s"):format(ASSET_REPO, listing.commit, urlPath(file.path)))
				end
				return game:HttpGet(("https://raw.githubusercontent.com/%s/%s/%s?v=%s"):format(ASSET_REPO, ASSET_BRANCH, urlPath(file.path), file.sha))
			end)
			if ok and type(data) == "string" and (type(file.size) ~= "number" or #data == file.size) then
				local saved = pcall(function()
					local folder = MUSIC_FOLDER
					if not isfolder(folder) then
						makefolder(folder)
					end
					for part in file.relative:gmatch("([^/]+)/") do
						folder ..= "/" .. part
						if not isfolder(folder) then
							makefolder(folder)
						end
					end
					writefile(file.localPath, data)
				end)
				if saved then
					state.files[file.relative] = file.sha
					table.insert(if file.new then result.added else result.updated, file.relative)
				else
					result.failed += 1
				end
			else
				result.failed += 1
			end
		end
		if report and #wanted > 0 then
			report(#wanted, #wanted, nil)
		end
		-- (with a failure, the next start looks again)
		state.version = if result.failed == 0 then listing.sha else nil
		pcall(function()
			ensureMacFolder()
			writefile(macMusicLibrary.file, HttpService:JSONEncode(state))
		end)
		macMusicLibrary.lastResult = result
		return result
	end

	-- What a sync added, in words ("2 new songs in Lofi and Dance"), or nil
	-- if it added no songs or categories
	function macMusicLibrary.describe(result)
		if not result or #result.added == 0 then
			return nil
		end
		local songs, places, seen = 0, {}, {}
		local function titleOf(folder)
			local ok, info = pcall(function()
				return HttpService:JSONDecode(readfile(MUSIC_FOLDER .. "/" .. folder .. "/info.json"))
			end)
			return if ok and type(info) == "table" and type(info.title) == "string" and info.title ~= "" then info.title else folder:match("([^/]+)$")
		end
		local newCategories = {}
		for _, path in ipairs(result.added) do
			local folder = path:match("^(.+)/[^/]+$")
			if MAC_AUDIO_EXTENSIONS[macExtension(path)] then
				songs += 1
				if folder and not seen[folder] then
					seen[folder] = true
					table.insert(places, titleOf(folder))
				end
			elseif folder and path:match("/info%.json$") then
				table.insert(newCategories, titleOf(folder))
			end
		end
		local function list(names)
			if #names <= 1 then
				return names[1] or ""
			end
			return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
		end
		if songs > 0 then
			return songs .. (if songs == 1 then " new song" else " new songs") .. (if #places > 0 then " in " .. list(places) else "")
		elseif #newCategories > 0 then
			return "New " .. (if #newCategories == 1 then "category: " else "categories: ") .. list(newCategories)
		end
		return nil
	end
end

-- ---------- Masters inside Music ----------
-- Masters is a Roblox music player (DanielNov2014/Masters-client-sided) that
-- runs on the client from three files its installer puts in the workspace:
-- Masters.rbxm (the UI and modules), MastersLogic.lua (the Handler) and its
-- loader. Music's "Masters" style runs it inside the Music window: the same
-- files (downloaded here if they're missing), loaded the way its loader does,
-- with a few changes so it lives in a window instead of on the screen, can play
-- the Mac's own songs, and keeps Roblox's public music behind a setting:
--   * the Mac's songs get negative ids (Roblox's are positive), which Masters'
--     own checks accept; MastersSoundUri / MastersAudioMetadata turn them into
--     the song's file, title and artist
--   * every `ui.Interface` becomes MastersIface(), so the Interface can be moved
--     into the window, and Main lays it out fullscreen (in the window) there
--   * a block is added to the end of the Handler (MASTERS_BRIDGE_BLOCK): it
--     shows the Mac's categories as stations and Discovery rows, finds their
--     lyrics and covers, adds "Public music" to Settings > Extras, and gives
--     Music attach/detach.
-- Masters can only start once per server (a second copy doubles every button),
-- so it stays loaded, hidden and paused, while Music is closed.
local macMasters = {}
do
	local HttpService = game:GetService("HttpService")
	local RAW = "https://raw.githubusercontent.com/DanielNov2014/Masters-client-sided/main/"
	local FILES = {"Masters.rbxm", "MastersLogic.lua", "MastersShareAPI.txt", "MastersPresenceWS.txt"}
	local REQUIRED = {["Masters.rbxm"] = true, ["MastersLogic.lua"] = true}

	-- What Masters and Music share (it outlives Music windows and even macOS
	-- restarts): the song snapshot, ids by file, and the hooks the block sets
	function macMasters.bridge()
		local bridge = rawget(_G, "MacOSMastersBridge")
		if not bridge then
			bridge = {ids = {}, nextId = 0, durations = {}, snapshot = {songs = {}, categories = {}}}
			rawset(_G, "MacOSMastersBridge", bridge)
		end
		return bridge
	end

	local function escape(text)
		return (text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
	end
	-- (plain text unless `isPattern`; the replacement is used as is)
	local function replace(source, find, replacement, isPattern)
		local count = 0
		local out = source:gsub(if isPattern then find else escape(find), function()
			count += 1
			return replacement
		end)
		return out, count
	end

	-- Masters started from its own loader (not from Music) can't be moved in
	local function runningOnItsOwn()
		local bridge = rawget(_G, "MacOSMastersBridge")
		if bridge and bridge.started then
			return false
		end
		if rawget(_G, "Queue") ~= nil or ReplicatedStorage:FindFirstChild("Masters(Storage)") then
			return true
		end
		local playerGui = player:FindFirstChild("PlayerGui")
		return playerGui ~= nil and playerGui:FindFirstChild("Masters") ~= nil
	end

	-- Downloads the Masters files that aren't in the workspace (never replaces
	-- one that is: Masters' own updater looks after those), checked against
	-- the release's manifest
	function macMasters.install(report)
		local missing = {}
		for _, name in ipairs(FILES) do
			if not isfile(name) then
				table.insert(missing, name)
			end
		end
		if #missing == 0 then
			return true
		end
		local okManifest, manifest = pcall(function()
			return HttpService:JSONDecode(game:HttpGet(RAW .. "manifest.json?v=" .. os.time()))
		end)
		manifest = if okManifest and type(manifest) == "table" then manifest else {}
		for i, name in ipairs(missing) do
			report(string.format("Downloading Masters %d of %d", i, #missing), name)
			local entry = manifest[name]
			local ok, data = pcall(function()
				return game:HttpGet(RAW .. name .. (if type(entry) == "table" and entry.sha256 then "?v=" .. entry.sha256 else ""))
			end)
			local good = ok and type(data) == "string" and #data > 0 and data ~= "404: Not Found"
			if good and type(entry) == "table" and type(entry.sha256) == "string" then
				local okHash, digest = pcall(crypt.hash, data, "sha256")
				if okHash and type(digest) == "string" and digest:lower() ~= entry.sha256:lower() then
					good = false
				end
			end
			if good then
				writefile(name, data)
			elseif REQUIRED[name] then
				return nil, "Couldn't download " .. name .. " from GitHub."
			end
		end
		return true
	end

	-- Starts Masters (once), hidden; yields until its bridge block is ready.
	-- `report(title, detail)` says what it's doing. Returns true, or nil and why.
	function macMasters.start(report)
		report = report or function() end
		local bridge = macMasters.bridge()
		if bridge.ready then
			return true
		end
		if not bridge.started then
			if runningOnItsOwn() then
				return nil, "Masters is already running in this server from its own loader, so it can't move into Music. Rejoin and open it from Music instead."
			end
			bridge.started = true
			bridge.failed = nil
			local ok, err = pcall(function()
				local okInstall, problem = macMasters.install(report)
				if not okInstall then
					error(problem, 0)
				end
				report("Starting Masters…", "")

				-- Public music's saved setting, before Masters starts loading the catalogue
				pcall(function()
					local store = HttpService:JSONDecode(readfile("MastersData_" .. tostring(player.UserId) .. ".json"))
					local extras = type(store) == "table" and type(store.Settings) == "table" and store.Settings.Extras
					rawset(_G, "MastersPublicOff", if type(extras) == "table" and extras.PublicMusic == false then true else nil)
				end)

				local package = game:GetObjects(macCustomAsset("Masters.rbxm"))[1]
				local storage = package and package:FindFirstChild("Masters(Storage)")
				local ui = package and package:FindFirstChild("Masters")
				if not (storage and ui) then
					error("Masters.rbxm doesn't hold the Masters package.", 0)
				end

				-- No server here: every remote becomes a Bindable the Handler answers itself
				for _, root in ipairs({storage, ui}) do
					for _, instance in ipairs(root:GetDescendants()) do
						if instance:IsA("RemoteFunction") or instance:IsA("RemoteEvent") then
							local bindable = Instance.new(if instance:IsA("RemoteFunction") then "BindableFunction" else "BindableEvent")
							bindable.Name = instance.Name
							for _, child in ipairs(instance:GetChildren()) do
								child.Parent = bindable
							end
							bindable.Parent = instance.Parent
							instance:Destroy()
						end
					end
				end

				-- The modules' changes (as source text, before they're compiled)
				local modules = storage:FindFirstChild("Modules")
				local function patchModule(name, edits)
					local module = modules and modules:FindFirstChild(name)
					local hidden = module and module:FindFirstChild("HiddenSource")
					if not hidden then
						return
					end
					local text = hidden.Value
					for _, edit in ipairs(edits) do
						local count
						text, count = replace(text, edit[1], edit[2], edit[3])
						if count == 0 then
							warn("[MASTERS] " .. name .. " has changed: couldn't find " .. edit[1])
						end
					end
					hidden.Value = text
				end
				patchModule("Queue", {
					{'"rbxassetid://" .. Id', "_G.MastersSoundUri(Id)"},
					{'"rbxassetid://" .. SongId', "_G.MastersSoundUri(SongId)"},
					-- (its quick stand-in details: the Mac's songs have their own, and
					-- Roblox's get their real ones a moment later)
					{'Title = "Track " .. tostring(SongId),', 'Title = (tonumber(SongId) or 0) < 0 and _G.MastersAudioMetadata({SongId})[1].Title or "Track " .. tostring(SongId),'},
					{'Artist = "Masters Artist",', 'Artist = (tonumber(SongId) or 0) < 0 and (_G.MastersAudioMetadata({SongId})[1].Artist or "") or "Masters Artist",'},
					{"Duration = 180", "Duration = (tonumber(SongId) or 0) < 0 and _G.MastersAudioMetadata({SongId})[1].Duration or 180"},
					{"local function LoadMetadata(SongId)", "local function LoadMetadata(SongId)\n\ttask.spawn(_G.MastersFillMetadata, SongId, State, module)"},
				})
				patchModule("Main", {
					{"ui%.Interface%f[^%w_]", "_G.MastersIface()", true},
					{"Utilities.GetViewportRatio() > 1300", '(not rawget(_G, "MastersEmbedded") and Utilities.GetViewportRatio() > 1300)'},
					{"GuiService.TopbarInset.Height", '(rawget(_G, "MastersEmbedded") and 0 or GuiService.TopbarInset.Height)'},
					{"CornerRadius = UDim.new(0, 0)", 'CornerRadius = UDim.new(0, rawget(_G, "MastersEmbedded") and 14 or 0)'},
					-- In the window: its 800x450 layout scaled up to fill it, and the
					-- windowed gaps above Now Playing's panel, new playlists and Settings
					{"TweenService:Create(_G.MastersIface(), smooth, {Size = UDim2.fromScale(1, 1)}):Play()", "TweenService:Create(_G.MastersIface(), smooth, {Size = _G.MastersEmbedSize()}):Play()"},
					{"frame.Full.NowPlaying.Content.Panel.padding, smooth, {PaddingTop = UDim.new(0, InsetY)}", 'frame.Full.NowPlaying.Content.Panel.padding, smooth, {PaddingTop = UDim.new(0, rawget(_G, "MastersEmbedded") and 30 or InsetY)}'},
					{"frame.Full.PlaylistCreation.padding, smooth, {PaddingTop = UDim.new(0, InsetY)}", 'frame.Full.PlaylistCreation.padding, smooth, {PaddingTop = UDim.new(0, rawget(_G, "MastersEmbedded") and 15 or InsetY)}'},
					{"frame.Full.Settings.padding, smooth, {PaddingTop = UDim.new(0, InsetY)}", 'frame.Full.Settings.padding, smooth, {PaddingTop = UDim.new(0, rawget(_G, "MastersEmbedded") and 20 or InsetY)}'},
				})
				-- (but Share opens as Masters' small desktop popover by the pointer,
				-- not stretched to 95% of the screen's height)
				local mainSource = modules and modules:FindFirstChild("Main") and modules.Main:FindFirstChild("HiddenSource")
				if mainSource then
					local text, count = mainSource.Value:gsub('%(not rawget%(_G, "MastersEmbedded"%) and (Utilities%.GetViewportRatio%(%) > 1300)%)(%s*then%s*ShareSheet%.MainFrame%.scale%.Scale = 1)', "%1%2")
					if count == 0 then
						warn("[MASTERS] Main has changed: couldn't find the Share sheet's size")
					end
					mainSource.Value = text
				end
				-- (Masters' loader's own fix, until its package has it: a song that
				-- ends with nothing after it and repeat off stops instead of replaying)
				local queueSource = modules and modules:FindFirstChild("Queue") and modules.Queue:FindFirstChild("HiddenSource")
				if queueSource and not queueSource.Value:find("MastersStopGuard", 1, true) then
					local guard = 'if State.Settings.RepeatMode ~= "Song" and not State.Settings.Shuffle and #State.MasterList <= 1 and #State.Queue == 0 then return end -- MastersStopGuard\n\t\t\t'
					queueSource.Value = queueSource.Value:gsub(
						"(if State%.IsLoading or State%.IsCrossfading then return end%s*\n%s*if State%.IsPaused then return end%s*\n%s*)module%.Next%(%)",
						function(lead)
							return lead .. guard .. "module.Next()"
						end, 1)
				end

				storage.Parent = ReplicatedStorage
				ui.Enabled = false
				ui.Parent = player:WaitForChild("PlayerGui")

				rawset(_G, "MastersInterface", ui:FindFirstChild("Interface"))
				rawset(_G, "MastersIface", function()
					return rawget(_G, "MastersInterface")
				end)
				rawset(_G, "MastersEmbedded", true)
				-- A song id as a SoundId: the Mac's songs are files
				rawset(_G, "MastersSoundUri", function(id)
					local n = tonumber(id)
					if n and n < 0 then
						local song = macMasters.bridge().snapshot.songs[n]
						local ok, asset = pcall(function()
							return macSongAsset(song)
						end)
						return if ok then asset else ""
					end
					return "rbxassetid://" .. tostring(id)
				end)
				-- AssetService:GetAudioMetadataAsync, but the Mac's songs answer for
				-- themselves (the rest go to Roblox, keeping their places)
				rawset(_G, "MastersAudioMetadata", function(list, fetch)
					fetch = fetch or function(ids)
						return game:GetService("AssetService"):GetAudioMetadataAsync(ids)
					end
					local out, numeric, slots = {}, {}, {}
					for i, id in ipairs(list) do
						local n = tonumber(id)
						if n and n < 0 then
							local song = macMasters.bridge().snapshot.songs[n]
							out[i] = if song then {
								AssetId = tostring(n), Id = n, Title = song.title, Artist = song.artist or "",
								Duration = song.duration or 0, AudioType = Enum.AudioSubType.Music, Tags = {song.category},
							} else {AssetId = "0"}
						else
							table.insert(numeric, id)
							table.insert(slots, i)
						end
					end
					if #numeric > 0 then
						local ok, result = pcall(fetch, numeric)
						for k, i in ipairs(slots) do
							out[i] = if ok and type(result) == "table" and result[k] then result[k] else {AssetId = "0"}
						end
					end
					return out
				end)
				-- Masters' size in the window: its 800x450 layout, scaled up to fill
				-- it (the bridge keeps `scale` up to date)
				rawset(_G, "MastersEmbedSize", function()
					local scale = macMasters.bridge().scale or 1
					return UDim2.fromScale(1 / scale, 1 / scale)
				end)
				-- A Roblox song's real title, artist and length, for the song that's
				-- playing (Masters' queue starts it with "Track <id>" / "Masters Artist")
				rawset(_G, "MastersFillMetadata", function(id, state, queue)
					local n = tonumber(id)
					if not n or n <= 0 then
						return
					end
					task.wait()
					local ok, result = pcall(function()
						return game:GetService("AssetService"):GetAudioMetadataAsync({n})
					end)
					local meta = ok and type(result) == "table" and result[1]
					local current = state.CurrentMetadata
					if type(meta) ~= "table" or type(current) ~= "table" or tostring(state.CurrentSongId) ~= tostring(id) or tostring(current.Id) ~= tostring(id) then
						return
					end
					if type(meta.Title) == "string" and meta.Title ~= "" then
						current.Title = meta.Title
					end
					if type(meta.Artist) == "string" and meta.Artist ~= "" then
						current.Artist = meta.Artist
					end
					if type(meta.Duration) == "number" and meta.Duration > 0 then
						current.Duration = meta.Duration
					end
					queue.QueueUpdated:Fire()
				end)
				-- Masters sets some parts up as they're added under its ScreenGui; in
				-- the window they're added under Interface, so it hears both (once
				-- each, and not again when Interface moves back)
				rawset(_G, "MastersDescendantAdded", function(root, callback)
					local seen = setmetatable({}, {__mode = "k"})
					local iface = rawget(_G, "MastersInterface")
					for _, holder in ipairs({root, iface}) do
						for _, item in ipairs(holder:GetDescendants()) do
							seen[item] = true
						end
					end
					local function handle(item)
						if not seen[item] then
							seen[item] = true
							callback(item)
						end
					end
					if iface and iface ~= root then
						iface.DescendantAdded:Connect(handle)
					end
					return root.DescendantAdded:Connect(handle)
				end)

				-- The modules are compiled from their HiddenSource, like Masters' loader
				local registry = {}
				local realRequire = require
				local function loadModule(module)
					local hidden = module:FindFirstChild("HiddenSource")
					if not hidden then
						return nil
					end
					local body = hidden.Value:gsub(":InvokeServer%(", ":Invoke("):gsub(":FireServer%(", ":Fire(")
					local compiled, compileError = loadstring("local script = ...; local require = _G.MastersRequire;\n" .. body, "=" .. module.Name)
					if not compiled then
						warn("[MASTERS] " .. module.Name .. " doesn't compile: " .. tostring(compileError))
						return nil
					end
					local okRun, result = xpcall(compiled, debug.traceback, module)
					result = if okRun then result else {}
					if not okRun then
						warn("[MASTERS] " .. module.Name .. " failed: " .. tostring(result))
					end
					registry[module] = result
					registry[module.Name] = result
					return result
				end
				rawset(_G, "MastersRequire", function(target)
					if registry[target] then
						return registry[target]
					end
					if typeof(target) == "Instance" and target:IsA("ModuleScript") then
						return loadModule(target)
					end
					return realRequire(target)
				end)

				-- The Handler, changed the same way, with the bridge block on the end
				local logic = readfile("MastersLogic.lua")
				logic = replace(logic, "ui%.Interface%f[^%w_]", "_G.MastersIface()", true)
				logic = replace(logic, 'game:GetService("AssetService"):GetAudioMetadataAsync(', "_G.MastersAudioMetadata(")
				logic = replace(logic, "AssetService:GetAudioMetadataAsync(", "_G.MastersAudioMetadata(")
				logic = replace(logic, '"rbxassetid://" .. tostring(_G.CurrentSongId)', "_G.MastersSoundUri(_G.CurrentSongId)")
				logic = replace(logic, "\nAudios.LoadAudios(AudiosLoaded)", '\nif not rawget(_G, "MastersPublicOff") then Audios.LoadAudios(AudiosLoaded) end')
				logic = replace(logic, "ui.DescendantAdded:Connect(", "_G.MastersDescendantAdded(ui, ")
				-- (Masters skips breaks of 5 s or less; Lyric Studio's Clean Up marks
				-- instrumental breaks from 2 s)
				logic = replace(logic, "if (LineData.TimeEnd - LineData.TimeStart) > 5 then", "if (LineData.TimeEnd - LineData.TimeStart) >= 2 then")
				-- (Now Playing's background is told which song it's for, so the block
				-- can lay the song's listening image over it)
				logic = replace(logic, "NowPlayingBackground(Utilities.GetCoverForSong(SongId))", "NowPlayingBackground(Utilities.GetCoverForSong(SongId), SongId)")
				-- (For You and Explore wait for the catalogue before drawing; a
				-- Discovery rebuilt meanwhile has removed their old rows)
				logic = replace(logic, "local ItemLoaded = Container.Content:FindFirstChild(Data.Id)", 'if not Container:FindFirstChild("Content") then break end local ItemLoaded = Container.Content:FindFirstChild(Data.Id)')
				logic = replace(logic, 'repeat task.wait(1) until Main.GetState() == "Full"', 'repeat task.wait(1) until Main.GetState() == "Full" if not Container:FindFirstChild("Content") then return end')
				logic ..= "\n" .. macMasters.BLOCK
				local run, compileError = loadstring(logic, "=MastersLogic")
				if not run then
					error("MastersLogic.lua doesn't compile: " .. tostring(compileError), 0)
				end
				setfenv(run, setmetatable({require = rawget(_G, "MastersRequire"), script = ui}, {__index = getfenv()}))
				task.spawn(function()
					local okRun, runError = xpcall(run, debug.traceback)
					if not okRun then
						bridge.failed = "Masters stopped with an error: " .. tostring(runError):match("^[^\n]*")
						warn("[MASTERS] " .. tostring(runError))
					end
				end)
			end)
			if not ok then
				bridge.failed = tostring(err)
				warn("[MASTERS] couldn't start: " .. tostring(err))
			end
		end
		local started = os.clock()
		repeat
			task.wait(0.25)
		until bridge.ready or bridge.failed or os.clock() - started > 90
		if bridge.ready then
			return true
		end
		return nil, bridge.failed or "Masters took too long to start."
	end

	-- Puts Masters in `container` (a frame in the Music window); `onClose` runs
	-- when Masters' own Close is pressed
	function macMasters.attach(container, onClose)
		local bridge = macMasters.bridge()
		if bridge.ready and bridge.attach then
			bridge.onClose = onClose
			bridge.attach(container)
		end
	end

	-- Takes Masters out of the window again (hidden, paused)
	function macMasters.detach()
		local bridge = rawget(_G, "MacOSMastersBridge")
		if bridge and bridge.ready and bridge.detach and bridge.attached then
			bridge.detach()
		end
	end

	-- Appended to MastersLogic.lua: runs inside the Handler, after it has set
	-- everything up, with its locals (ui, Main, Queue, Audios, Utilities, Signal,
	-- SettingsPage, SettingsPageProperties, MastersBackend, AudiosLoaded, ...)
	macMasters.BLOCK = [==[
-- [[ macOS in Roblox: Masters inside the Music app (added by macOS when it starts Masters) ]]
do
	local Bridge = rawget(_G, "MacOSMastersBridge")
	if Bridge then
		local ok, err = pcall(function()
			local Interface = _G.MastersIface()
			local function library()
				return Bridge.snapshot or {songs = {}, categories = {}}
			end
			local function isMac(id)
				id = tonumber(id)
				return id ~= nil and id < 0
			end
			-- Public music: Settings > Extras (on unless it's been switched off)
			local function publicOn()
				local data = SettingsPageProperties and SettingsPageProperties.Data
				local extras = data and data.Extras
				if type(extras) == "table" and extras.PublicMusic ~= nil then
					return extras.PublicMusic ~= false
				end
				return not rawget(_G, "MastersPublicOff")
			end
			Bridge.publicOn = publicOn

			-- The sidebar, mini player and Settings sit in see-through CanvasGroups,
			-- which Roblox draws blurry at window size; here they're plain frames
			-- (Masters only reaches them by name, and never fades them)
			local function flatten(group)
				if not (group and group:IsA("CanvasGroup")) then
					return
				end
				local frame = Instance.new("Frame")
				for _, property in ipairs({"AnchorPoint", "Position", "Size", "ZIndex", "BackgroundTransparency", "BackgroundColor3",
					"BorderSizePixel", "Visible", "LayoutOrder", "Interactable", "Active", "SizeConstraint", "AutomaticSize", "Rotation"}) do
					pcall(function()
						frame[property] = group[property]
					end)
				end
				frame.ClipsDescendants = true
				frame.Name = group.Name
				for _, child in ipairs(group:GetChildren()) do
					child.Parent = frame
				end
				group.Name ..= "Canvas"
				group.Visible = false
				frame.Parent = group.Parent
			end
			local full = Interface.Frame.Full
			flatten(full:FindFirstChild("Content"))
			-- (the new frame is drawn after Now Playing, which shares its layer, so
			-- Now Playing goes one up to stay on top of it)
			local nowPlaying = full:FindFirstChild("NowPlaying")
			if nowPlaying and full:FindFirstChild("Content") and nowPlaying.ZIndex <= full.Content.ZIndex then
				nowPlaying.ZIndex = full.Content.ZIndex + 1
			end
			local settingsScroll = full:FindFirstChild("Settings") and full.Settings:FindFirstChild("Scroll")
			for _, name in ipairs({"Playback", "Extras", "Socials"}) do
				local section = settingsScroll and settingsScroll:FindFirstChild(name)
				flatten(section and section:FindFirstChild("Container"))
			end

			-- A row's arrows also follow the window's size (Masters only checks
			-- when the row scrolls or fills)
			local CollectionService = game:GetService("CollectionService")
			local function watchRow(row)
				local content = row:FindFirstChild("Content")
				local util = row:FindFirstChild("Util")
				local nav = util and util:FindFirstChild("Navigation")
				if not (content and nav and content:IsA("ScrollingFrame")) then
					return
				end
				local function update()
					local x = content.CanvasPosition.X
					local furthest = content.AbsoluteCanvasSize.X - content.AbsoluteWindowSize.X
					if nav:FindFirstChild("Left") then
						nav.Left.Visible = x > 1
					end
					if nav:FindFirstChild("Right") then
						nav.Right.Visible = furthest > 0 and x < furthest - 1
					end
				end
				content:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(update)
				content:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(update)
				task.defer(update)
			end
			for _, row in ipairs(CollectionService:GetTagged("MastersHorizontalContainer")) do
				watchRow(row)
			end
			_G.MastersDescendantAdded(ui, function(item)
				if item:HasTag("MastersHorizontalContainer") then
					watchRow(item)
				end
			end)

			-- Discovery gets rebuilt (new plays, public music switched on), but For
			-- You, Explore and the genres only fill as the catalogue streams in, so
			-- whatever listens later is handed the parts that already arrived
			local chunkSignal = Audios.ChunkLoaded
			local realConnect = chunkSignal.Connect
			chunkSignal.Connect = function(self, handler)
				if self == chunkSignal and type(AudiosLoaded) == "table" then
					for index, chunk in pairs(AudiosLoaded) do
						if type(chunk) == "table" and #chunk > 0 then
							local okReplay, problem = pcall(handler, index, chunk)
							if not okReplay then
								warn("[MASTERS] couldn't refill Discovery: " .. tostring(problem))
							end
						end
					end
				end
				return realConnect(self, handler)
			end

			-- Covers: the song's picture, else its category's, else Masters' own
			local originalCover = Utilities.GetCoverForSong
			Utilities.GetCoverForSong = function(id, ...)
				if isMac(id) then
					local song = library().songs[tonumber(id)]
					return song and song.cover or "rbxassetid://74118540785733"
				end
				return originalCover(id, ...)
			end

			-- Titles, artists and lengths of the Mac's songs
			local originalMetadata = Audios.GetAudioMetadataAsync
			Audios.GetAudioMetadataAsync = function(ids, ...)
				if type(ids) ~= "table" then
					return originalMetadata(ids, ...)
				end
				return _G.MastersAudioMetadata(ids, originalMetadata)
			end

			-- Search: the Mac's songs first, then Roblox's (while public music is on)
			local originalSearch = Audios.SearchAudiosByKeyword
			Audios.SearchAudiosByKeyword = function(keyword, ...)
				local hits = {}
				local wanted = tostring(keyword or ""):lower()
				if wanted ~= "" then
					for id, song in pairs(library().songs) do
						local text = (song.title .. " " .. (song.artist or "") .. " " .. (song.category or "")):lower()
						if text:find(wanted, 1, true) then
							table.insert(hits, {
								Id = id, Title = song.title, Artist = song.artist or "", Duration = song.duration or 0,
								Tags = {song.category}, AudioType = "Music",
							})
						end
					end
					table.sort(hits, function(a, b)
						return a.Title:lower() < b.Title:lower()
					end)
				end
				local signal = Signal.new()
				if publicOn() then
					local data = originalSearch(keyword, ...)
					if #hits == 0 then
						return data
					end
					task.defer(function()
						signal:Fire(false, hits)
						data.ChunkLoaded:Connect(function(finished, chunk)
							signal:Fire(finished, chunk)
						end)
					end)
					return {ChunkLoaded = signal, Advance = data.Advance, Results = data.Results, Finished = data.Finished}
				end
				task.defer(function()
					if #hits > 0 then
						signal:Fire(false, hits)
					end
					signal:Fire(true, {})
				end)
				return {ChunkLoaded = signal, Advance = function() end, Results = hits, Finished = true}
			end

			-- Roblox's catalogue (For You, Explore, genres) only while public music
			-- is on; off, it counts as loaded so nothing waits for it
			local originalLoad, originalIsLoaded = Audios.LoadAudios, Audios.IsLoaded
			local publicLoaded = not rawget(_G, "MastersPublicOff")
			Audios.LoadAudios = function(...)
				if not publicOn() then
					task.defer(function()
						Audios.ChunkLoadingFinished:Fire()
					end)
					return
				end
				publicLoaded = true
				return originalLoad(...)
			end
			Audios.IsLoaded = function()
				if not publicOn() then
					return true
				end
				return originalIsLoaded()
			end
			if not publicLoaded then
				task.defer(function()
					Audios.ChunkLoadingFinished:Fire()
				end)
			end
			-- With public music off, Roblox's songs (positive ids) also leave the
			-- rows already built (Keep Playing, For You, Explore...), and rows left
			-- empty go too; back on, they come back as they were
			-- (Roblox's stations go too: in the stations shelf, anything that isn't
			-- one of the Mac's categories)
			local hiddenByMac = setmetatable({}, {__mode = "k"})
			local function tidyDiscovery()
				local discovery = Full.Container:FindFirstChild("Discovery")
				if not discovery then
					return
				end
				local off = not publicOn()
				local macNames = {}
				for _, category in ipairs(library().categories) do
					macNames[category.title] = true
				end
				for _, section in ipairs(discovery:GetChildren()) do
					local content = section:IsA("GuiObject") and section:FindFirstChild("Content")
					local stations = section.Name == "LocalStations"
					if content and not section.Name:match("^macOS") then
						local shown = 0
						for _, item in ipairs(content:GetChildren()) do
							if item:IsA("GuiObject") then
								local id = tonumber(item.Name)
								local public = if stations then not macNames[item.Name] else (id ~= nil and id > 0)
								if off and public and item.Visible then
									item.Visible = false
									hiddenByMac[item] = true
								elseif not off and hiddenByMac[item] then
									item.Visible = true
									hiddenByMac[item] = nil
								end
								if item.Visible then
									shown += 1
								end
							end
						end
						if off and shown == 0 and section.Visible then
							section.Visible = false
							hiddenByMac[section] = true
						elseif not off and hiddenByMac[section] then
							section.Visible = true
							hiddenByMac[section] = nil
						end
					end
				end
			end
			task.spawn(function()
				while true do
					task.wait(1.5)
					pcall(tidyDiscovery)
				end
			end)
			-- Switching only hides or shows what's there: rebuilding Discovery would
			-- empty For You and Explore, which only fill while the catalogue is
			-- loading. Except if Masters started with public music off: then the
			-- catalogue was never loaded, so Discovery is rebuilt first and the
			-- catalogue loaded into it.
			local function applyPublic(on)
				rawset(_G, "MastersPublicOff", if on then nil else true)
				if on and not publicLoaded then
					publicLoaded = true
					if _G.MastersRefreshDiscovery then
						task.spawn(_G.MastersRefreshDiscovery, true)
					end
					task.delay(1, function()
						originalLoad(AudiosLoaded)
					end)
				end
				task.defer(function()
					pcall(tidyDiscovery)
				end)
			end

			-- The Mac's categories as stations and Discovery rows, and their lyrics
			local STATION_BASE = 970000
			local function macStations()
				local list = {}
				for i, category in ipairs(library().categories) do
					table.insert(list, {
						StationId = STATION_BASE + i, Name = category.title,
						Description = category.description or (#category.songs .. (if #category.songs == 1 then " song" else " songs") .. " on your Mac"),
						Cover = category.cover or "", Updated = os.time(), Songs = category.songs,
					})
				end
				return list
			end
			local originalHandle = MastersBackend.Handle
			MastersBackend.Handle = function(name, ...)
				-- (Roblox's stations stay in the list; with public music off the
				-- Discovery tidy-up hides them)
				if name == "GetLocalStations" or name == "GetLocalStationsServer" then
					local handled, base = originalHandle(name, ...)
					local list = macStations()
					if handled and type(base) == "table" then
						for _, station in ipairs(base) do
							table.insert(list, station)
						end
					end
					return true, list
				elseif name == "GetLocalStationByStationId" or name == "GetLocalStationByStationIdServer" then
					local wanted = ...
					for _, station in ipairs(macStations()) do
						if station.StationId == wanted then
							return true, station
						end
					end
				elseif name == "GetConfiguration" or name == "GetConfigurationServer" then
					local handled, config = originalHandle(name, ...)
					config = if handled and type(config) == "table" then config else {}
					config.CustomSections = config.CustomSections or {}
					for i, category in ipairs(library().categories) do
						config.CustomSections["macOS" .. i] = {Name = category.title, Songs = category.songs}
					end
					return true, config
				elseif name == "GetLyricsIndex" then
					local handled, index = originalHandle(name, ...)
					index = if handled and type(index) == "table" then index else {}
					for id, song in pairs(library().songs) do
						if song.lyrics then
							index[tostring(id)] = "macos:" .. id
						end
					end
					return true, index
				elseif name == "GetLyrics" then
					local key = ...
					local id = type(key) == "string" and tonumber(key:match("^macos:(%-?%d+)$"))
					if id then
						return true, (Bridge.lyrics and Bridge.lyrics(id))
					end
				end
				return originalHandle(name, ...)
			end

			-- Settings > Extras > Public music (a copy of the Glow switch)
			local extras = SettingsPage.Scroll.Extras.Container
			local template = extras:FindFirstChild("Glow")
			local publicSwitch = nil
			if template then
				local row = template:Clone()
				row.Name = "PublicMusic"
				for _, label in ipairs(row:GetDescendants()) do
					if label:IsA("TextLabel") and label.Name == "Label" then
						label.Text = "Public music"
					end
				end
				row.LayoutOrder = 50
				row.Parent = extras
				publicSwitch = row:FindFirstChild("Switch", true)
				row.MouseButton1Click:Connect(function()
					if SettingsPageProperties.LoadingSettings or not SettingsPageProperties.Data then
						return
					end
					local data = SettingsPageProperties.Data
					data.Extras = data.Extras or {}
					local on = not publicOn()
					data.Extras.PublicMusic = on
					if publicSwitch then
						Utilities.SwitchToggle(publicSwitch, on)
					end
					SettingsPageProperties.Changed:Fire(data)
					applyPublic(on)
				end)
			end
			local originalLoadSettings = LoadSettings
			LoadSettings = function(...)
				local result = table.pack(originalLoadSettings(...))
				if publicSwitch then
					pcall(Utilities.SwitchToggle, publicSwitch, publicOn())
				end
				return table.unpack(result, 1, result.n)
			end

			-- Listening images (Lyric Studio's picture for behind the lyrics): Now
			-- Playing's background while one of the Mac's songs with one plays and
			-- Settings > Extras > Listening images is on. It sits inside the
			-- Saturation group, so it brightens and dims with the music like
			-- Masters' own background, under the moving grain.
			local tweens = game:GetService("TweenService")
			local listeningArt, listeningShade = nil, nil
			local function listeningLayer()
				if listeningArt and listeningArt.Parent then
					return listeningArt
				end
				local nowPlaying = Interface:FindFirstChild("NowPlaying", true)
				local util = nowPlaying and nowPlaying:FindFirstChild("Util")
				local visual = util and util:FindFirstChild("Visual")
				if not visual then
					return nil
				end
				local holder = visual:FindFirstChild("Saturation") or visual
				listeningArt = Instance.new("ImageLabel")
				listeningArt.Name = "MacListening"
				listeningArt.BackgroundTransparency = 1
				listeningArt.Size = UDim2.fromScale(1, 1)
				listeningArt.ScaleType = Enum.ScaleType.Crop
				listeningArt.ImageTransparency = 1
				listeningArt.ZIndex = if holder == visual then 12 else 1
				listeningArt.Parent = holder
				listeningShade = Instance.new("Frame")
				listeningShade.Name = "MacListeningShade"
				listeningShade.BackgroundColor3 = Color3.new(0, 0, 0)
				listeningShade.BackgroundTransparency = 1
				listeningShade.BorderSizePixel = 0
				listeningShade.Size = UDim2.fromScale(1, 1)
				listeningShade.ZIndex = listeningArt.ZIndex + 1
				listeningShade.Parent = holder
				return listeningArt
			end
			local function paintListening(songId)
				local art = listeningLayer()
				if not art then
					return
				end
				local image = Bridge.listeningFor and Bridge.listeningFor(songId) or nil
				if image then
					art.Image = image
				end
				local fade = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				tweens:Create(art, fade, {ImageTransparency = if image then 0 else 1}):Play()
				-- (none inside Saturation: its brightness already darkens it with the music)
				tweens:Create(listeningShade, fade, {BackgroundTransparency = if image and not (listeningShade.Parent and listeningShade.Parent.Name == "Saturation") then 0.5 else 1}):Play()
			end
			Bridge.repaintListening = function()
				task.spawn(paintListening, Bridge.nowPlayingId)
			end
			local originalNowPlayingBackground = NowPlayingBackground
			NowPlayingBackground = function(imageId, songId, ...)
				Bridge.nowPlayingId = songId
				task.spawn(paintListening, songId)
				return originalNowPlayingBackground(imageId, ...)
			end
			-- Settings > Extras > Listening images (a copy of the Glow switch; the
			-- setting is macOS's, shared with Music's own lyrics)
			local listeningSwitch = nil
			if template then
				local row = template:Clone()
				row.Name = "MacListening"
				for _, label in ipairs(row:GetDescendants()) do
					if label:IsA("TextLabel") and label.Name == "Label" then
						label.Text = "Listening images"
					end
				end
				row.LayoutOrder = 51
				row.Parent = extras
				listeningSwitch = row:FindFirstChild("Switch", true)
				pcall(Utilities.SwitchToggle, listeningSwitch, Bridge.listeningOn == nil or Bridge.listeningOn())
				row.MouseButton1Click:Connect(function()
					if not Bridge.setListening then
						return
					end
					local on = not Bridge.listeningOn()
					Bridge.setListening(on)
					if listeningSwitch then
						Utilities.SwitchToggle(listeningSwitch, on)
					end
				end)
			end
			Bridge.paintListeningSwitch = function()
				if listeningSwitch and Bridge.listeningOn then
					pcall(Utilities.SwitchToggle, listeningSwitch, Bridge.listeningOn())
				end
			end
			local loadSettingsBefore = LoadSettings
			LoadSettings = function(...)
				local result = table.pack(loadSettingsBefore(...))
				Bridge.paintListeningSwitch()
				return table.unpack(result, 1, result.n)
			end

			-- In the Music window: always Full (fullscreen, in the window); its
			-- Close closes the window instead of shrinking to the bar
			local originalSetState = Main.SetState
			Main.SetState = function(state, ...)
				if Bridge.attached and state == "Bar" then
					if Bridge.onClose then
						task.spawn(Bridge.onClose)
					end
					return
				end
				return originalSetState(state, ...)
			end
			local layer = ui:FindFirstChild("Layer")
			local function hideLayer()
				if Bridge.attached and layer then
					layer.Visible = false
				end
			end
			if layer then
				layer:GetPropertyChangedSignal("Visible"):Connect(hideLayer)
			end
			-- Masters is laid out for 800x450, so a bigger window scales it up
			-- (and a smaller one leaves it as it is) instead of stretching the gaps
			local interfaceScale = Interface:FindFirstChildOfClass("UIScale")
			if not interfaceScale then
				interfaceScale = Instance.new("UIScale")
				interfaceScale.Parent = Interface
			end
			local resizeConnection
			local function rescale()
				local holder = Interface.Parent
				local scale = 1
				if Bridge.attached and holder and holder:IsA("GuiObject") then
					local size = holder.AbsoluteSize
					if size.X > 0 and size.Y > 0 then
						scale = math.max(1, math.min(size.X / 800, size.Y / 450))
					end
				end
				Bridge.scale = scale
				interfaceScale.Scale = scale
				if Main.IsFullscreen() then
					Interface.Size = _G.MastersEmbedSize()
				end
			end
			Bridge.attach = function(container)
				Bridge.attached = true
				ui.Enabled = true
				Interface.Parent = container
				hideLayer()
				if resizeConnection then
					resizeConnection:Disconnect()
				end
				resizeConnection = container:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
				rescale()
				originalSetState("Full")
				task.delay(0.6, function()
					if Bridge.attached then
						rescale()
					end
				end)
			end
			Bridge.detach = function()
				Bridge.attached = false
				if resizeConnection then
					resizeConnection:Disconnect()
					resizeConnection = nil
				end
				pcall(function()
					Queue.Pause()
				end)
				Interface.Parent = ui
				rescale()
				ui.Enabled = false
			end
			Bridge.ready = true
			print("[MASTERS] macOS bridge ready")
		end)
		if not ok then
			Bridge.failed = "Masters' macOS bridge failed: " .. tostring(err)
			warn("[MASTERS] " .. Bridge.failed)
		end
	end
end
]==]
end

-- Redownload (System Settings > General): downloads the music, the music
-- library, sounds, clock font and wallpaper again, and deletes and remakes every Liquid Glass
-- image. A downloaded file is only replaced once its new copy has arrived,
-- so a failed download leaves the old one working. Notes, settings, the
-- background choice, the Claude key and your own songs stay. `report(fraction,
-- title, file)` says what it's on; yields.
local function rebuildMacAssets(report)
	local made = {"^glass_", "^glassrim_", "^softglow", "^disc_v", "^edgeglow", "^ripple", "^icon_", "^ytplay"}
	local downloadedMusic = {"loadingsuccess.mp3", "shopmusic.mp3"}
	local doomed = {}
	pcall(function()
		for _, entry in ipairs(macListFolder(MACOS_FOLDER)) do
			for _, pattern in ipairs(made) do
				if not entry.folder and entry.name:match(pattern) then
					table.insert(doomed, entry)
					break
				end
			end
		end
	end)

	-- What to get back, in order: downloads first (the glass clock needs the font)
	local jobs = {}
	for i, name in ipairs(downloadedMusic) do
		table.insert(jobs, {string.format("Downloading music %d/%d", i, #downloadedMusic), name, function()
			getMusicAsset(name, true)
		end})
	end
	-- The music tree from GitHub, every file of it again
	local jobFraction = 0
	table.insert(jobs, {"Downloading the music library", "music", function()
		macMusicLibrary.sync(function(done, total, file)
			if file then
				report(jobFraction, string.format("Downloading the music library %d/%d", done + 1, total), file)
			end
		end, true)
	end})
	local soundNames = {macSounds.startup, macSounds.login, table.unpack(macSounds.optional)}
	for i, name in ipairs(soundNames) do
		table.insert(jobs, {string.format("Downloading sound %d/%d", i, #soundNames), name, function()
			if table.find(macSounds.optional, name) then
				-- (a missing boop only makes banners quiet, a missing Ask sound Ask)
				pcall(macSounds.get, name, true)
			else
				macSounds.get(name, true)
			end
		end})
	end
	table.insert(jobs, {"Downloading font 1/1", "Inter-Bold.ttf", function()
		loadMacClockFont(true)
	end})
	if MACOS_WALLPAPER_URL ~= "" then
		table.insert(jobs, {"Downloading wallpaper 1/1", MACOS_WALLPAPER_URL:match("([^/?]+)[^/]*$") or "wallpaper", function()
			getMacWallpaperAsset(true)
		end})
	end
	-- Every image this session has used: the glow and the traffic lights'
	-- disc first, then each piece of glass
	local images = {}
	for _, path in ipairs({MACOS_FOLDER .. "/softglow.png", MACOS_FOLDER .. "/disc_v3.png"}) do
		for _, item in ipairs(macMadeImages.list) do
			if item.path == path then
				table.insert(images, item)
			end
		end
	end
	for _, item in ipairs(macMadeImages.list) do
		if not table.find(images, item) then
			table.insert(images, item)
		end
	end
	for i, item in ipairs(images) do
		table.insert(jobs, {string.format("Creating image %d/%d", i, #images), item.path:match("([^/]+)$"), item.make})
	end

	-- Deleting the images counts for the first tenth of the bar
	for i, entry in ipairs(doomed) do
		report(0.1 * i / #doomed, string.format("Deleting old images %d/%d", i, #doomed), entry.name)
		pcall(delfile, entry.path)
		if i % 8 == 0 then
			task.wait()
		end
	end
	local failed = 0
	for i, job in ipairs(jobs) do
		jobFraction = 0.1 + 0.9 * (i - 1) / #jobs
		report(jobFraction, job[1], job[2])
		task.wait()
		local ok, err = pcall(job[3])
		if not ok then
			failed += 1
			warn("[coolui] Redownload: " .. job[2] .. " failed: " .. tostring(err))
		end
	end
	report(1, if failed > 0 then string.format("Done, but %d couldn't be downloaded", failed) else "All assets downloaded", "")
	return failed
end

local function createMacDesktop(session)
	local gui, assets = session.gui, session.assets
	local D, C, I = MAC_DESK, MAC_COLORS, MAC_DESKTOP_ICONS
	local desktop = {}
	local alive = true
	local connections = {}
	local pendingAction = nil
	-- Light or Dark (System Settings > Appearance); MAC_COLORS holds its palette
	local appearance = if macSettings.appearance == "dark" then "dark" else "light"
	macUsePalette(appearance)
	local function connect(signal, fn)
		local connection = signal:Connect(fn)
		table.insert(connections, connection)
		return connection
	end
	local function tween(instance, time, props, style, direction)
		local t = TweenService:Create(instance, TweenInfo.new(time, style or Enum.EasingStyle.Quart, direction or Enum.EasingDirection.Out), props)
		t:Play()
		return t
	end
	local function finish(action)
		pendingAction = action
	end

	-- Laid out in points (see MAC_DESK.height) and scaled to the real screen
	local root = macNew("Frame", {Name = "Desktop", BackgroundTransparency = 1, ZIndex = 2, Visible = false, Parent = gui})
	local rootScale = macNew("UIScale", {Parent = root})
	local s = 1 -- screen pixels per point
	local screenW = 0 -- screen width in points (the height is always D.height)
	local layoutCallbacks = {}
	local function relayout()
		local size = gui.AbsoluteSize
		if size.Y < 1 then
			return
		end
		s = size.Y / D.height
		screenW = size.X / s
		rootScale.Scale = s
		root.Size = UDim2.fromOffset(screenW, D.height)
		for _, fn in ipairs(layoutCallbacks) do
			task.spawn(fn)
		end
	end
	local function getScale()
		return s
	end

	-- Over the bright 3D sky, a soft shade keeps the white menu bar readable
	local shade = macNew("Frame", {
		Name = "SceneShade", BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 120), BackgroundTransparency = 1, Parent = root,
	})
	macNew("UIGradient", {
		Rotation = 90, Parent = shade,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.5, 0.82), NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local windowLayer = macNew("Frame", {Name = "Windows", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = root})
	local overlay = macNew("Frame", {Name = "Overlay", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = root})

	local refreshDock, refreshMenuBar, openApp, dockIconCenter, closeMenu, notify, showAlert
	local dock
	-- Full screen: the menu bar and Dock slide away while a full-screen window
	-- is in front (see updateFullscreenChrome, after the Dock)
	local updateFullscreenChrome
	local chromeHidden = {menu = false, dock = false}
	local openMenu = nil -- {panel, catcher, button}

	local dockHeight = D.dockIcon + 2 * D.dockPadding
	local dockWidth = 2 * D.dockPadding + (#MAC_APPS + 1) * D.dockIcon + (#MAC_APPS - 1) * D.dockGap + D.dockSeparator
	local function dockTop()
		return D.height - D.dockBottom - dockHeight
	end
	-- Free area between the menu bar and the Dock, in points
	local function workArea()
		return 10, D.menuHeight + 8, screenW - 20, dockTop() - D.menuHeight - 18
	end
	-- Where an object is on screen, in pixels from the very top. Its
	-- AbsolutePosition is measured from below Roblox's top bar, which this
	-- gui covers (it ignores the inset), as does the mouse location.
	local function screenPos(object)
		return object.AbsolutePosition - gui.AbsolutePosition
	end
	local function pointIn(object, point)
		local p, size = screenPos(object), object.AbsoluteSize
		return point.X >= p.X and point.Y >= p.Y and point.X <= p.X + size.X and point.Y <= p.Y + size.Y
	end

	-- ---------- Windows ----------
	local windows = {} -- open windows, back to front
	local frontWindow = nil
	local zCounter = 10
	local cascade = 0
	local drag = nil -- {win, start, origin} while a title bar is dragged
	local resize = nil -- {win, sx, sy, start, position, size, min} while an edge is dragged
	local nextWindowGeometry = nil -- {x, y, w, h}: where the next window opens (reopening)
	local lastOpenedWindow = nil

	local function windowsOf(appId)
		local list = {}
		for _, win in ipairs(windows) do
			if win.app == appId then
				table.insert(list, win)
			end
		end
		return list
	end

	local function topVisibleWindow()
		for i = #windows, 1, -1 do
			if not windows[i].minimized then
				return windows[i]
			end
		end
		return nil
	end

	local function setWindowActive(win, active)
		win.active = active
		win.shadow.ImageTransparency = if active then 0.5 else 0.72
		win.paintLights()
	end

	local function focusWindow(win)
		if win.closed then
			return
		end
		if frontWindow and frontWindow ~= win and not frontWindow.closed then
			setWindowActive(frontWindow, false)
		end
		local i = table.find(windows, win)
		if i then
			table.remove(windows, i)
		end
		table.insert(windows, win)
		zCounter += 1
		win.frame.ZIndex = zCounter
		-- Mid-animation the window rides in a CanvasGroup, which has to come forward too
		local group = win.frame.Parent
		if group and group:IsA("CanvasGroup") then
			group.ZIndex = zCounter
		end
		frontWindow = win
		setWindowActive(win, true)
		refreshMenuBar()
		if updateFullscreenChrome then
			updateFullscreenChrome()
		end
	end

	-- Fades, scales and moves a window as one piece by riding it in a
	-- CanvasGroup; it goes back to a plain frame afterwards so text stays sharp.
	-- `from`/`to`: {scale, transparency, center (points)}; center defaults to
	-- the window's own.
	local function animateWindow(win, info, from, to)
		local frame = win.frame
		local pad = D.shadowBlur + 24
		local size = Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset)
		-- Already animating (closed or minimized while it was still opening):
		-- carry on from where that animation is, toward the same home spot
		local current = frame.Parent
		if current and current:IsA("CanvasGroup") and win.home then
			local currentScale = current:FindFirstChildOfClass("UIScale")
			from = {
				scale = from.scale or (currentScale and currentScale.Scale),
				transparency = from.transparency or current.GroupTransparency,
				center = from.center or Vector2.new(current.Position.X.Offset, current.Position.Y.Offset),
			}
		else
			win.home = Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset) + size / 2
		end
		local home = win.home
		local start = from.center or home
		local group = macNew("CanvasGroup", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size.X + 2 * pad, size.Y + 2 * pad), Position = UDim2.fromOffset(start.X, start.Y),
			GroupTransparency = from.transparency or 0, ZIndex = frame.ZIndex, Parent = windowLayer,
		})
		local scale = macNew("UIScale", {Scale = from.scale or 1, Parent = group})
		frame.Position = UDim2.fromOffset(pad, pad)
		frame.Parent = group
		frame.Visible = true
		TweenService:Create(scale, info, {Scale = to.scale or 1}):Play()
		local target = to.center or home
		local motion = TweenService:Create(group, info, {GroupTransparency = to.transparency or 0, Position = UDim2.fromOffset(target.X, target.Y)})
		motion:Play()
		motion.Completed:Wait()
		if frame.Parent == group then
			frame.Parent = windowLayer
			frame.Position = UDim2.fromOffset(home.X - size.X / 2, home.Y - size.Y / 2)
			win.home = nil
		end
		group:Destroy()
	end

	-- spec: {app, title, width, height, build(win), background?, dark?,
	-- sidebarWidth?, titleLeft?, fixedSize?, onClose?, menuName?,
	-- minWidth?, minHeight?}
	local function openWindow(spec)
		local win = {app = spec.app, minimized = false, zoomed = false, closed = false, active = false, cleanup = {}}
		local ax, ay, aw, ah = workArea()
		local width, height = math.min(spec.width, aw), math.min(spec.height, ah)
		local x = math.floor(ax + (aw - width) / 2 + cascade * 24)
		local y = math.floor(ay + math.max(0, (ah - height) / 2 - 30) + cascade * 24)
		cascade = (cascade + 1) % 5
		-- Reopening after Restart / Shut Down: where the window was
		local geometry = nextWindowGeometry
		nextWindowGeometry = nil
		if geometry then
			width = if spec.fixedSize then width else math.clamp(geometry.w, spec.minWidth or 200, aw)
			height = if spec.fixedSize then height else math.clamp(geometry.h, spec.minHeight or 150, ah)
			x = math.clamp(geometry.x, ax, ax + aw - width)
			y = math.clamp(geometry.y, ay, ay + ah - height)
		end
		lastOpenedWindow = win

		local frame = macNew("Frame", {
			Name = spec.title, BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, height), Parent = windowLayer,
		})
		-- Soft drop shadow: the glow image as a 9-slice
		local blur = D.shadowBlur
		local shadow = macNew("ImageLabel", {
			Name = "Shadow", BackgroundTransparency = 1, Image = assets.glow or "", ImageColor3 = Color3.new(0, 0, 0),
			ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(63, 63, 65, 65), SliceScale = blur / 63,
			Position = UDim2.fromOffset(12 - blur, 26 - blur), Size = UDim2.new(1, 2 * blur - 24, 1, 2 * blur - 24),
			ImageTransparency = 0.5, Parent = frame,
		})
		-- The body is a button so clicks on empty parts of the window don't fall through
		local body = macButton(frame, {
			Name = "Body", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0,
			BackgroundColor3 = spec.background or C.window, ZIndex = 2,
		})
		local bodyCorner = macCorner(body, D.windowRadius)
		local bodyStroke = macStroke(body, if spec.dark then Color3.new(0, 0, 0) else C.line, if spec.dark then 0.4 else 0.86, 1)
		win.frame, win.body, win.shadow = frame, body, shadow

		-- Title bar: drag to move, double-click to zoom
		local handle = macButton(body, {Name = "TitleBar", Size = UDim2.new(1, 0, 0, D.titleBar), ZIndex = 1})
		local lastTitleClick = 0
		handle.MouseButton1Down:Connect(function()
			focusWindow(win)
			local now = os.clock()
			if now - lastTitleClick < 0.35 and not spec.fixedSize then
				lastTitleClick = 0
				win.zoom()
				return
			end
			lastTitleClick = now
			drag = {win = win, start = UserInputService:GetMouseLocation(), origin = Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset)}
		end)

		local titleLabel = macLabel(body, spec.title, 14, Enum.FontWeight.SemiBold,
			if spec.dark then Color3.fromRGB(205, 205, 210) else C.ink, {ZIndex = 3, TextTruncate = Enum.TextTruncate.AtEnd})
		if spec.titleLeft then
			titleLabel.Position = UDim2.fromOffset(spec.titleLeft, 0)
			titleLabel.Size = UDim2.new(1, -spec.titleLeft - 16, 0, D.titleBar)
		else
			titleLabel.Position = UDim2.fromOffset(84, 0)
			titleLabel.Size = UDim2.new(1, -168, 0, D.titleBar)
			titleLabel.TextXAlignment = Enum.TextXAlignment.Center
		end
		-- The Window menu lists windows by title (`menuName` for untitled ones)
		win.title = if spec.title ~= "" then spec.title else spec.menuName or MAC_APP_NAMES[spec.app] or spec.app
		function win.setTitle(text)
			titleLabel.Text = text
			win.title = text
		end

		-- Traffic lights: close, minimize, zoom (symbols show on hover). Each is
		-- a disc image, so pulling on it can stretch it into a true oval.
		local lightsFrame = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 19), Size = UDim2.fromOffset(54, 14), ZIndex = 6, Parent = body})
		local lightDefs = {
			{Color3.fromRGB(255, 95, 87), "close", Color3.fromRGB(100, 8, 6), true},
			{Color3.fromRGB(254, 188, 46), "minimize", Color3.fromRGB(122, 66, 0), true},
			{Color3.fromRGB(40, 200, 64), "zoom", Color3.fromRGB(0, 88, 12), not spec.fixedSize},
		}
		local discImage = getMacDiscAsset()
		local lights = {}
		local hoveringLights = false
		for i, def in ipairs(lightDefs) do
			local home = UDim2.fromOffset((i - 1) * 20 + 7, 7)
			local light = macButton(lightsFrame, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = home, Size = UDim2.fromOffset(14, 14), ZIndex = 6,
			})
			-- Soft glow in the button's color while it's held
			local glow = macNew("ImageLabel", {
				BackgroundTransparency = 1, Image = assets.glow or "", ImageColor3 = def[1], ImageTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(2.6, 2.6),
				ZIndex = 5, Parent = light,
			})
			-- (the image is a bit bigger than the button: the disc has a clear margin)
			local disc = macNew("ImageLabel", {
				BackgroundTransparency = 1, Image = discImage, ImageColor3 = def[1], AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1 / MAC_DISC_FILL, 1 / MAC_DISC_FILL),
				ZIndex = 6, Parent = light,
			})
			-- The symbol, drawn as bars so it's crisp and bold (it stays upright
			-- and doesn't stretch with the button)
			local glyph = macNew("Frame", {
				BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(14, 14), Visible = false, ZIndex = 7, Parent = light,
			})
			local function bar(rotation, length, thickness)
				local piece = macNew("Frame", {
					BackgroundColor3 = def[3], BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(length, thickness or 1.8), Rotation = rotation,
					ZIndex = 8, Parent = glyph,
				})
				macCorner(piece, UDim.new(1, 0))
			end
			if def[2] == "close" then
				-- (diagonal bars draw thinner, so these are a bit thicker)
				bar(45, 8, 2.2)
				bar(-45, 8, 2.2)
			elseif def[2] == "minimize" then
				bar(0, 8)
			else
				bar(0, 8)
				bar(90, 8)
			end
			local entry = {button = light, disc = disc, glyph = glyph, color = def[1], enabled = def[4], stretched = false, held = false}
			lights[i] = entry

			-- Stretchy, like Liquid Glass: pressed, the button swells a little
			-- and glows; dragged, it pulls into an oval toward the pointer (a
			-- few points at most, giving less the further you pull); let go, it
			-- springs back. A real drag doesn't count as a click.
			local quick = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			light.MouseButton1Down:Connect(function()
				local start = UserInputService:GetMouseLocation()
				entry.stretched = false
				entry.held = true
				win.paintLights()
				-- Over its neighbours while it's held
				light.ZIndex = 8
				TweenService:Create(light, quick, {Size = UDim2.fromOffset(16, 16)}):Play()
				TweenService:Create(glow, quick, {ImageTransparency = 0.45}):Play()
				local moved, ended
				moved = UserInputService.InputChanged:Connect(function(input)
					if input.UserInputType ~= Enum.UserInputType.MouseMovement then
						return
					end
					local delta = (UserInputService:GetMouseLocation() - start) / s
					local distance = delta.Magnitude
					if distance > 5 then
						entry.stretched = true
					end
					if distance < 0.5 then
						return
					end
					local direction = delta.Unit
					local stretch = 8 * (1 - math.exp(-distance / 26))
					light.Rotation = math.deg(math.atan2(direction.Y, direction.X))
					glyph.Rotation = -light.Rotation
					light.Size = UDim2.fromOffset(16 + stretch, 16 - stretch * 0.3)
					light.Position = home + UDim2.fromOffset(direction.X * stretch * 0.4, direction.Y * stretch * 0.4)
				end)
				ended = UserInputService.InputEnded:Connect(function(input)
					if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
						return
					end
					moved:Disconnect()
					ended:Disconnect()
					entry.held = false
					win.paintLights()
					TweenService:Create(glow, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {ImageTransparency = 1}):Play()
					local spring = TweenService:Create(light, TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
						Size = UDim2.fromOffset(14, 14), Position = home,
					})
					spring:Play()
					spring.Completed:Once(function(state)
						if state == Enum.PlaybackState.Completed then
							light.Rotation = 0
							glyph.Rotation = 0
							light.ZIndex = 6
						end
					end)
					-- (`stretched` stays set for the click that may follow; the next press clears it)
				end)
			end)
		end
		-- Unlit buttons are grey: light on light windows, dark on dark ones.
		-- The symbols show while the pointer is over the buttons or one is held.
		function win.paintLights()
			local unlit = if spec.dark then Color3.fromRGB(74, 74, 80) else C.unlit
			local anyHeld = false
			for _, light in ipairs(lights) do
				anyHeld = anyHeld or light.held
			end
			for _, light in ipairs(lights) do
				local lit = light.enabled and (win.active or hoveringLights or anyHeld)
				light.disc.ImageColor3 = if lit then light.color else unlit
				light.glyph.Visible = light.enabled and (hoveringLights or anyHeld)
			end
		end
		lightsFrame.MouseEnter:Connect(function()
			hoveringLights = true
			win.paintLights()
		end)
		lightsFrame.MouseLeave:Connect(function()
			hoveringLights = false
			win.paintLights()
		end)
		lights[1].button.MouseButton1Click:Connect(function()
			if not lights[1].stretched then
				win.close()
			end
		end)
		lights[2].button.MouseButton1Click:Connect(function()
			if not lights[2].stretched then
				win.minimize()
			end
		end)
		lights[3].button.MouseButton1Click:Connect(function()
			if lights[3].enabled and not lights[3].stretched then
				win.zoom()
			end
		end)

		-- Content sits under the title bar; a sidebar (Tahoe: a rounded panel
		-- floating inside the window) takes the left side from the top
		-- Both clip, so a window stretched small cuts its contents off at its
		-- edges instead of spilling them out
		win.content = macNew("Frame", {
			Name = "Content", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, D.titleBar),
			Size = UDim2.new(1, 0, 1, -D.titleBar), ZIndex = 2, ClipsDescendants = true, Parent = body,
		})
		if spec.sidebarWidth then
			win.sidebar = macNew("Frame", {
				Name = "Sidebar", BackgroundColor3 = C.sidebar, BorderSizePixel = 0, Position = UDim2.fromOffset(8, 8),
				Size = UDim2.new(0, spec.sidebarWidth, 1, -16), ZIndex = 2, ClipsDescendants = true, Parent = body,
			})
			macCorner(win.sidebar, D.windowRadius - 6)
			win.content.Position = UDim2.fromOffset(spec.sidebarWidth + 16, D.titleBar)
			win.content.Size = UDim2.new(1, -(spec.sidebarWidth + 16), 1, -D.titleBar)
		end

		local function forget()
			if drag and drag.win == win then
				drag = nil
			end
			if resize and resize.win == win then
				resize = nil
				UserInputService.MouseIcon = ""
			end
			local i = table.find(windows, win)
			if i then
				table.remove(windows, i)
			end
		end

		function win.close(instant)
			if win.closed then
				return
			end
			win.closed = true
			for _, item in ipairs(win.cleanup) do
				if typeof(item) == "RBXScriptConnection" then
					item:Disconnect()
				else
					pcall(item)
				end
			end
			if spec.onClose then
				task.spawn(spec.onClose)
			end
			forget()
			if frontWindow == win then
				frontWindow = nil
				local nextWindow = topVisibleWindow()
				if nextWindow then
					focusWindow(nextWindow)
				end
			end
			refreshDock()
			refreshMenuBar()
			if updateFullscreenChrome then
				updateFullscreenChrome()
			end
			if instant or win.minimized or not root.Visible then
				frame:Destroy()
				return
			end
			task.spawn(function()
				animateWindow(win, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {}, {scale = 0.92, transparency = 1})
				frame:Destroy()
			end)
		end

		function win.minimize()
			if win.minimized or win.closed then
				return
			end
			win.minimized = true
			if drag and drag.win == win then
				drag = nil
			end
			if resize and resize.win == win then
				resize = nil
				UserInputService.MouseIcon = ""
			end
			if frontWindow == win then
				frontWindow = nil
				setWindowActive(win, false)
				local nextWindow = topVisibleWindow()
				if nextWindow then
					focusWindow(nextWindow)
				else
					refreshMenuBar()
				end
			end
			refreshDock()
			if updateFullscreenChrome then
				updateFullscreenChrome()
			end
			local target = dockIconCenter(win.app)
			task.spawn(function()
				animateWindow(win, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {}, {scale = 0.08, transparency = 1, center = target})
				if win.minimized and not win.closed then
					frame.Visible = false
				end
			end)
		end

		function win.restore()
			if not win.minimized or win.closed then
				return
			end
			win.minimized = false
			focusWindow(win)
			refreshDock()
			task.spawn(animateWindow, win, TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {scale = 0.08, transparency = 1, center = dockIconCenter(win.app)}, {})
		end

		function win.zoom()
			if win.closed or spec.fixedSize then
				return
			end
			if win.zoomed then
				win.zoomed = false
				tween(frame, 0.3, {Position = win.normalPosition, Size = win.normalSize})
			else
				win.zoomed = true
				win.normalPosition, win.normalSize = frame.Position, frame.Size
				local zx, zy, zw, zh = workArea()
				tween(frame, 0.3, {Position = UDim2.fromOffset(zx, zy), Size = UDim2.fromOffset(zw, zh)})
			end
		end

		-- Full screen (for apps that offer it, like YouTube's player): the window
		-- covers the whole screen with no title bar, corners or shadow. It stays
		-- an ordinary window, so others still open and come in front of it; the
		-- menu bar and Dock make way while it's the front window.
		local beforeFullscreen = nil
		function win.setFullscreen(on)
			on = on == true
			if win.closed or on == (win.fullscreen == true) then
				return
			end
			win.fullscreen = on
			if drag and drag.win == win then
				drag = nil
			end
			if resize and resize.win == win then
				resize = nil
				UserInputService.MouseIcon = ""
			end
			if on then
				beforeFullscreen = {
					position = frame.Position, size = frame.Size, radius = bodyCorner.CornerRadius, stroke = bodyStroke.Transparency,
					contentPosition = win.content.Position, contentSize = win.content.Size,
				}
				tween(frame, 0.3, {Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(screenW, D.height)})
				tween(bodyCorner, 0.3, {CornerRadius = UDim.new(0, 0)})
				bodyStroke.Transparency = 1
				win.content.Position = UDim2.fromOffset(0, 0)
				win.content.Size = UDim2.fromScale(1, 1)
			else
				local saved = beforeFullscreen or {}
				beforeFullscreen = nil
				tween(frame, 0.3, {Position = saved.position or frame.Position, Size = saved.size or frame.Size})
				tween(bodyCorner, 0.3, {CornerRadius = saved.radius or UDim.new(0, D.windowRadius)})
				bodyStroke.Transparency = saved.stroke or bodyStroke.Transparency
				win.content.Position = saved.contentPosition or win.content.Position
				win.content.Size = saved.contentSize or win.content.Size
			end
			shadow.Visible = not on
			handle.Visible = not on
			titleLabel.Visible = not on
			lightsFrame.Visible = not on
			if win.sidebar then
				win.sidebar.Visible = not on
			end
			for _, child in ipairs(frame:GetChildren()) do
				if child.Name == "Resize" then
					child.Visible = not on
				end
			end
			if win.onFullscreen then
				task.spawn(win.onFullscreen, on)
			end
			if updateFullscreenChrome then
				updateFullscreenChrome()
			end
		end

		-- Whether the pointer is on this window, with no other window, the menu
		-- bar, a menu or the Dock in front of it there
		function win.pointerOver()
			if win.closed or win.minimized or not root.Visible or openMenu then
				return false
			end
			local point = UserInputService:GetMouseLocation()
			if point.X < 0 or point.Y < 0 then
				return false
			end
			if (point.Y <= D.menuHeight * s and not chromeHidden.menu) or (dock and not chromeHidden.dock and pointIn(dock, point)) then
				return false
			end
			for i = #windows, 1, -1 do
				local other = windows[i]
				if not other.minimized and not other.closed and other.frame.Parent == windowLayer and pointIn(other.body, point) then
					return other == win
				end
			end
			return false
		end

		-- Stretching: drag an edge or a corner. The zones straddle the window's
		-- outline (half of each is outside, over the shadow); the top one is
		-- thin so the title bar still drags the window.
		if not spec.fixedSize then
			local minSize = Vector2.new(spec.minWidth or math.min(spec.width, 360), spec.minHeight or math.min(spec.height, 240))
			local edge, corner = 8, 16
			local zones = {
				-- {x direction, y direction, position, size, cursor}
				{-1, 0, UDim2.new(0, -edge / 2, 0, corner / 2), UDim2.new(0, edge, 1, -corner), "SizeEW"},
				{1, 0, UDim2.new(1, -edge / 2, 0, corner / 2), UDim2.new(0, edge, 1, -corner), "SizeEW"},
				{0, -1, UDim2.new(0, corner / 2, 0, -edge / 2), UDim2.new(1, -corner, 0, edge / 2 + 2), "SizeNS"},
				{0, 1, UDim2.new(0, corner / 2, 1, -edge / 2), UDim2.new(1, -corner, 0, edge), "SizeNS"},
				{-1, -1, UDim2.fromOffset(-edge / 2, -edge / 2), UDim2.fromOffset(corner, corner), "SizeNWSE"},
				{1, -1, UDim2.new(1, edge / 2 - corner, 0, -edge / 2), UDim2.fromOffset(corner, corner), "SizeNESW"},
				{-1, 1, UDim2.new(0, -edge / 2, 1, edge / 2 - corner), UDim2.fromOffset(corner, corner), "SizeNESW"},
				{1, 1, UDim2.new(1, edge / 2 - corner, 1, edge / 2 - corner), UDim2.fromOffset(corner, corner), "SizeNWSE"},
			}
			for _, zone in ipairs(zones) do
				local button = macButton(frame, {Name = "Resize", Position = zone[3], Size = zone[4], ZIndex = 10})
				local cursor = "rbxasset://SystemCursors/" .. zone[5]
				button.MouseEnter:Connect(function()
					if not resize and not drag then
						UserInputService.MouseIcon = cursor
					end
				end)
				button.MouseLeave:Connect(function()
					if not resize then
						UserInputService.MouseIcon = ""
					end
				end)
				button.MouseButton1Down:Connect(function()
					if win.minimized or win.closed or frame.Parent ~= windowLayer then
						return
					end
					focusWindow(win)
					win.zoomed = false
					resize = {
						win = win, sx = zone[1], sy = zone[2], min = minSize,
						start = UserInputService:GetMouseLocation(),
						position = Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset),
						size = Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset),
					}
					UserInputService.MouseIcon = cursor
				end)
			end
		end

		table.insert(windows, win)
		focusWindow(win)
		local ok, err = pcall(spec.build, win)
		if not ok then
			warn("[coolui] " .. tostring(spec.title) .. " failed to open: " .. tostring(err))
			macLabel(win.content, "Something went wrong opening this window.", 14, Enum.FontWeight.Medium, C.inkSoft, {
				Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
			})
		end
		refreshDock()
		task.spawn(animateWindow, win, TweenInfo.new(0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {scale = 0.94, transparency = 1}, {})
		return win
	end

	-- Dragging windows by the title bar, and stretching them by an edge
	connect(UserInputService.InputChanged, function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		if resize then
			local r = resize
			local win = r.win
			if win.closed or win.minimized or win.frame.Parent ~= windowLayer then
				return
			end
			local delta = (UserInputService:GetMouseLocation() - r.start) / s
			local x, y, w, h = r.position.X, r.position.Y, r.size.X, r.size.Y
			if r.sx > 0 then
				w = math.clamp(r.size.X + delta.X, r.min.X, math.max(r.min.X, screenW - x))
			elseif r.sx < 0 then
				-- The right edge stays put; the left one stops at the screen's edge
				w = math.clamp(r.size.X - delta.X, r.min.X, math.max(r.min.X, r.position.X + r.size.X))
				x = r.position.X + r.size.X - w
			end
			if r.sy > 0 then
				h = math.clamp(r.size.Y + delta.Y, r.min.Y, math.max(r.min.Y, D.height - y))
			elseif r.sy < 0 then
				-- The top stops at the menu bar
				h = math.clamp(r.size.Y - delta.Y, r.min.Y, math.max(r.min.Y, r.position.Y + r.size.Y - D.menuHeight))
				y = r.position.Y + r.size.Y - h
			end
			win.frame.Position = UDim2.fromOffset(x, y)
			win.frame.Size = UDim2.fromOffset(w, h)
			return
		end
		if not drag then
			return
		end
		local win = drag.win
		if win.closed or win.minimized or win.frame.Parent ~= windowLayer then
			return
		end
		local delta = (UserInputService:GetMouseLocation() - drag.start) / s
		local x = math.clamp(drag.origin.X + delta.X, 80 - win.frame.Size.X.Offset, screenW - 80)
		local y = math.clamp(drag.origin.Y + delta.Y, D.menuHeight, D.height - 60)
		win.frame.Position = UDim2.fromOffset(x, y)
	end)
	connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			drag = nil
			if resize then
				resize = nil
				UserInputService.MouseIcon = ""
			end
		end
	end)
	-- Clicking anywhere on a window brings it to the front
	connect(UserInputService.InputBegan, function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 or not root.Visible then
			return
		end
		local point = UserInputService:GetMouseLocation()
		if openMenu or (point.Y <= D.menuHeight * s and not chromeHidden.menu) or (pointIn(dock, point) and not chromeHidden.dock) then
			return
		end
		for i = #windows, 1, -1 do
			local win = windows[i]
			if not win.minimized and win.frame.Parent == windowLayer and pointIn(win.body, point) then
				if win ~= frontWindow then
					focusWindow(win)
				end
				return
			end
		end
	end)

	-- ---------- Menu bar ----------
	local white = Color3.new(1, 1, 1)
	local menuBar = macNew("Frame", {Name = "MenuBar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, D.menuHeight), ZIndex = 4, Parent = root})
	local menuLeft = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.7, 0, 1, 0), Parent = menuBar})
	macNew("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2), Parent = menuLeft,
	})
	-- Roblox's own buttons sit in the top-left corner (unless System Settings
	-- > Roblox hides them), so the Apple menu starts just to the right of them
	local robloxGui = game:GetService("GuiService")
	local function layoutMenuLeft()
		local inset = robloxGui.TopbarInset
		menuLeft.Position = UDim2.fromOffset(if inset.Min.X > 0 and not macTopBar.hidden then inset.Min.X / s + 8 else 10, 0)
	end
	table.insert(layoutCallbacks, layoutMenuLeft)
	connect(robloxGui:GetPropertyChangedSignal("TopbarInset"), layoutMenuLeft)

	function closeMenu()
		if not openMenu then
			return
		end
		openMenu.panel:Destroy()
		openMenu.catcher:Destroy()
		if openMenu.anchor then
			openMenu.anchor:Destroy()
		end
		if openMenu.button.Parent then
			openMenu.button.BackgroundTransparency = 1
		end
		openMenu = nil
	end

	-- Opens an empty dropdown under a menu bar item. Returns the frame its
	-- rows go in (they stack top to bottom) and the dropdown itself.
	local function openPanel(button, width, radius)
		closeMenu()
		local catcher = macButton(overlay, {Size = UDim2.fromScale(1, 1), ZIndex = 1})
		catcher.MouseButton1Down:Connect(closeMenu)
		local x = math.max(6, math.min(button.AbsolutePosition.X / s - 4, screenW - width - 6))
		local panel = macNew("Frame", {
			BackgroundColor3 = C.menu, BackgroundTransparency = 0.04, BorderSizePixel = 0,
			Position = UDim2.fromOffset(x, D.menuHeight + 3), Size = UDim2.fromOffset(width, 0),
			AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 2, Active = true, Parent = overlay,
		})
		macCorner(panel, radius or 11)
		macStroke(panel, C.line, 0.86, 1)
		local rows = macNew("Frame", {
			Name = "Rows", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 3, Parent = panel,
		})
		macNew("UIPadding", {
			PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 5),
			PaddingRight = UDim.new(0, 5), Parent = rows,
		})
		macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = rows})
		button.BackgroundTransparency = 0.72
		openMenu = {panel = panel, catcher = catcher, button = button}
		return rows, panel
	end

	-- Colors for a dropdown's contents: dark on the frosted menus, white on
	-- the clear glass ones (like the menu bar)
	local MENU_STYLE = {ink = C.ink, soft = C.inkSoft, softFade = 0, line = C.line, lineFade = 0.88}
	local CLEAR_STYLE = {ink = white, soft = white, softFade = 0.3, line = white, lineFade = 0.7}
	-- Dark text on light glass, whatever the appearance (a shade off the
	-- palette's ink, so switching appearance leaves it alone)
	local DARK_TEXT_STYLE = {ink = Color3.fromRGB(28, 28, 30), soft = Color3.fromRGB(110, 110, 116), softFade = 0, line = Color3.new(0, 0, 0), lineFade = 0.88}

	local function menuSeparator(parent, order, style)
		style = style or MENU_STYLE
		local separator = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 11), LayoutOrder = order, Parent = parent})
		macNew("Frame", {
			BackgroundColor3 = style.line, BackgroundTransparency = style.lineFade, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -18, 0, 1), Parent = separator,
		})
	end

	-- item: {text, action (nil = greyed out), checked = bool}. `textLeft`
	-- leaves room for the check mark (status menus have none).
	local function menuItem(parent, item, order, textLeft, style)
		textLeft = textLeft or 26
		style = style or MENU_STYLE
		local action = item[2]
		local row = macButton(parent, {Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order, BackgroundColor3 = C.accent, ZIndex = 3})
		macCorner(row, 6)
		local text = macLabel(row, item[1], 14, Enum.FontWeight.Regular, style.ink, {
			Position = UDim2.fromOffset(textLeft, 0), Size = UDim2.new(1, -textLeft - 6, 1, 0), ZIndex = 4,
			TextTransparency = if action then 0 else 0.6, TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local check = nil
		if item.checked then
			check = macImage(row, I.check, 14, style.ink, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 7, 0.5, 0), ZIndex = 4})
		end
		if action then
			row.MouseEnter:Connect(function()
				row.BackgroundTransparency = 0
				text.TextColor3 = white
				if check then
					check.ImageColor3 = white
				end
			end)
			row.MouseLeave:Connect(function()
				row.BackgroundTransparency = 1
				text.TextColor3 = style.ink
				if check then
					check.ImageColor3 = style.ink
				end
			end)
			row.MouseButton1Click:Connect(function()
				closeMenu()
				task.spawn(action)
			end)
		end
	end

	-- items: list of {text, action (nil = greyed out), checked = bool} or "-"
	local function showMenu(button, items)
		local panel = openPanel(button, 260)
		for i, item in ipairs(items) do
			if item == "-" then
				menuSeparator(panel, i)
			else
				menuItem(panel, item, i)
			end
		end
	end

	-- A right-click menu at the pointer, with items like showMenu's (not for
	-- the anti-AFK's virtual right click: that comes while you're away)
	local function showContextMenu(items)
		if macAntiAfk.justClicked() then
			return
		end
		local mouse = UserInputService:GetMouseLocation() / s
		local anchor = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1), Position = UDim2.fromOffset(mouse.X, mouse.Y), Parent = overlay})
		local rows, panel = openPanel(anchor, 230)
		anchor.BackgroundTransparency = 1
		openMenu.anchor = anchor
		panel.Position = UDim2.fromOffset(math.clamp(mouse.X, 6, math.max(6, screenW - 236)), math.max(D.menuHeight + 3, mouse.Y + 2))
		for i, item in ipairs(items) do
			if item == "-" then
				menuSeparator(rows, i)
			else
				menuItem(rows, item, i, 14)
			end
		end
		-- (opens upward when it would run off the bottom)
		task.defer(function()
			if panel.Parent then
				local height = panel.AbsoluteSize.Y / s
				if panel.Position.Y.Offset + height > D.height - 6 then
					panel.Position = UDim2.fromOffset(panel.Position.X.Offset, math.max(D.menuHeight + 3, mouse.Y - height - 2))
				end
			end
		end)
	end

	-- Renaming in place: a text box over `label` with the name in it (the
	-- part before the extension selected). Enter or clicking away renames;
	-- done(newPath or nil) runs after.
	local renaming = nil
	local function beginRename(label, path, done)
		if renaming then
			renaming:ReleaseFocus()
		end
		local name = macFiles.name(path)
		local box = macNew("TextBox", {
			BackgroundColor3 = C.surface, BorderSizePixel = 0, ClearTextOnFocus = false, Text = name, TextColor3 = C.ink,
			FontFace = label.FontFace, TextSize = label.TextSize, TextXAlignment = label.TextXAlignment, TextWrapped = label.TextWrapped,
			AnchorPoint = label.AnchorPoint, Position = label.Position, Size = label.Size, ZIndex = label.ZIndex + 3, Parent = label.Parent,
		})
		macCorner(box, 4)
		macStroke(box, C.accent, 0, 2)
		renaming = box
		label.Visible = false
		box:CaptureFocus()
		local stem = if macFiles.isFile(path) then (name:match("^(.+)%.[^.]+$") or name) else name
		box.SelectionStart = 1
		box.CursorPosition = #stem + 1
		box.FocusLost:Connect(function()
			if renaming == box then
				renaming = nil
			end
			local text = box.Text
			box:Destroy()
			label.Visible = true
			if text == name or not text:match("%S") then
				if done then
					done(nil)
				end
				return
			end
			local renamed, problem = macFiles.rename(path, text)
			if not renamed then
				notify({app = "finder", title = "Couldn't rename “" .. name .. "”", text = problem})
			end
			if done then
				done(renamed)
			end
		end)
	end

	-- Opens a file in the app for it (a folder in a new Finder window)
	local function openItem(path, folder)
		if folder then
			openApp("finder", {path = path, newWindow = true})
			return
		end
		local ext = macExtension(path)
		if MAC_IMAGE_EXTENSIONS[ext] then
			openApp("preview", {path = path, newWindow = true})
		elseif MAC_AUDIO_EXTENSIONS[ext] then
			openApp("music", {path = path})
		elseif MAC_TEXT_EXTENSIONS[ext] then
			openApp("notes", {path = path, newWindow = true})
		else
			notify({app = "finder", title = "There's no app to open “" .. macFiles.name(path) .. "”", text = "macOS opens text files, pictures and songs."})
		end
	end

	-- Empty Trash, after asking
	local function confirmEmptyTrash()
		local count = macFiles.trashCount()
		if count == 0 then
			return
		end
		local confirmed = showAlert({
			title = "Are you sure you want to permanently erase the items in the Trash?",
			message = "You can't undo this action. " .. count .. (if count == 1 then " item" else " items") .. " will be deleted.",
			confirm = "Empty Trash",
		})
		if confirmed then
			macFiles.deleteForGood()
		end
		return confirmed
	end

	-- Moves to the Trash, with a note if it can't
	local function trashItem(path)
		local moved, problem = macFiles.trash(path)
		if not moved then
			notify({app = "finder", title = "Couldn't move “" .. macFiles.name(path) .. "” to the Trash", text = problem})
		end
		return moved
	end

	local menuTitles = {}
	local function menuTitle(text, weight, order, items, icon)
		local button = macButton(menuLeft, {
			Size = UDim2.fromOffset(if icon then 38 else 0, 24), AutomaticSize = if icon then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
			BackgroundColor3 = white, LayoutOrder = order, FontFace = macFont(weight), TextSize = 14,
			TextColor3 = white, Text = text,
		})
		macCorner(button, 6)
		if icon then
			macImage(button, icon, 17, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48)})
		else
			macNew("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = button})
		end
		button.MouseButton1Down:Connect(function()
			if openMenu and openMenu.button == button then
				closeMenu()
			else
				showMenu(button, items())
			end
		end)
		-- Like macOS: with a menu open, moving across the titles opens the others
		button.MouseEnter:Connect(function()
			if openMenu and openMenu.button ~= button then
				showMenu(button, items())
			end
		end)
		return button
	end

	local function frontAction(method)
		local win = frontWindow
		if not win then
			return nil
		end
		return function()
			if not win.closed then
				win[method]()
			end
		end
	end

	-- ---------- Alerts ----------
	-- A macOS alert in the middle of the screen, over everything. spec:
	-- {title, message, confirm (button text), checkbox = {text, value}?,
	-- countdown? (seconds)}. With a countdown, `message` is a function of the
	-- seconds left, and the alert confirms itself when it runs out. Return
	-- confirms and Escape cancels. Yields; returns confirmed, checked.
	-- For a permission prompt (like macOS's “"App" would like to…”):
	-- icon = function(parent) making the icon (LayoutOrder 1) instead of the
	-- Apple logo, cancel = "Don't Allow", code = what will run (shown in a
	-- Terminal-style box), note = small print under it, width,
	-- noReturn = true so Return can't approve it by accident, and
	-- holdSeconds = 5 so the confirm button only works after counting down.
	local alertOpen = false
	local currentAlert = nil -- {title, answer(yes)} while one is up (for the dev hooks)
	function showAlert(spec)
		if alertOpen then
			return false, false
		end
		alertOpen = true
		closeMenu()
		local checked = spec.checkbox ~= nil and spec.checkbox.value == true
		local result = nil
		local blocker = macButton(overlay, {Size = UDim2.fromScale(1, 1), ZIndex = 20})
		local width = spec.width or 280
		local holder = macNew("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromOffset(width, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 21, Parent = overlay,
		})
		local popScale = macNew("UIScale", {Scale = 0.88, Parent = holder})
		macNew("ImageLabel", {
			Name = "Shadow", BackgroundTransparency = 1, Image = assets.glow or "", ImageColor3 = Color3.new(0, 0, 0),
			ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(63, 63, 65, 65), SliceScale = 36 / 63,
			Position = UDim2.fromOffset(-24, -16), Size = UDim2.new(1, 48, 1, 48), ImageTransparency = 0.55, ZIndex = 1, Parent = holder,
		})
		local panel = macNew("Frame", {
			BackgroundColor3 = C.window, BorderSizePixel = 0, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 2, Active = true, Parent = holder,
		})
		macCorner(panel, 20)
		macStroke(panel, C.line, 0.86, 1)
		macNew("UIPadding", {
			PaddingTop = UDim.new(0, 20), PaddingBottom = UDim.new(0, 16), PaddingLeft = UDim.new(0, 18),
			PaddingRight = UDim.new(0, 18), Parent = panel,
		})
		macNew("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 8), Parent = panel,
		})
		if spec.icon then
			spec.icon(panel)
		else
			macImage(panel, I.apple, 44, C.ink, {LayoutOrder = 1})
		end
		macLabel(panel, spec.title, 14, Enum.FontWeight.Bold, C.ink, {
			Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2,
		})
		local secondsLeft = spec.countdown
		local function messageText()
			return if type(spec.message) == "function" then spec.message(secondsLeft) else spec.message
		end
		local message = macLabel(panel, messageText(), 12, Enum.FontWeight.Regular, C.ink, {
			Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 3,
		})
		if spec.code then
			-- What will run, as Terminal shows it (scrolls when it's long)
			local code = tostring(spec.code)
			local inner = width - 36 - 20
			local measured = game:GetService("TextService"):GetTextSize(code, 12, Enum.Font.RobotoMono, Vector2.new(inner, 100000))
			local box = macNew("ScrollingFrame", {
				BackgroundColor3 = Color3.fromRGB(30, 30, 32), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, math.min(150, measured.Y + 16)),
				CanvasSize = UDim2.fromOffset(0, measured.Y + 16), ScrollBarThickness = 4, ScrollBarImageColor3 = Color3.new(1, 1, 1),
				ScrollBarImageTransparency = 0.6, ScrollingDirection = Enum.ScrollingDirection.Y, LayoutOrder = 4, Parent = panel,
			})
			macCorner(box, 8)
			macNew("TextLabel", {
				BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, measured.Y),
				Text = code, TextColor3 = Color3.fromRGB(230, 230, 230), FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json"),
				TextSize = 12, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = box,
			})
		end
		if spec.note then
			macLabel(panel, spec.note, 11, Enum.FontWeight.Regular, C.inkSoft, {
				Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 5,
			})
		end
		if spec.checkbox then
			local row = macButton(panel, {Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 6})
			local box = macNew("Frame", {
				BorderSizePixel = 0, Position = UDim2.fromOffset(0, 1), Size = UDim2.fromOffset(15, 15),
				BackgroundColor3 = if checked then C.accent else C.surface, Parent = row,
			})
			macCorner(box, 4)
			local boxRim = macStroke(box, C.line, if checked then 1 else 0.7, 1)
			local tick = macImage(box, I.check, 12, Color3.new(1, 1, 1), {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ImageTransparency = if checked then 0 else 1,
			})
			macLabel(row, spec.checkbox.text, 12, Enum.FontWeight.Regular, C.ink, {
				Position = UDim2.fromOffset(23, 0), Size = UDim2.new(1, -23, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
			})
			row.MouseButton1Click:Connect(function()
				checked = not checked
				box.BackgroundColor3 = if checked then C.accent else C.surface
				boxRim.Transparency = if checked then 1 else 0.7
				tick.ImageTransparency = if checked then 0 else 1
			end)
		end
		-- Cancel and the confirm button, side by side (Tahoe's capsules)
		local buttons = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 7, Parent = panel})
		local function alertButton(text, primary, side)
			local button = macButton(buttons, {
				AnchorPoint = Vector2.new(side, 0), Position = UDim2.fromScale(side, 0), Size = UDim2.new(0.5, -4, 1, 0),
				BackgroundTransparency = if primary then 0 else 0.9, BackgroundColor3 = if primary then C.accent else C.line,
			})
			macCorner(button, UDim.new(1, 0))
			macLabel(button, text, 13, Enum.FontWeight.Medium, if primary then Color3.new(1, 1, 1) else C.ink, {
				Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
			})
			return button
		end
		alertButton(spec.cancel or "Cancel", false, 0).MouseButton1Click:Connect(function()
			result = result or "cancel"
		end)
		-- (holdSeconds: the confirm button only works once it's counted down)
		local holdUntil = os.clock() + (tonumber(spec.holdSeconds) or 0)
		local confirmButton = alertButton(spec.confirm, true, 1)
		local confirmLabel = confirmButton:FindFirstChildOfClass("TextLabel")
		local function paintHold()
			local left = math.ceil(holdUntil - os.clock())
			confirmButton.BackgroundTransparency = if left > 0 then 0.55 else 0
			confirmLabel.Text = if left > 0 then spec.confirm .. " (" .. left .. ")" else spec.confirm
		end
		paintHold()
		confirmButton.MouseButton1Click:Connect(function()
			if os.clock() >= holdUntil then
				result = result or "confirm"
			end
		end)
		currentAlert = {title = spec.title, answer = function(yes)
			if yes and os.clock() < holdUntil then
				return false
			end
			result = result or (if yes then "confirm" else "cancel")
			return true
		end}
		local keys = UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter) and not spec.noReturn and os.clock() >= holdUntil then
				result = result or "confirm"
			elseif input.KeyCode == Enum.KeyCode.Escape then
				result = result or "cancel"
			end
		end)
		tween(popScale, 0.22, {Scale = 1}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

		local lastSecond = os.clock()
		while result == nil and alive and root.Visible do
			task.wait()
			if os.clock() < holdUntil + 0.1 then
				paintHold()
			end
			if secondsLeft and os.clock() - lastSecond >= 1 then
				lastSecond += 1
				secondsLeft -= 1
				if secondsLeft <= 0 then
					result = "confirm"
				else
					message.Text = messageText()
				end
			end
		end
		keys:Disconnect()
		currentAlert = nil
		local close = tween(popScale, 0.12, {Scale = 0.92}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		close.Completed:Wait()
		holder:Destroy()
		blocker:Destroy()
		alertOpen = false
		return result == "confirm", checked
	end

	-- The open windows, back to front, to reopen after Restart or Shut Down
	local function snapshotWindows()
		local list = {}
		for _, win in ipairs(windows) do
			if not win.closed then
				local frame = win.frame
				local size = Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset)
				local position = if win.home then win.home - size / 2 else Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset)
				local args = {}
				for key, value in pairs(win.openArgs or {}) do
					if key ~= "newWindow" and (type(value) == "string" or type(value) == "number" or type(value) == "boolean") then
						args[key] = value
					end
				end
				-- Where the window has got to (Finder's folder, Settings' pane)
				for key, value in pairs(win.reopenArgs or {}) do
					args[key] = value
				end
				table.insert(list, {
					app = win.app, args = args, minimized = win.minimized,
					x = math.round(position.X), y = math.round(position.Y), w = math.round(size.X), h = math.round(size.Y),
				})
			end
		end
		return list
	end

	local function reopenWindows(list)
		for _, item in ipairs(list) do
			if type(item) == "table" and type(item.app) == "string" then
				local args = if type(item.args) == "table" then table.clone(item.args) else {}
				args.newWindow = true
				nextWindowGeometry = {x = tonumber(item.x) or 0, y = tonumber(item.y) or 0, w = tonumber(item.w) or 400, h = tonumber(item.h) or 300}
				lastOpenedWindow = nil
				pcall(openApp, item.app, args)
				nextWindowGeometry = nil
				local win = lastOpenedWindow
				if win and item.minimized then
					task.delay(0.35, win.minimize)
				end
			end
		end
	end

	local function plural(n, word)
		return n .. " " .. word .. (if n == 1 then "" else "s")
	end

	-- Sleep, Restart and Shut Down, each after its alert (the Apple menu and
	-- Spotlight both use these)
	local function confirmSleep()
		local confirmed, keepRunning = showAlert({
			title = "Put macOS to sleep?",
			message = "macOS hides so you can play the game. To wake it, click Wake macOS at the top of the screen.",
			checkbox = {text = "Keep apps running while asleep (music keeps playing)", value = session.keepRunning == true},
			confirm = "Sleep",
		})
		if confirmed then
			session.keepRunning = keepRunning
			finish("sleep")
		end
	end

	local function confirmRestart()
		local confirmed, reopen = showAlert({
			title = "Are you sure you want to restart your computer now?",
			message = function(left)
				return "If you do nothing, the computer will restart automatically in " .. plural(left, "second") .. "."
			end,
			countdown = 60,
			checkbox = {text = "Reopen windows when logging back in", value = true},
			confirm = "Restart",
		})
		if confirmed then
			desktop.reopenList = if reopen then snapshotWindows() else nil
			finish("restart")
		end
	end

	local function confirmShutDown()
		local confirmed, reopen = showAlert({
			title = "Are you sure you want to shut down your computer now?",
			message = function(left)
				return "If you do nothing, the computer will shut down automatically in " .. plural(left, "second") .. "."
			end,
			countdown = 60,
			checkbox = {text = "Reopen windows when logging back in", value = true},
			confirm = "Shut Down",
		})
		if confirmed then
			-- Saved, so they reopen the next time macOS is loaded
			macSettings.reopen = if reopen then snapshotWindows() else nil
			saveMacSettings()
			finish("shutdown")
		end
	end

	-- System Settings > General > Redownload (see rebuildMacAssets)
	local function confirmRedownload()
		local confirmed, reopen = showAlert({
			title = "Redownload macOS's assets?",
			message = "macOS will restart, delete its music, sounds, font and glass images, and get them all again. Notes, settings and your Claude key stay.",
			checkbox = {text = "Reopen windows when logging back in", value = true},
			confirm = "Redownload",
		})
		if confirmed then
			desktop.reopenList = if reopen then snapshotWindows() else nil
			finish("redownload")
		end
	end

	-- Ask (Spotlight's Claude): filled in by the Ask section further down.
	-- transcript: what the panel shows ({kind, text}); messages: the
	-- conversation as JSON, as Anthropic's API takes it.
	local ask = {transcript = {}, messages = {}, busy = false, status = ""}

	menuTitle("", Enum.FontWeight.Bold, 1, function()
		return {
			{"About This Mac", function()
				openApp("about")
			end},
			"-",
			{"System Settings…", function()
				openApp("settings")
			end},
			"-",
			{"Sleep…", confirmSleep},
			{"Restart…", confirmRestart},
			{"Shut Down…", confirmShutDown},
			"-",
			{"Lock Screen", function()
				finish("lock")
			end},
			{"Log Out " .. player.DisplayName .. "…", function()
				finish("logout")
			end},
		}
	end, I.apple)

	-- The desktop's icons (filled in further down): makeNew(kind),
	-- selected() and rename(), like a Finder window's
	local desktopFiles = {}
	-- The desktop's widgets (see Widgets): their live glass, redrawn with the Dock's
	local desktopWidgets = {glasses = {}}
	-- Hides or shows Roblox's own buttons in the top-left corner (System
	-- Settings > Roblox, and Ask): saved, then the menu bar and the widgets
	-- move to suit
	local function setRobloxButtonsHidden(on)
		macSettings.hideTopBar = on == true
		saveMacSettings()
		macTopBar.set(on == true)
		layoutMenuLeft()
		if desktopWidgets.restyle then
			desktopWidgets.restyle()
		end
	end
	local standardMenus = {
		{"File", function()
			-- New things go in the front Finder window's folder, else on the desktop
			local finder = frontWindow and not frontWindow.closed and frontWindow.finder or nil
			local place = finder or desktopFiles
			local canMake = place.makeNew ~= nil and not (finder and finder.inTrash())
			local chosen = place.selected and place.selected() or nil
			local trashed = finder ~= nil and finder.inTrash()
			return {
				{"New Finder Window", function()
					openApp("finder", {newWindow = true})
				end},
				{"New Folder", if canMake then function()
					place.makeNew("folder")
				end else nil},
				{"New Text File", if canMake then function()
					place.makeNew("text")
				end else nil},
				{"Open Notes", function()
					openApp("notes")
				end},
				"-",
				{"Rename", if chosen and not trashed then function()
					place.rename()
				end else nil},
				{"Move to Trash", if chosen and not trashed then function()
					trashItem(chosen.path)
				end else nil},
				{"Empty Trash…", if macFiles.trashCount() > 0 then confirmEmptyTrash else nil},
				"-",
				{"Close Window", frontAction("close")},
			}
		end},
		{"Edit", function()
			return {{"Undo"}, {"Redo"}, "-", {"Cut"}, {"Copy"}, {"Paste"}, {"Select All"}}
		end},
		{"View", function()
			return {
				{"Tahoe Wallpaper", function()
					session.setBackground("wallpaper", true)
				end, checked = session.mode == "wallpaper"},
				{"3D Scene", function()
					session.setBackground("scene", true)
				end, checked = session.mode == "scene"},
				"-",
				-- (windows that can go full screen say so with `canFullscreen`)
				(function()
					local win = frontWindow
					local on = win ~= nil and win.fullscreen == true
					local allowed = win ~= nil and not win.closed and (on or (win.canFullscreen and win.canFullscreen()))
					return {if on then "Exit Full Screen" else "Enter Full Screen", if allowed then function()
						win.setFullscreen(not on)
					end else nil}
				end)(),
			}
		end},
		{"Window", function()
			local items = {
				{"Minimize", frontAction("minimize")},
				{"Zoom", frontAction("zoom")},
				"-",
				{"Bring All to Front", if #windows > 0 then function()
					for _, win in ipairs(table.clone(windows)) do
						if win.minimized then
							win.restore()
						else
							focusWindow(win)
						end
					end
				end else nil},
			}
			if #windows > 0 then
				table.insert(items, "-")
				for _, win in ipairs(windows) do
					table.insert(items, {win.title, function()
						if win.minimized then
							win.restore()
						elseif not win.closed then
							focusWindow(win)
						end
					end, checked = win == frontWindow})
				end
			end
			return items
		end},
		{"Help", function()
			return {{"macOS Help"}}
		end},
	}

	function refreshMenuBar()
		-- The titles are rebuilt, so close a menu that hangs off one of them
		if openMenu and table.find(menuTitles, openMenu.button) then
			closeMenu()
		end
		for _, button in ipairs(menuTitles) do
			button:Destroy()
		end
		table.clear(menuTitles)
		local appId = if frontWindow then frontWindow.app else "finder"
		local appName = MAC_APP_NAMES[appId] or "Finder"
		table.insert(menuTitles, menuTitle(appName, Enum.FontWeight.Bold, 2, function()
			local items = {{"About " .. appName, function()
				openApp("about")
			end}}
			if appId ~= "finder" and appId ~= "about" then
				table.insert(items, "-")
				table.insert(items, {"Quit " .. appName, function()
					for _, win in ipairs(windowsOf(appId)) do
						win.close()
					end
				end})
			end
			return items
		end))
		for i, menu in ipairs(standardMenus) do
			table.insert(menuTitles, menuTitle(menu[1], Enum.FontWeight.Medium, 2 + i, menu[2]))
		end
	end

	-- ---------- Status menus (battery, Wi-Fi) ----------
	local function panelHeader(parent, title, order, style)
		local row = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order, Parent = parent})
		macLabel(row, title, 14, Enum.FontWeight.Bold, style.ink, {Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -18, 1, 0)})
		return row
	end

	-- (12, not 13: at 13 Roblox clips the tail of a final "y")
	local function panelText(parent, text, order, style, size, weight)
		local row = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order, Parent = parent})
		return macLabel(row, text, size or 12, weight or Enum.FontWeight.Regular, style.soft, {
			Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -18, 1, 0), TextTransparency = style.softFade,
		})
	end

	-- The current network: its icon in a circle (blue while connected), its
	-- name and status. update() refreshes it.
	local function panelNetwork(parent, order, style)
		local row = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = order, Parent = parent})
		local circle = macNew("Frame", {
			BackgroundColor3 = C.accent, BorderSizePixel = 0, Position = UDim2.fromOffset(7, 6), Size = UDim2.fromOffset(28, 28), Parent = row,
		})
		macCorner(circle, UDim.new(1, 0))
		local holder = macNew("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(16, 16), Parent = circle,
		})
		local glyph = macWifiGlyph(holder, white)
		local title = macLabel(row, "", 14, Enum.FontWeight.Medium, style.ink, {
			Position = UDim2.fromOffset(44, 4), Size = UDim2.new(1, -52, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local status = macLabel(row, "", 12, Enum.FontWeight.Regular, style.soft, {
			Position = UDim2.fromOffset(44, 21), Size = UDim2.new(1, -52, 0, 15), TextTransparency = style.softFade,
		})
		local network = {}
		function network.update()
			local state = macReadNetwork()
			glyph.set(state, true)
			circle.BackgroundColor3 = if state.connected then C.accent else Color3.fromRGB(150, 150, 158)
			title.Text = macNetworkName(state)
			status.Text = if not state.connected then "Not Connected"
				elseif state.real and state.signal then "Connected · " .. state.signal .. "% signal"
				elseif state.ping then "Connected · " .. state.ping .. " ms"
				else "Connected"
		end
		network.update()
		return network
	end

	-- Clear Liquid Glass behind a status menu, like the Dock: rendered against
	-- the wallpaper (cached per size and place, so only the very first opening
	-- renders it) or drawn live over the 3D scene. Returns the colors for the
	-- menu's contents: white on the glass, dark on the frosted menu used when
	-- there's no glass (a custom wallpaper image).
	local STATUS_RADIUS = 14
	local STATUS_HEIGHT = 150 -- about how tall the status menus are, in points
	local menuGlass = nil -- the open status menu's live glass

	-- How see-through (0-1) the shade under the menu bar is, `y` points from
	-- the top of the screen
	local function shadeAt(y)
		local f = math.clamp(y / shade.Size.Y.Offset, 0, 1)
		local points = shade:FindFirstChildOfClass("UIGradient").Transparency.Keypoints
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			if f <= b.Time then
				return a.Value + (b.Value - a.Value) * (f - a.Time) / (b.Time - a.Time)
			end
		end
		return points[#points].Value
	end

	-- How bright (0-1) the backdrop is behind a rect (pixels from the top of
	-- the screen). Clear glass over something bright gets dark text, like on
	-- a Mac, since white text would vanish into a bright sky.
	local function backdropBrightness(x, y, w, h)
		local camera = workspace.CurrentCamera
		local sample = if session.mode == "wallpaper" then macSamplerFor(gui.AbsoluteSize.X, gui.AbsoluteSize.Y) else nil
		local total, count = 0, 0
		for j = 0, 4 do
			for i = 0, 6 do
				local px, py = x + w * (i + 0.5) / 7, y + h * (j + 0.5) / 5
				local r, g, b
				if sample then
					r, g, b = sample(px, py)
				else
					-- The 3D sky, darkened by the shade under the menu bar
					local d = camera:ViewportPointToRay(px, py).Direction
					local dim = shadeAt(py / s) / 255
					r, g, b = macSkyColor(macSky, d.X, d.Y, d.Z)
					r, g, b = r * dim, g * dim, b * dim
				end
				total += r * 0.299 + g * 0.587 + b * 0.114
				count += 1
			end
		end
		return total / count
	end

	local function addMenuGlass(panel, name)
		local baked = session.mode == "wallpaper" and not assets.wallpaper and assets.glow ~= nil
		local live = session.mode == "scene" and macSky ~= nil
		if not baked and not live then
			return MENU_STYLE
		end
		-- Over the 3D scene: frosted glass with a faint outline against the
		-- bright sky, light (dark text) or, in Dark appearance, dark (white
		-- text). On the wallpaper: clear glass, with dark text if it's bright.
		local darkGlass = live and appearance == "dark"
		local bright = live and not darkGlass
		if not live then
			pcall(function()
				bright = backdropBrightness(panel.Position.X.Offset * s, panel.Position.Y.Offset * s, panel.Size.X.Offset * s, STATUS_HEIGHT * s) > 0.6
			end)
		end
		local stroke = panel:FindFirstChildOfClass("UIStroke")
		panel.BackgroundTransparency = 1
		stroke.Transparency = if live then 0.9 else 1
		task.spawn(function()
			RunService.RenderStepped:Wait() -- let the menu size itself first
			if not panel.Parent then
				return
			end
			local layers = {}
			local ok, err = pcall(function()
				-- AbsolutePosition starts below the top bar; the wallpaper starts at the top
				local pos, size = panel.AbsolutePosition - gui.AbsolutePosition, panel.AbsoluteSize
				local opts = table.clone(if live then MAC_MENU_FROSTED_GLASS else MAC_MENU_GLASS)
				if darkGlass then
					opts.tint = Color3.fromRGB(30, 30, 34)
				end
				opts.cornerRadius = STATUS_RADIUS * s
				local pane = macNew("ImageLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 1, Parent = panel})
				macCorner(pane, STATUS_RADIUS)
				table.insert(layers, {pane, "ImageTransparency", 0})
				if baked then
					local screen = gui.AbsoluteSize
					pane.Image = bakeMacGlass("clearmenu_" .. name, pos.X, pos.Y, size.X, size.Y, screen.X, screen.Y, opts)
				else
					local tint = macNew("Frame", {
						BackgroundColor3 = opts.tint, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
						ZIndex = 2, Parent = panel,
					})
					macCorner(tint, STATUS_RADIUS)
					local rim = macNew("ImageLabel", {
						BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 2,
						Image = bakeMacGlassRim("frostedmenu", size.X, size.Y, opts), Parent = panel,
					})
					table.insert(layers, {tint, "BackgroundTransparency", 1 - opts.tintAlpha})
					table.insert(layers, {rim, "ImageTransparency", 0})
					-- The live glass draws the bare sky, but behind the menu the
					-- sky is darkened by the shade under the menu bar: copy the
					-- part of that shade the menu covers
					local top, height = panel.Position.Y.Offset, size.Y / s
					local keypoints = {}
					for i = 0, 10 do
						table.insert(keypoints, NumberSequenceKeypoint.new(i / 10, shadeAt(top + height * i / 10)))
					end
					local shadeCopy = macNew("Frame", {
						BackgroundColor3 = shade.BackgroundColor3, BackgroundTransparency = 1, BorderSizePixel = 0,
						Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = panel,
					})
					macCorner(shadeCopy, STATUS_RADIUS)
					macNew("UIGradient", {Rotation = 90, Transparency = NumberSequence.new(keypoints), Parent = shadeCopy})
					table.insert(layers, {shadeCopy, "BackgroundTransparency", shade.BackgroundTransparency})
					local glass = createMacLiveGlass(pane, opts)
					glass.enabled = true
					glass.update(workspace.CurrentCamera)
					menuGlass = glass
					panel.Destroying:Connect(function()
						glass.destroy()
						if menuGlass == glass then
							menuGlass = nil
						end
					end)
				end
				local images = {}
				for _, layer in ipairs(layers) do
					table.insert(images, layer[1])
				end
				ContentProvider:PreloadAsync(images)
			end)
			if not panel.Parent then
				return
			end
			if not ok then
				-- A frosted fill behind the text instead (dark under white text)
				warn("[coolui] menu glass failed: " .. tostring(err))
				panel.BackgroundColor3 = if bright then Color3.fromRGB(240, 240, 243) else Color3.fromRGB(44, 44, 50)
				panel.BackgroundTransparency = if bright then 0.04 else 0.15
				return
			end
			for _, layer in ipairs(layers) do
				tween(layer[1], 0.12, {[layer[2]] = layer[3]}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			end
		end)
		return if bright then DARK_TEXT_STYLE else CLEAR_STYLE
	end

	local function showWifiMenu(button)
		local panel, frame = openPanel(button, 290, STATUS_RADIUS)
		local style = addMenuGlass(frame, "wifi")
		local header = panelHeader(panel, "Wi-Fi", 1, style)
		local toggle = macToggle(header, macNetwork.wifiOn, macSetWifi)
		toggle.button.AnchorPoint = Vector2.new(1, 0.5)
		toggle.button.Position = UDim2.new(1, -8, 0.5, 0)
		local body, network = nil, nil
		local function fill()
			if body then
				body:Destroy()
			end
			-- (the PC's own Wi-Fi, from the helper, can't be switched from here)
			local state = macReadNetwork()
			toggle.button.Visible = not state.real
			toggle.set(state.wifiOn)
			body = macNew("Frame", {
				BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.fromScale(1, 0),
				LayoutOrder = 2, Parent = panel,
			})
			macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = body})
			menuSeparator(body, 1, style)
			-- With Wi-Fi off the game is still connected, so it must be wired
			panelText(body, if state.wifiOn and state.connected then "Known Network" else "Other Connections", 2, style, 12, Enum.FontWeight.SemiBold)
			network = panelNetwork(body, 3, style)
			menuSeparator(body, 4, style)
			menuItem(body, {"Wi-Fi Settings…", function()
				openApp("settings", {pane = "Wi-Fi"})
			end}, 5, 9, style)
		end
		fill()
		local function refill()
			if panel.Parent then
				fill()
			end
		end
		panel.Destroying:Connect(macOnNetwork(refill))
		panel.Destroying:Connect(macHelper.onChange(refill))
		task.spawn(function()
			while panel.Parent do
				task.wait(1)
				if panel.Parent then
					network.update()
				end
			end
		end)
	end

	local function showBatteryMenu(button)
		local panel, frame = openPanel(button, 290, STATUS_RADIUS)
		local style = addMenuGlass(frame, "battery")
		local battery = macHelper.battery()
		local header = panelHeader(panel, "Battery", 1, style)
		macLabel(header, macBatteryText(battery), 14, Enum.FontWeight.Regular, style.soft, {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 0), Size = UDim2.new(0.5, 0, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Right, TextTransparency = style.softFade,
		})
		-- (a gap under the header: right below it Roblox cut off the line's top)
		macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 6), LayoutOrder = 2, Parent = panel})
		if type(battery) == "table" then
			local left = tonumber(battery.minutes_left)
			panelText(panel, "Power Source: " .. (if battery.plugged then "Power Adapter" else "Battery")
				.. (if battery.charging then " (charging)" elseif left then string.format(" (%d:%02d left)", left // 60, left % 60) else ""), 3, style)
		else
			panelText(panel, if battery == nil then "Power Source: Unknown (start the PC helper)" else "Power Source: Power Adapter", 3, style)
		end
		menuSeparator(panel, 4, style)
		panelText(panel, "No Apps Using Significant Energy", 5, style)
		menuSeparator(panel, 6, style)
		menuItem(panel, {"Battery Settings…", function()
			openApp("settings", {pane = "Battery"})
		end}, 7, 9, style)
	end

	-- Right side: battery, Wi-Fi, Spotlight, date and time
	local menuRight = macNew("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0),
		Size = UDim2.new(0.4, 0, 1, 0), Parent = menuBar,
	})
	macNew("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4), Parent = menuRight,
	})
	local function statusItem(width, order, open)
		local button = macButton(menuRight, {Size = UDim2.fromOffset(width, 24), BackgroundColor3 = white, LayoutOrder = order})
		macCorner(button, 6)
		button.MouseButton1Down:Connect(function()
			if openMenu and openMenu.button == button then
				closeMenu()
			else
				open(button)
			end
		end)
		button.MouseEnter:Connect(function()
			if openMenu and openMenu.button ~= button then
				open(button)
			end
		end)
		return button
	end
	local batteryButton = statusItem(40, 1, showBatteryMenu)
	local menuBattery = macBatteryGlyph(macNew("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(25, 12), Parent = batteryButton,
	}), white)
	local wifiButton = statusItem(32, 2, showWifiMenu)
	local menuWifi = macWifiGlyph(macNew("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16), Parent = wifiButton,
	}), white)
	-- The magnifier opens Spotlight (further down)
	local toggleSpotlight
	local spotlightGlass = nil -- its live glass over the 3D scene
	local searchButton = macButton(menuRight, {Size = UDim2.fromOffset(31, 24), BackgroundColor3 = white, LayoutOrder = 3})
	macCorner(searchButton, 6)
	macImage(searchButton, I.search, 15, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5)})
	searchButton.MouseButton1Down:Connect(function()
		closeMenu()
		toggleSpotlight()
	end)
	local clockLabel = macLabel(menuRight, "", 14, Enum.FontWeight.Medium, white, {
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), LayoutOrder = 4,
	})
	macNew("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = clockLabel})
	local function refreshStatus()
		menuWifi.set(macReadNetwork())
		-- (a PC without a battery shows none, like a desktop Mac)
		local battery = macHelper.battery()
		menuBattery.set(battery)
		batteryButton.Visible = battery ~= false
	end
	local stopNetwork = macOnNetwork(refreshStatus)
	-- A banner when macOS connects to the PC helper, and when it loses it
	local helperBanner = nil -- what the last banner said: true connected, false lost
	local function announceHelper()
		local seen = macHelper.status ~= nil
		if seen == helperBanner or (not seen and helperBanner == nil) or not notify then
			return
		end
		helperBanner = seen
		if seen then
			local network, battery = macReadNetwork(), macHelper.battery()
			local parts = {
				if not network.connected then "No network"
					elseif network.wifiOn then "Wi-Fi “" .. macNetworkName(network) .. "”" .. (if network.signal then " (" .. network.signal .. "%)" else "")
					else "Ethernet",
				if type(battery) == "table" then "battery " .. macBatteryText(battery) .. (if battery.charging then ", charging" else "") else "no battery",
			}
			notify({app = "settings", title = "Connected to your PC", text = table.concat(parts, " · ") .. ". Safari and YouTube are ready.", sound = macSounds.sync})
		else
			notify({app = "settings", title = "Lost the PC helper", text = "Battery, Wi-Fi, Safari and YouTube need macos_helper.py running."})
		end
	end
	local stopHelper = macHelper.onChange(function()
		refreshStatus()
		announceHelper()
	end)
	macHelper.start()
	-- (already connected at login: said once the desktop is up)
	task.delay(2, announceHelper)

	-- ---------- Dock ----------
	dock = macNew("Frame", {
		Name = "Dock", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -D.dockBottom),
		Size = UDim2.fromOffset(dockWidth, dockHeight), BackgroundColor3 = white, BackgroundTransparency = 0.78,
		ZIndex = 3, Parent = root,
	})
	macCorner(dock, D.dockRadius)
	local dockRim = macStroke(dock, white, 0.6, 1)
	-- Glass layers: rendered once on the wallpaper, or live on the 3D scene
	-- (backdrop + tint + rim light). Frosted fill and rim when neither works.
	local bakedPane = macNew("ImageLabel", {Name = "Glass", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 1, Parent = dock})
	local livePane = macNew("ImageLabel", {Name = "LiveGlass", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 1, Parent = dock})
	macCorner(livePane, D.dockRadius)
	local liveTint = macNew("Frame", {BackgroundColor3 = MAC_GLASS.tint, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = dock})
	macCorner(liveTint, D.dockRadius)
	local liveRim = macNew("ImageLabel", {Name = "Rim", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 3, Parent = dock})
	local bakedReady = false
	local glassKey = nil
	local liveGlass = nil

	local function glassOpts()
		local opts = table.clone(MAC_GLASS)
		opts.cornerRadius = D.dockRadius * s
		return opts
	end

	-- `time`: crossfade to the new glass along with the background
	local dockFade = 0
	local function applyDockStyle(time)
		local useBaked = session.mode == "wallpaper" and bakedReady
		local useLive = session.mode == "scene" and liveGlass ~= nil
		local glass = useBaked or useLive
		local targets = {
			{dock, "BackgroundTransparency", if glass then 1 else 0.78},
			{dockRim, "Transparency", if glass then 1 else 0.6},
			{bakedPane, "ImageTransparency", if useBaked then 0 else 1},
			{livePane, "ImageTransparency", if useLive then 0 else 1},
			{liveTint, "BackgroundTransparency", if useLive then 1 - MAC_GLASS.tintAlpha else 1},
			{liveRim, "ImageTransparency", if useLive then 0 else 1},
		}
		for _, t in ipairs(targets) do
			if time then
				tween(t[1], time, {[t[2]] = t[3]}, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			else
				t[1][t[2]] = t[3]
			end
		end
		dockFade += 1
		local fadeId = dockFade
		if liveGlass then
			if useLive or not time then
				liveGlass.enabled = useLive
				liveGlass.invalidate()
			else
				-- Keep the live glass drawing while it fades out
				task.delay(time, function()
					if fadeId == dockFade and liveGlass then
						liveGlass.enabled = false
					end
				end)
			end
		end
	end

	local function layoutDockGlass()
		local size = gui.AbsoluteSize
		local key = size.X .. "x" .. size.Y
		if key == glassKey or not root.Visible then
			return
		end
		glassKey = key
		local x, y, w, h = macDockRect(size.X, size.Y)
		if not assets.wallpaper and assets.glow then
			local ok, id = pcall(function()
				if assets.dockGlass and assets.dockGlass.size == size then
					return assets.dockGlass.id
				end
				return bakeMacGlass("dock", x, y, w, h, size.X, size.Y, glassOpts())
			end)
			if ok then
				bakedPane.Image = id
				bakedReady = true
			else
				warn("[coolui] dock glass failed: " .. tostring(id))
			end
		end
		if macSky then
			local ok, err = pcall(function()
				liveRim.Image = bakeMacGlassRim("dock", w, h, glassOpts())
				if liveGlass then
					liveGlass.layout(glassOpts())
				else
					liveGlass = createMacLiveGlass(livePane, glassOpts())
				end
			end)
			if not ok then
				warn("[coolui] live dock glass failed: " .. tostring(err))
				if liveGlass then
					liveGlass.destroy()
					liveGlass = nil
				end
			end
		end
		applyDockStyle()
	end
	table.insert(layoutCallbacks, layoutDockGlass)

	-- ---------- Full screen ----------
	-- While the front window is full screen the menu bar and Dock slide out of
	-- the way. Touching the top or bottom edge of the screen brings each one
	-- back until the pointer leaves it; another window in front brings both back.
	local chromeRevealed = {menu = false, dock = false}
	local function setChrome(part, hidden)
		if chromeHidden[part] == hidden then
			return
		end
		chromeHidden[part] = hidden
		local direction = if hidden then Enum.EasingDirection.In else Enum.EasingDirection.Out
		if part == "menu" then
			tween(menuBar, 0.25, {Position = if hidden then UDim2.fromOffset(0, -D.menuHeight - 4) else UDim2.fromOffset(0, 0)}, Enum.EasingStyle.Quad, direction)
		else
			tween(dock, 0.25, {Position = if hidden then UDim2.new(0.5, 0, 1, dockHeight + 12) else UDim2.new(0.5, 0, 1, -D.dockBottom)}, Enum.EasingStyle.Quad, direction)
		end
	end
	function updateFullscreenChrome()
		local front = frontWindow
		if not (root.Visible and front and front.fullscreen and not front.minimized and not front.closed) then
			chromeRevealed.menu, chromeRevealed.dock, chromeRevealed.lastY = false, false, nil
			setChrome("menu", false)
			setChrome("dock", false)
			return
		end
		-- Outside the Roblox window the pointer reads as -1, -1, so where it
		-- was last counts (leaving through the bottom keeps the Dock up)
		local mouse = UserInputService:GetMouseLocation()
		if mouse.X >= 0 and mouse.Y >= 0 then
			chromeRevealed.lastY = mouse.Y / s
		end
		local y = chromeRevealed.lastY or D.height / 2
		-- Nothing comes up while a mouse button is held (dragging, selecting)
		local holding = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
			or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		if openMenu then
			setChrome("menu", false)
		elseif y <= 3 and not holding then
			chromeRevealed.menu = true
			setChrome("menu", false)
		elseif not (chromeRevealed.menu and y <= D.menuHeight + 10) then
			chromeRevealed.menu = false
			setChrome("menu", true)
		end
		-- (the bottom strip is a little tall: a windowed Roblox doesn't let the
		-- pointer rest on its very last pixel)
		if y >= D.height - 12 and not holding then
			chromeRevealed.dock = true
			setChrome("dock", false)
		elseif not (chromeRevealed.dock and y >= dockTop() - 16) then
			chromeRevealed.dock = false
			setChrome("dock", true)
		end
	end
	-- Letting go at the bottom edge after a drag brings the Dock up too
	connect(UserInputService.InputEnded, function(input)
		if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2)
			and frontWindow and frontWindow.fullscreen then
			updateFullscreenChrome()
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement and (chromeHidden.menu or chromeHidden.dock or (frontWindow and frontWindow.fullscreen)) then
			updateFullscreenChrome()
		end
	end)
	-- A full-screen window keeps covering the screen when the screen changes size
	table.insert(layoutCallbacks, function()
		for _, win in ipairs(windows) do
			if win.fullscreen and not win.closed then
				win.frame.Position = UDim2.fromOffset(0, 0)
				win.frame.Size = UDim2.fromOffset(screenW, D.height)
			end
		end
	end)

	-- App name tooltip above the Dock
	local tooltip = macNew("Frame", {
		BackgroundColor3 = C.menu, BackgroundTransparency = 0.04, AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, Visible = false, ZIndex = 6, Parent = root,
	})
	macCorner(tooltip, 8)
	macStroke(tooltip, C.line, 0.88, 1)
	macNew("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = tooltip})
	local tooltipText = macLabel(tooltip, "", 14, Enum.FontWeight.Medium, C.ink, {
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 28), ZIndex = 7,
	})

	local dockItems = {}
	function dockIconCenter(appId)
		local item = dockItems[appId] or dockItems.finder
		local p, size = screenPos(item.button), item.button.AbsoluteSize
		return Vector2.new((p.X + size.X / 2) / s, (p.Y + size.Y / 2) / s)
	end

	-- The launch bounce
	local function bounce(appId)
		local item = dockItems[appId]
		if not item or item.bouncing then
			return
		end
		item.bouncing = true
		task.spawn(function()
			for _ = 1, 2 do
				local up = TweenService:Create(item.holder, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.new(0.5, 0, 1, -18)})
				up:Play()
				up.Completed:Wait()
				local down = TweenService:Create(item.holder, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Position = UDim2.new(0.5, 0, 1, 0)})
				down:Play()
				down.Completed:Wait()
			end
			item.bouncing = false
		end)
	end

	local function addDockItem(app, x)
		local button = macButton(dock, {Name = app.id, Position = UDim2.fromOffset(x, D.dockPadding), Size = UDim2.fromOffset(D.dockIcon, D.dockIcon), ZIndex = 4})
		local holder = macNew("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0),
			Size = UDim2.fromScale(1, 1), Parent = button,
		})
		local scale = macNew("UIScale", {Parent = holder})
		macAppTile(holder, app, D.dockIcon)
		-- Running indicator
		local dot = macNew("Frame", {
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(4, 4),
			BackgroundColor3 = Color3.fromRGB(36, 36, 42), BackgroundTransparency = 0.1, BorderSizePixel = 0,
			Visible = false, Parent = button,
		})
		macCorner(dot, UDim.new(1, 0))
		button.MouseEnter:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1.08}):Play()
			tooltipText.Text = app.name
			local center = dockIconCenter(app.id)
			tooltip.Position = UDim2.fromOffset(center.X, dockTop() - 10)
			tooltip.Visible = true
		end)
		button.MouseLeave:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1}):Play()
			if tooltipText.Text == app.name then
				tooltip.Visible = false
			end
		end)
		button.MouseButton1Click:Connect(function()
			tooltip.Visible = false
			closeMenu()
			openApp(app.id)
		end)
		dockItems[app.id] = {button = button, holder = holder, dot = dot}
	end

	do
		local x = D.dockPadding
		for i, app in ipairs(MAC_APPS) do
			addDockItem(app, x)
			x += D.dockIcon + (if i < #MAC_APPS then D.dockGap else 0)
		end
		-- Two points wide and faint: one point is under a pixel on most screens and doesn't draw
		macNew("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.84, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, x + math.floor(D.dockSeparator / 2), 0.5, 0),
			Size = UDim2.new(0, 2, 0, D.dockIcon - 14), ZIndex = 4, Parent = dock,
		})
		addDockItem(MAC_TRASH, x + D.dockSeparator)
	end

	function refreshDock()
		for id, item in pairs(dockItems) do
			item.dot.Visible = id ~= "trash" and #windowsOf(id) > 0
		end
	end

	-- ---------- Apps ----------
	local appBuilders = {}

	function openApp(appId, args)
		args = args or {}
		if appId == "trash" then
			openApp("finder", {path = MAC_TRASH_PATH, newWindow = true})
			return
		end
		local existing = windowsOf(appId)
		if #existing > 0 and not args.newWindow then
			-- Already open: bring it forward (restoring it if it's minimized)
			local shown = {}
			for _, win in ipairs(existing) do
				if not win.minimized then
					table.insert(shown, win)
				end
			end
			if #shown == 0 then
				existing[#existing].restore()
			else
				for _, win in ipairs(shown) do
					focusWindow(win)
				end
			end
			local win = existing[#existing]
			if args.path and win.openPath then
				win.openPath(args.path)
			end
			if args.pane and win.showPane then
				win.showPane(args.pane)
			end
			-- (YouTube: a search or a link to play; Timer: seconds to count down;
			-- Music: a category to show)
			if (args.query or args.kind or args.seconds or args.category or args.url) and win.handle then
				win.handle(args)
			end
			return
		end
		bounce(appId)
		local builder = appBuilders[appId]
		if builder then
			lastOpenedWindow = nil
			builder(args)
			-- Remembered so the window can be reopened after Restart / Shut Down
			if lastOpenedWindow then
				lastOpenedWindow.openArgs = table.clone(args)
			end
		end
	end

	-- Finder: browses the executor's workspace folder. Right-click for New
	-- Folder, New Text File, Rename, Duplicate and Move to Trash; the Trash
	-- can put things back or be emptied.
	appBuilders.finder = function(args)
		local sidebarWidth = 190
		openWindow({
			app = "finder", title = "Workspace", width = 820, height = 500, background = C.surface, minWidth = 560, minHeight = 300,
			sidebarWidth = sidebarWidth, titleLeft = sidebarWidth + 130,
			build = function(win)
				local current = nil
				local history, future = {}, {}
				local sidebarButtons = {}
				local navigate, refresh

				-- Scrolls when the window is stretched too short to show it all
				local list = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 46), Size = UDim2.new(1, -14, 1, -56),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4,
					ScrollBarImageColor3 = C.line, ScrollBarImageTransparency = 0.6, ScrollingDirection = Enum.ScrollingDirection.Y,
					Parent = win.sidebar,
				})
				macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1), Parent = list})
				local function sidebarHeader(text, order)
					macLabel(list, text, 12, Enum.FontWeight.Bold, C.inkSoft, {Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order, TextYAlignment = Enum.TextYAlignment.Bottom})
				end
				local function sidebarItem(text, icon, path, order)
					local button = macButton(list, {Size = UDim2.new(1, -6, 0, 30), LayoutOrder = order, BackgroundColor3 = C.line})
					macCorner(button, 8)
					macImage(button, icon, 17, C.accent, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0)})
					macLabel(button, text, 14, Enum.FontWeight.Medium, C.ink, {
						Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -40, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
					})
					button.MouseButton1Click:Connect(function()
						navigate(path)
					end)
					sidebarButtons[path] = button
				end
				sidebarHeader("Favorites", 1)
				sidebarItem("Workspace", I.home, "", 2)
				sidebarItem("Desktop", I.laptop, MAC_DESKTOP_FOLDER, 3)
				local ok, rootEntries = pcall(macFiles.list, "")
				if ok then
					local shown = 0
					for _, entry in ipairs(rootEntries) do
						if entry.folder and shown < 6 and entry.path ~= MAC_DESKTOP_FOLDER then
							shown += 1
							sidebarItem(entry.name, I.folder, entry.path, 3 + shown)
						end
					end
				end
				sidebarHeader("Locations", 20)
				sidebarItem("Trash", I.trash, MAC_TRASH_PATH, 21)

				-- Back / forward, New Folder, and Empty (in the Trash)
				local function toolButton(icon, x)
					local button = macButton(win.body, {
						Position = UDim2.fromOffset(x, 12), Size = UDim2.fromOffset(30, 28),
						BackgroundColor3 = C.line, ZIndex = 5,
					})
					macCorner(button, 8)
					local image = macImage(button, icon, 18, C.ink, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 6})
					button.MouseEnter:Connect(function()
						button.BackgroundTransparency = 0.94
					end)
					button.MouseLeave:Connect(function()
						button.BackgroundTransparency = 1
					end)
					return button, image
				end
				local backButton, backIcon = toolButton(I.back, sidebarWidth + 26)
				local forwardButton, forwardIcon = toolButton(I.forward, sidebarWidth + 58)
				local newFolderButton = toolButton(I.folderPlus, sidebarWidth + 94)
				local emptyButton = macButton(win.body, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 13), Size = UDim2.fromOffset(70, 26),
					BackgroundColor3 = C.line, BackgroundTransparency = 0.9, Visible = false, ZIndex = 5,
				})
				macCorner(emptyButton, UDim.new(1, 0))
				macLabel(emptyButton, "Empty", 13, Enum.FontWeight.Medium, C.ink, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6})

				-- File list
				local content = win.content
				local header = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -16, 0, 24), Parent = content})
				macLabel(header, "Name", 12, Enum.FontWeight.SemiBold, C.inkSoft, {Position = UDim2.fromOffset(36, 0), Size = UDim2.new(0.6, -36, 1, 0)})
				local kindHeader = macLabel(header, "Kind", 12, Enum.FontWeight.SemiBold, C.inkSoft, {Position = UDim2.fromScale(0.62, 0), Size = UDim2.fromScale(0.38, 1)})
				macNew("Frame", {
					BackgroundColor3 = C.line, BackgroundTransparency = 0.9, BorderSizePixel = 0,
					Position = UDim2.new(0, 4, 0, 24), Size = UDim2.new(1, -20, 0, 1), Parent = content,
				})
				-- (right-clicks on the empty part of the list land on this)
				local backdrop = macButton(content, {Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 1, -26), ZIndex = 1})
				local scroller = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(4, 27), Size = UDim2.new(1, -12, 1, -35),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5,
					ScrollBarImageColor3 = C.line, ScrollBarImageTransparency = 0.6,
					ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 2, Parent = content,
				})
				macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroller})
				local emptyLabel = macLabel(content, "", 15, Enum.FontWeight.Medium, C.inkSoft, {
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(300, 30),
					TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 2,
				})

				local selected = nil
				local rows = {}
				local function paintRow(row, on)
					row.button.BackgroundColor3 = if on then C.accent else C.zebra
					row.button.BackgroundTransparency = if on or row.striped then 0 else 1
					row.name.TextColor3 = if on then white else C.ink
					row.kind.TextColor3 = if on then white else C.inkSoft
					row.icon.ImageColor3 = if on then white else row.iconColor
				end
				local function select(row)
					if selected and selected ~= row and selected.button.Parent then
						paintRow(selected, false)
					end
					selected = row
					if row then
						paintRow(row, true)
					end
				end
				local inTrash = function()
					return current == MAC_TRASH_PATH
				end
				local function folderPath()
					return if inTrash() then nil else current
				end
				local function openEntry(entry)
					if inTrash() then
						notify({app = "finder", title = "“" .. entry.name .. "” is in the Trash", text = "Put it back to open it (right-click > Put Back)."})
					elseif entry.folder then
						navigate(entry.path)
					else
						openItem(entry.path, false)
					end
				end

				-- New Folder / New Text File here, named in place straight away
				local renameWhenListed = nil
				local function makeNew(kind)
					local folder = folderPath()
					if not folder then
						return
					end
					local ok2, path = pcall(if kind == "folder" then macFiles.newFolder else macFiles.newTextFile, folder)
					if not ok2 then
						notify({app = "finder", title = "Couldn't make it here", text = tostring(path)})
						return
					end
					renameWhenListed = path
					refresh()
				end
				local function entryMenu(entry, row)
					select(row)
					if inTrash() then
						showContextMenu({
							{"Put Back", function()
								local back, problem = macFiles.putBack(entry.path)
								if not back then
									notify({app = "finder", title = "Couldn't put “" .. entry.name .. "” back", text = problem})
								end
							end},
							"-",
							{"Delete Immediately…", function()
								local confirmed = showAlert({
									title = "Delete “" .. entry.name .. "” for good?",
									message = "You can't undo this.",
									confirm = "Delete",
								})
								if confirmed then
									macFiles.deleteForGood(entry.path)
								end
							end},
						})
						return
					end
					showContextMenu({
						{"Open", function()
							openEntry(entry)
						end},
						"-",
						{"Rename", function()
							if row.name.Parent then
								beginRename(row.name, entry.path)
							end
						end},
						{"Duplicate", function()
							local copy, problem = macFiles.duplicate(entry.path)
							if not copy then
								notify({app = "finder", title = "Couldn't duplicate “" .. entry.name .. "”", text = problem})
							end
						end},
						{"Copy Path", function()
							pcall(setclipboard, entry.path)
						end},
						"-",
						{"Move to Trash", function()
							trashItem(entry.path)
						end},
					})
				end
				local emptyTrash = confirmEmptyTrash
				local function backgroundMenu()
					select(nil)
					if inTrash() then
						showContextMenu({{"Empty Trash…", if macFiles.trashCount() > 0 then emptyTrash else nil}})
						return
					end
					showContextMenu({
						{"New Folder", function()
							makeNew("folder")
						end},
						{"New Text File", function()
							makeNew("text")
						end},
						"-",
						{"Copy Path", function()
							pcall(setclipboard, current)
						end},
					})
				end
				backdrop.MouseButton2Click:Connect(backgroundMenu)
				backdrop.MouseButton1Click:Connect(function()
					select(nil)
				end)

				-- Lists `current` again (after a change), keeping the selection
				local function list(keepSelected)
					local keep = keepSelected and selected and selected.entry.path
					selected = nil
					table.clear(rows)
					for _, child in ipairs(scroller:GetChildren()) do
						if child:IsA("GuiObject") then
							child:Destroy()
						end
					end
					local trash = inTrash()
					emptyButton.Visible = trash
					newFolderButton.Visible = not trash
					kindHeader.Text = if trash then "Was in" else "Kind"
					local listed, entries = pcall(macFiles.list, if trash then MAC_TRASH_FOLDER else current)
					if trash and not listed then
						listed, entries = true, {}
					end
					if not listed then
						emptyLabel.Text = "Can't open this folder"
						emptyLabel.Visible = true
						return
					end
					emptyLabel.Text = if trash then "Trash is empty" else "This folder is empty"
					emptyLabel.Visible = #entries == 0
					local origins = if trash then macFiles.trashIndex() else {}
					for i, entry in ipairs(entries) do
						if i > 400 then
							break
						end
						local kind, icon = macFileKind(entry.name, entry.folder)
						if trash then
							local origin = origins[entry.name]
							kind = if type(origin) == "string" then (if macFiles.parent(origin) == "" then "Workspace" else macFiles.parent(origin)) else "—"
						end
						local striped = i % 2 == 0
						local button = macButton(scroller, {
							Size = UDim2.new(1, -6, 0, 28), LayoutOrder = i, BackgroundColor3 = C.zebra,
							BackgroundTransparency = if striped then 0 else 1, ZIndex = 3,
						})
						macCorner(button, 6)
						local iconColor = if entry.folder then Color3.fromRGB(64, 156, 255) else C.inkSoft
						local row = {
							entry = entry, button = button, striped = striped, iconColor = iconColor,
							icon = macImage(button, icon, 17, iconColor, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), ZIndex = 4}),
							name = macLabel(button, entry.name, 14, Enum.FontWeight.Regular, C.ink, {
								Position = UDim2.fromOffset(36, 2), Size = UDim2.new(0.6, -36, 1, -4), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4,
							}),
							kind = macLabel(button, kind, 14, Enum.FontWeight.Regular, C.inkSoft, {
								Position = UDim2.fromScale(0.62, 0), Size = UDim2.new(0.38, -8, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4,
							}),
						}
						rows[entry.path] = row
						local lastClick = 0
						button.MouseButton1Click:Connect(function()
							local now = os.clock()
							if selected == row and now - lastClick < 0.4 then
								openEntry(entry)
								return
							end
							lastClick = now
							select(row)
						end)
						button.MouseButton2Click:Connect(function()
							entryMenu(entry, row)
						end)
						if keep == entry.path then
							select(row)
						end
					end
					if renameWhenListed and rows[renameWhenListed] then
						local row = rows[renameWhenListed]
						renameWhenListed = nil
						select(row)
						task.defer(beginRename, row.name, row.entry.path)
					end
				end
				function refresh()
					if current ~= nil then
						list(true)
					end
				end

				function navigate(path, fromHistory)
					if path == current then
						return
					end
					if current ~= nil and not fromHistory then
						table.insert(history, current)
						table.clear(future)
					end
					current = path
					win.reopenArgs = {path = path}
					win.setTitle(if path == "" then "Workspace" elseif path == MAC_TRASH_PATH then "Trash" else path:match("([^/]+)$") or path)
					for buttonPath, button in pairs(sidebarButtons) do
						button.BackgroundTransparency = if buttonPath == path then 0.91 else 1
					end
					backIcon.ImageTransparency = if #history > 0 then 0 else 0.65
					forwardIcon.ImageTransparency = if #future > 0 then 0 else 0.65
					list(false)
					scroller.CanvasPosition = Vector2.zero
				end
				win.openPath = function(path)
					navigate(path)
				end

				-- For the menu bar's File menu
				win.finder = {
					folder = folderPath,
					makeNew = makeNew,
					selected = function()
						return selected and selected.button.Parent and selected.entry or nil
					end,
					rename = function()
						if selected and selected.name.Parent and not inTrash() then
							beginRename(selected.name, selected.entry.path)
						end
					end,
					inTrash = inTrash,
					emptyTrash = emptyTrash,
				}

				backButton.MouseButton1Click:Connect(function()
					if #history > 0 then
						table.insert(future, current)
						navigate(table.remove(history), true)
					end
				end)
				forwardButton.MouseButton1Click:Connect(function()
					if #future > 0 then
						table.insert(history, current)
						navigate(table.remove(future), true)
					end
				end)
				newFolderButton.MouseButton1Click:Connect(function()
					makeNew("folder")
				end)
				emptyButton.MouseButton1Click:Connect(function()
					task.spawn(emptyTrash)
				end)
				table.insert(win.cleanup, macFiles.onChange(refresh))
				-- (and changes made some other way, like Terminal or another script)
				task.spawn(function()
					local last = nil
					while not win.closed do
						task.wait(2)
						if win.closed or renaming then
							continue
						end
						local folder = if inTrash() then MAC_TRASH_FOLDER else current
						local okList, entries = pcall(macFiles.list, folder)
						local names = {}
						for _, entry in ipairs(okList and entries or {}) do
							table.insert(names, entry.name)
						end
						local fingerprint = folder .. "\n" .. table.concat(names, "\n")
						if last and fingerprint ~= last and last:match("^[^\n]*") == folder then
							refresh()
						end
						last = fingerprint
					end
				end)
				navigate(args.path or "")
			end,
		})
	end

	-- Notes: a plain text editor that saves as you type
	appBuilders.notes = function(args)
		local path = args.path or MAC_NOTES_FILE
		local name = path:match("([^/]+)$") or path
		openWindow({
			app = "notes", title = name, width = 580, height = 440, background = C.surface, minWidth = 320, minHeight = 220,
			build = function(win)
				local text = ""
				local ok, data = pcall(function()
					return if isfile(path) then readfile(path) else ""
				end)
				if ok then
					text = data
				end
				-- Very long files open read-only (a huge TextBox gets slow)
				local readOnly = #text > 60000
				if readOnly then
					text = text:sub(1, 60000)
					win.setTitle(name .. " (read only)")
				end
				local scroller = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(22, 0), Size = UDim2.new(1, -30, 1, -12),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5,
					ScrollBarImageColor3 = C.line, ScrollBarImageTransparency = 0.6,
					ScrollingDirection = Enum.ScrollingDirection.Y, Parent = win.content,
				})
				local box = macNew("TextBox", {
					BackgroundTransparency = 1, MultiLine = true, ClearTextOnFocus = false, TextWrapped = true,
					Text = text, PlaceholderText = "Start typing…", PlaceholderColor3 = C.inkSoft, TextColor3 = C.ink,
					FontFace = macFont(Enum.FontWeight.Regular), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -10, 1, 0), AutomaticSize = Enum.AutomaticSize.Y,
					TextEditable = not readOnly, Parent = scroller,
				})
				local saveId = 0
				box:GetPropertyChangedSignal("Text"):Connect(function()
					if readOnly then
						return
					end
					saveId += 1
					local id = saveId
					win.setTitle(name .. " — Edited")
					task.delay(0.8, function()
						if id ~= saveId then
							return
						end
						local saved = pcall(function()
							ensureMacFolder()
							writefile(path, box.Text)
						end)
						win.setTitle(if saved then name else name .. " — Can't save")
					end)
				end)
				if text == "" and not readOnly then
					task.defer(function()
						box:CaptureFocus()
					end)
				end
			end,
		})
	end

	-- Terminal: a few shell commands for the workspace, and Luau for the rest
	appBuilders.terminal = function()
		openWindow({
			app = "terminal", title = player.Name .. " — zsh — 80×24", width = 660, height = 420, dark = true, minWidth = 420, minHeight = 240,
			background = Color3.fromRGB(30, 30, 32),
			build = function(win)
				local mono = Font.new("rbxasset://fonts/families/RobotoMono.json")
				local cwd = ""
				local scroller = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -22, 1, -12),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5,
					ScrollBarImageColor3 = white, ScrollBarImageTransparency = 0.7,
					ScrollingDirection = Enum.ScrollingDirection.Y, Parent = win.content,
				})
				macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroller})
				local order = 0
				local lineCount = 0
				local capture = nil -- while Ask runs something: what it prints
				local function line(text, color)
					if capture then
						table.insert(capture, tostring(text))
					end
					order += 1
					lineCount += 1
					macNew("TextLabel", {
						BackgroundTransparency = 1, Text = if text == "" then " " else text, TextColor3 = color or C.terminalText,
						FontFace = mono, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
						Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = scroller,
					})
					-- Keep the scrollback bounded
					if lineCount > 400 then
						for _, child in ipairs(scroller:GetChildren()) do
							if child:IsA("TextLabel") then
								child:Destroy()
								lineCount -= 1
								break
							end
						end
					end
				end
				local function joinArgs(...)
					local parts = table.pack(...)
					for i = 1, parts.n do
						parts[i] = tostring(parts[i])
					end
					return table.concat(parts, " ", 1, parts.n)
				end

				local inputRow = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 20), LayoutOrder = 1e9, Parent = scroller})
				local prompt = macNew("TextLabel", {
					BackgroundTransparency = 1, FontFace = mono, TextSize = 14, TextColor3 = C.terminalAccent,
					TextXAlignment = Enum.TextXAlignment.Left, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), Parent = inputRow,
				})
				local input = macNew("TextBox", {
					BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", PlaceholderText = "", FontFace = mono, TextSize = 14,
					TextColor3 = C.terminalText, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromScale(1, 1), Parent = inputRow,
				})
				local function promptText()
					return player.Name .. "@Roblox " .. (if cwd == "" then "~" else cwd:match("([^/]+)$") or cwd) .. " %"
				end
				local function updatePrompt()
					prompt.Text = promptText()
				end
				prompt:GetPropertyChangedSignal("TextBounds"):Connect(function()
					local width = prompt.TextBounds.X + 8
					input.Position = UDim2.fromOffset(width, 0)
					input.Size = UDim2.new(1, -width, 1, 0)
				end)
				updatePrompt()

				local function resolve(arg)
					if not arg or arg == "" or arg == "~" then
						return ""
					elseif arg == "." then
						return cwd
					elseif arg == ".." then
						return cwd:match("^(.*)/[^/]+$") or ""
					elseif arg:sub(1, 2) == "~/" then
						return arg:sub(3)
					end
					return if cwd == "" then arg else cwd .. "/" .. arg
				end

				local commands = {}
				function commands.help()
					line("Commands: ls, cd, pwd, cat, echo, clear, date, whoami, open, neofetch, exit")
					line("Anything else runs as Luau, e.g.  workspace.Gravity", C.inkSoft)
				end
				function commands.clear()
					for _, child in ipairs(scroller:GetChildren()) do
						if child:IsA("TextLabel") then
							child:Destroy()
						end
					end
					lineCount = 0
				end
				function commands.pwd()
					line(if cwd == "" then "~" else "~/" .. cwd)
				end
				function commands.ls(argv)
					local listed, entries = pcall(macListFolder, resolve(argv[1]))
					if not listed then
						line("ls: " .. (argv[1] or ".") .. ": No such file or directory", C.terminalError)
						return
					end
					local names = {}
					for _, entry in ipairs(entries) do
						table.insert(names, entry.name .. (if entry.folder then "/" else ""))
					end
					line(table.concat(names, "    "))
				end
				function commands.cd(argv)
					local target = resolve(argv[1])
					if target ~= "" then
						local exists, folder = pcall(isfolder, target)
						if not (exists and folder) then
							line("cd: no such file or directory: " .. argv[1], C.terminalError)
							return
						end
					end
					cwd = target
					updatePrompt()
				end
				function commands.cat(argv)
					if not argv[1] then
						line("usage: cat <file>")
						return
					end
					local read, data = pcall(readfile, resolve(argv[1]))
					if not read then
						line("cat: " .. argv[1] .. ": No such file or directory", C.terminalError)
						return
					end
					local shown = 0
					for text in (data:sub(1, 6000) .. "\n"):gmatch("(.-)\n") do
						shown += 1
						if shown > 120 then
							line("… (" .. #data .. " bytes)", C.inkSoft)
							break
						end
						line(text)
					end
				end
				function commands.echo(_, rest)
					line(rest)
				end
				function commands.date()
					line(DateTime.now():FormatLocalTime("ddd MMM D HH:mm:ss YYYY", "en-us"))
				end
				function commands.whoami()
					line(player.Name)
				end
				function commands.open(argv)
					local id = (argv[1] or ""):lower()
					for appId, appName in pairs(MAC_APP_NAMES) do
						if id == appId or id == appName:lower() then
							openApp(appId)
							return
						end
					end
					line("open: unknown app: " .. (argv[1] or ""), C.terminalError)
				end
				function commands.neofetch()
					local viewport = workspace.CurrentCamera.ViewportSize
					line(player.Name .. "@Roblox", C.terminalAccent)
					line(string.rep("-", #player.Name + 7))
					line("OS: macOS Tahoe 26.1 (Roblox)")
					line("Host: Roblox " .. version())
					line("Shell: zsh (Luau)")
					line(string.format("Resolution: %dx%d", math.floor(viewport.X), math.floor(viewport.Y)))
					line(string.format("Memory: %d MB", math.floor(game:GetService("Stats"):GetTotalMemoryUsageMb())))
					line("Players: " .. #Players:GetPlayers())
				end
				function commands.exit()
					win.close()
				end

				local function runLuau(source)
					-- Try it as an expression first, so `workspace.Gravity` prints a value
					local fn = loadstring("return " .. source)
					if not fn then
						local compileError
						fn, compileError = loadstring(source)
						if not fn then
							line(tostring(compileError), C.terminalError)
							return
						end
					end
					local env = setmetatable({
						print = function(...)
							line(joinArgs(...))
						end,
						warn = function(...)
							line(joinArgs(...), Color3.fromRGB(255, 200, 90))
						end,
					}, {__index = getfenv(0)})
					pcall(setfenv, fn, env)
					local results = table.pack(pcall(fn))
					if not results[1] then
						line(tostring(results[2]), C.terminalError)
					elseif results.n > 1 then
						local parts = {}
						for i = 2, results.n do
							table.insert(parts, tostring(results[i]))
						end
						line(table.concat(parts, "  "))
					end
				end

				local history, historyIndex = {}, 1
				local function submit(value)
					line(promptText() .. " " .. value, C.terminalText)
					local trimmed = value:match("^%s*(.-)%s*$")
					if trimmed == "" then
						return
					end
					table.insert(history, trimmed)
					historyIndex = #history + 1
					local name, rest = trimmed:match("^(%S+)%s*(.*)$")
					local handler = commands[name]
					if handler then
						local argv = {}
						for arg in rest:gmatch("%S+") do
							table.insert(argv, arg)
						end
						local ran, err = pcall(handler, argv, rest)
						if not ran then
							line(tostring(err), C.terminalError)
						end
					else
						runLuau(trimmed)
					end
				end

				-- For Ask (after the user allowed it): runs a line as if it were
				-- typed, and returns what it printed (and whether it finished
				-- within `seconds`; anything still running carries on)
				win.terminal = {}
				function win.terminal.run(command, seconds)
					local printed = {}
					capture = printed
					local finished = false
					task.spawn(function()
						submit(command)
						finished = true
					end)
					local deadline = os.clock() + (seconds or 15)
					while not finished and os.clock() < deadline and not win.closed do
						task.wait()
					end
					if capture == printed then
						capture = nil
					end
					table.remove(printed, 1) -- (the prompt line with the command)
					scroller.CanvasPosition = Vector2.new(0, scroller.AbsoluteCanvasSize.Y)
					return table.concat(printed, "\n"), finished
				end

				input.FocusLost:Connect(function(enterPressed)
					if not enterPressed then
						return
					end
					local value = input.Text
					input.Text = ""
					submit(value)
					task.defer(function()
						if not win.closed then
							input:CaptureFocus()
							scroller.CanvasPosition = Vector2.new(0, scroller.AbsoluteCanvasSize.Y)
						end
					end)
				end)
				-- Up/down arrows: command history
				table.insert(win.cleanup, UserInputService.InputBegan:Connect(function(key)
					if not input:IsFocused() then
						return
					end
					if key.KeyCode == Enum.KeyCode.Up and historyIndex > 1 then
						historyIndex -= 1
					elseif key.KeyCode == Enum.KeyCode.Down and historyIndex <= #history then
						historyIndex += 1
					else
						return
					end
					input.Text = history[historyIndex] or ""
					input.CursorPosition = #input.Text + 1
				end))
				scroller.InputBegan:Connect(function(event)
					if event.UserInputType == Enum.UserInputType.MouseButton1 then
						input:CaptureFocus()
					end
				end)

				line("Last login: " .. DateTime.now():FormatLocalTime("ddd MMM D HH:mm:ss", "en-us") .. " on ttys000")
				line("Type help for commands. Anything else runs as Luau.", C.inkSoft)
				task.defer(function()
					input:CaptureFocus()
				end)
			end,
		})
	end

	-- ---------- Music ----------
	-- A library made of folders: coolui_music is the library, every folder in
	-- it is a category (lofi, fun, dance…), and a category can hold more
	-- categories, as deep as you like. Songs are the mp3, ogg and wav files in
	-- them. A category's info.json says how it looks (every key is optional,
	-- and a folder without one is still a category):
	--   {
	--     "title": "Lofi",                 shown instead of the folder's name
	--     "description": "Slow beats to study to.",
	--     "image": "cover.png",            a picture in the folder, a workspace path,
	--                                      an rbxassetid:// id or an https:// link
	--                                      (cover.png or cover.jpg is found by itself)
	--     "color": "#8E5CF7",              the cover's color when there's no picture
	--     "artist": "Various Artists",     the songs' artist, unless a song says
	--     "genre": "Hip-Hop", "year": 2026,
	--     "shuffle": true,                 Play shuffles
	--     "volume": 0.8,                   0 to 1 (2 at most)
	--     "songs": {"rain.mp3": {"title": "Rain", "artist": "Someone", "image": "rain.png", "volume": 0.6}}
	--   }
	-- "songs" can also be a list, [{"file": "rain.mp3", …}, …], which sets the
	-- order. A picture named like a song (rain.png) is that song's cover. The
	-- library is read again every few seconds, so changes show up by themselves.
	-- The repo's music folder is downloaded into it at every start and Restart
	-- (see macMusicLibrary).
	do
		local HttpService = game:GetService("HttpService")
		local COVER_FOLDER = MACOS_FOLDER .. "/music_covers"
		local PINK = Color3.fromRGB(250, 45, 85)
		local PALETTE = {
			Color3.fromRGB(250, 45, 85), Color3.fromRGB(142, 92, 247), Color3.fromRGB(10, 140, 250), Color3.fromRGB(255, 140, 20),
			Color3.fromRGB(30, 190, 120), Color3.fromRGB(235, 70, 170), Color3.fromRGB(40, 180, 200),
		}
		local images = {} -- a picture's path or link -> its asset id (false: it can't be had)
		local downloads = {} -- link -> what's waiting for it

		local function hashText(text)
			local hash = 5381
			for i = 1, #text do
				hash = (hash * 33 + string.byte(text, i)) % 4294967296
			end
			return hash
		end

		local function fileExists(path)
			local ok, exists = pcall(isfile, path)
			return ok and exists == true
		end

		local function localImage(path)
			if images[path] ~= nil then
				return images[path] or nil
			end
			local id = false
			if MAC_IMAGE_EXTENSIONS[macExtension(path)] and fileExists(path) then
				local ok, asset = pcall(macCustomAsset, path)
				id = ok and asset or false
			end
			images[path] = id
			return id or nil
		end

		-- Puts an info.json "image" on `label`, now or once it has downloaded
		local function showImage(label, value, folder)
			if type(value) == "number" then
				value = tostring(math.floor(value))
			end
			if type(value) ~= "string" then
				return
			end
			value = value:match("^%s*(.-)%s*$")
			local function show(id)
				if id and label.Parent then
					label.Image = id
					label.Visible = true
				end
			end
			if value == "" then
				return
			elseif value:match("^%d+$") then
				show("rbxassetid://" .. value)
			elseif value:match("^rbx%w*://") then
				show(value)
			elseif value:match("^https?://") then
				-- Downloaded once and kept in coolui_assets/music_covers
				if images[value] ~= nil then
					show(images[value] or nil)
					return
				end
				if downloads[value] then
					table.insert(downloads[value], show)
					return
				end
				local waiting = {show}
				downloads[value] = waiting
				task.spawn(function()
					local id = false
					pcall(function()
						local base = COVER_FOLDER .. "/" .. string.format("%08x", hashText(value))
						local path = if fileExists(base .. ".png") then base .. ".png" elseif fileExists(base .. ".jpg") then base .. ".jpg" else nil
						if not path then
							local data = game:HttpGet(value)
							local kind = if data:sub(1, 4) == "\137PNG" then ".png" elseif data:sub(1, 3) == "\255\216\255" then ".jpg" else nil
							if not kind then
								error("not a PNG or JPEG picture")
							end
							ensureMacFolder()
							if not isfolder(COVER_FOLDER) then
								makefolder(COVER_FOLDER)
							end
							path = base .. kind
							writefile(path, data)
						end
						id = macCustomAsset(path)
					end)
					images[value] = id
					downloads[value] = nil
					for _, callback in ipairs(waiting) do
						callback(id or nil)
					end
				end)
			else
				local relative = value:gsub("\\", "/"):gsub("^%./", "")
				show(localImage(folder .. "/" .. relative) or localImage(relative))
			end
		end

		local function colorOf(value)
			if type(value) == "string" then
				local hex = value:match("^%s*#?(%x%x%x%x%x%x)%s*$")
				if hex then
					return Color3.fromHex(hex)
				end
			elseif type(value) == "table" and tonumber(value[1]) and tonumber(value[2]) and tonumber(value[3]) then
				return Color3.fromRGB(math.clamp(tonumber(value[1]), 0, 255), math.clamp(tonumber(value[2]), 0, 255), math.clamp(tonumber(value[3]), 0, 255))
			end
			return nil
		end

		local function textOf(value)
			if type(value) == "number" then
				return tostring(value)
			elseif type(value) == "string" and value:match("%S") then
				return value:match("^%s*(.-)%s*$")
			end
			return nil
		end

		-- Reads the whole library. Returns its root (the coolui_music folder) and
		-- a fingerprint of everything read, to notice changes by.
		local function readLibrary()
			local seen = {}
			local function read(path, parent, depth)
				local name = path:match("([^/]+)$") or path
				local node = {path = path, name = name, parent = parent, depth = depth, children = {}, songs = {}, info = {}}
				table.insert(seen, path)
				local infoPath = path .. "/info.json"
				if fileExists(infoPath) then
					node.hasInfo = true
					local okRead, raw = pcall(readfile, infoPath)
					raw = if okRead and type(raw) == "string" then raw else ""
					table.insert(seen, raw)
					local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
					if ok and type(decoded) == "table" then
						node.info = decoded
					elseif raw:match("%S") then
						node.problem = "It isn't valid JSON, so it's being skipped. Look for a missing comma, quote or bracket."
					end
				end
				local info = node.info
				node.title = textOf(info.title) or (if parent then name else "Music")
				node.description = textOf(info.description)
				node.artist = textOf(info.artist) or (parent and parent.artist)
				node.genre = textOf(info.genre)
				node.year = textOf(info.year)
				node.color = colorOf(info.color) or (if parent then PALETTE[hashText(name:lower()) % #PALETTE + 1] else PINK)
				node.shuffle = info.shuffle == true
				local volume = tonumber(info.volume)
				node.volume = if volume then math.clamp(volume, 0, 2) else (parent and parent.volume)

				-- Song details by file name (with or without its extension)
				local details, order = {}, {}
				if type(info.songs) == "table" then
					if #info.songs > 0 then
						for i, entry in ipairs(info.songs) do
							local file = if type(entry) == "table" then entry.file elseif type(entry) == "string" then entry else nil
							if type(file) == "string" then
								order[file:lower()] = i
								if type(entry) == "table" then
									details[file:lower()] = entry
								end
							end
						end
					else
						for file, entry in pairs(info.songs) do
							if type(file) == "string" and type(entry) == "table" then
								details[file:lower()] = entry
							end
						end
					end
				end

				local okList, entries = pcall(macListFolder, path)
				entries = if okList then entries else {}
				local pictures, files = {}, {}
				for _, entry in ipairs(entries) do
					table.insert(seen, entry.path)
					if not entry.folder then
						files[entry.name:lower()] = entry.name
						if MAC_IMAGE_EXTENSIONS[macExtension(entry.name)] then
							pictures[entry.name:lower()] = entry.name
						end
					end
				end
				-- (a picture file that isn't there falls back to cover.png or cover.jpg;
				-- "cover" works the same as "image")
				local image = if info.image ~= nil then info.image else info.cover
				if type(image) == "string" and not image:match("^%s*https?://") and not image:match("^%s*rbx%w*://") and not image:match("^%s*%d+%s*$") then
					local relative = image:match("^%s*(.-)%s*$"):gsub("\\", "/"):gsub("^%./", "")
					if relative == "" or not (fileExists(path .. "/" .. relative) or fileExists(relative)) then
						image = nil
					end
				end
				node.image = if image ~= nil then image
					else pictures["cover.png"] or pictures["cover.jpg"] or pictures["cover.jpeg"] or pictures["folder.png"] or pictures["folder.jpg"]
				-- (the listening image: behind the lyrics while a song plays)
				node.listening = info.listening
				for _, entry in ipairs(entries) do
					if entry.folder then
						if depth < 12 then
							table.insert(node.children, read(entry.path, node, depth + 1))
						end
					elseif MAC_AUDIO_EXTENSIONS[macExtension(entry.name)] or (macExtension(entry.name) == "sound" and macSoundId(entry.path)) then
						local key = entry.name:lower()
						local bare = key:gsub("%.%w+$", "")
						local detail = details[key] or details[bare] or {}
						local songVolume = tonumber(detail.volume)
						-- Its lyrics: info.json's "lyrics", or a file named like it (Lyric
						-- Studio writes "<song>.lyrics.json")
						local lyrics = nil
						if type(detail.lyrics) == "string" and detail.lyrics:match("%S") then
							local relative = detail.lyrics:match("^%s*(.-)%s*$"):gsub("\\", "/"):gsub("^%./", "")
							lyrics = if fileExists(path .. "/" .. relative) then path .. "/" .. relative elseif fileExists(relative) then relative else nil
						end
						if not lyrics then
							local found = files[bare .. ".lyrics.json"] or (if bare ~= "info" then files[bare .. ".json"] else nil)
								or files[bare .. ".lrc"] or files[bare .. ".lyrics.txt"] or files[bare .. ".txt"]
							lyrics = if found then path .. "/" .. found else nil
						end
						local soundId = if macExtension(entry.name) == "sound" then macSoundId(entry.path) else nil
						table.insert(node.songs, {
							path = entry.path, file = entry.name, category = node,
							sound = if soundId then "rbxassetid://" .. soundId else nil, soundId = soundId,
							title = textOf(detail.title) or (entry.name:gsub("%.%w+$", "")),
							artist = textOf(detail.artist) or node.artist,
							image = detail.image or detail.cover or pictures[bare .. ".png"] or pictures[bare .. ".jpg"] or pictures[bare .. ".jpeg"],
							listening = detail.listening,
							volume = if songVolume then math.clamp(songVolume, 0, 2) else nil,
							order = order[key] or order[bare] or math.huge,
							lyrics = lyrics,
						})
					end
				end
				table.sort(node.songs, function(a, b)
					if a.order ~= b.order then
						return a.order < b.order
					end
					return a.file:lower() < b.file:lower()
				end)
				table.sort(node.children, function(a, b)
					return a.title:lower() < b.title:lower()
				end)
				return node
			end
			pcall(function()
				if not isfolder(MUSIC_FOLDER) then
					makefolder(MUSIC_FOLDER)
				end
			end)
			local root = read(MUSIC_FOLDER, nil, 0)
			return root, table.concat(seen, "\n")
		end

		-- Every song in a category and the categories inside it
		local function songsUnder(node, into)
			into = into or {}
			for _, song in ipairs(node.songs) do
				table.insert(into, song)
			end
			for _, child in ipairs(node.children) do
				songsUnder(child, into)
			end
			return into
		end

		local function eachCategory(node, callback)
			for _, child in ipairs(node.children) do
				callback(child)
				eachCategory(child, callback)
			end
		end

		-- A new category's info.json
		local function infoTemplate(title, description, color, genre)
			local function quoted(text)
				return HttpService:JSONEncode(text)
			end
			return table.concat({
				"{",
				'  "title": ' .. quoted(title) .. ",",
				'  "description": ' .. quoted(description) .. ",",
				'  "image": "cover.png",',
				'  "color": "' .. color .. '",',
				'  "artist": "",',
				'  "genre": ' .. quoted(genre) .. ",",
				'  "shuffle": false,',
				'  "songs": {',
				'    "example.mp3": {"title": "Example Song", "artist": "Someone"}',
				"  }",
				"}",
				"",
			}, "\n")
		end

		local function clockText(seconds)
			seconds = math.max(0, math.floor(seconds))
			return string.format("%d:%02d", seconds // 60, seconds % 60)
		end

		-- A song's lyrics file, read into {synced, lines = {{text, start, finish,
		-- gap}}, credit}. Understands Lyric Studio's / lyricsync's JSON (the
		-- Roblox lyrics document: "Lyrics" entries with Line, TimeStart and
		-- TimeEnd, blank GAP lines and the CERTIFICATION credit), .lrc files
		-- ([01:23.45] a line) and plain text (unsynced). Returns nil and why if
		-- it can't be read.
		local lyricsCache = {} -- path -> {raw, lyrics}
		local function readLyrics(path)
			local okRead, raw = pcall(readfile, path)
			if not okRead or type(raw) ~= "string" then
				return nil, "The lyrics file couldn't be read."
			end
			local cached = lyricsCache[path]
			if cached and cached.raw == raw then
				return cached.lyrics
			end
			local lines, credit, synced = {}, nil, true
			local extension = macExtension(path)
			if extension == "json" then
				local ok, document = pcall(HttpService.JSONDecode, HttpService, raw)
				if not ok or type(document) ~= "table" then
					return nil, "The lyrics file isn't valid JSON."
				end
				local entries = if type(document.Lyrics) == "table" then document.Lyrics elseif type(document.lyrics) == "table" then document.lyrics else document
				synced = document.Unsynced ~= true
				for _, entry in ipairs(entries) do
					if type(entry) == "string" then
						table.insert(lines, {text = entry})
					elseif type(entry) == "table" then
						local text = entry.Line or entry.line or entry.text
						if type(text) == "string" then
							if entry.Id == "CERTIFICATION" then
								credit = text:gsub("\n", "  ·  ")
							else
								table.insert(lines, {
									text = text, start = tonumber(entry.TimeStart or entry.start or entry.time),
									finish = tonumber(entry.TimeEnd or entry.finish),
								})
							end
						end
					end
				end
			elseif extension == "lrc" then
				for line in raw:gmatch("[^\r\n]+") do
					local text = line:gsub("%[[^%]]*%]", ""):match("^%s*(.-)%s*$")
					for minutes, seconds in line:gmatch("%[(%d+):(%d+%.?%d*)%]") do
						table.insert(lines, {text = text, start = tonumber(minutes) * 60 + tonumber(seconds)})
					end
				end
				table.sort(lines, function(a, b)
					return a.start < b.start
				end)
			else
				-- Plain text: a line each (# comments and [Chorus] markers skipped)
				synced = false
				for line in (raw .. "\n"):gmatch("([^\r\n]*)\r?\n") do
					if not line:match("^%s*#") and not line:match("^%s*%[[^%]]*%]%s*$") then
						local text = line:match("^%s*(.-)%s*$")
						if text ~= "" or (#lines > 0 and lines[#lines].text ~= "") then
							table.insert(lines, {text = text})
						end
					end
				end
				while #lines > 0 and lines[#lines].text == "" do
					table.remove(lines)
				end
			end
			for i, line in ipairs(lines) do
				line.gap = not line.text:match("%S")
				if not line.start then
					synced = false
				end
				line.finish = line.finish or (lines[i + 1] and lines[i + 1].start) or math.huge
			end
			local lyrics = {synced = synced and #lines > 0, lines = lines, credit = credit}
			lyricsCache[path] = {raw = raw, lyrics = lyrics}
			return lyrics
		end

		-- ---- What Masters sees of the library (Music's Masters style) ----
		-- Every song gets a negative id (Roblox's are positive), the same one for
		-- the whole server; each category with songs is a station and a row.
		local bridge = macMasters.bridge()
		-- A picture as a content id right now (a link counts once it's downloaded)
		local function assetFor(value, folder)
			if type(value) == "number" then
				return "rbxassetid://" .. math.floor(value)
			end
			if type(value) ~= "string" then
				return nil
			end
			value = value:match("^%s*(.-)%s*$")
			if value == "" then
				return nil
			elseif value:match("^%d+$") then
				return "rbxassetid://" .. value
			elseif value:match("^rbx%w*://") then
				return value
			elseif value:match("^https?://") then
				return images[value] or nil
			end
			local relative = value:gsub("\\", "/"):gsub("^%./", "")
			return localImage(folder .. "/" .. relative) or localImage(relative)
		end
		-- A song's listening image (or the nearest category's), as an asset id
		local function listeningAsset(song, node)
			if song.listening ~= nil then
				local asset = assetFor(song.listening, node.path)
				if asset then
					return asset
				end
			end
			while node do
				if node.listening ~= nil then
					local asset = assetFor(node.listening, node.path)
					if asset then
						return asset
					end
				end
				node = node.parent
			end
			return nil
		end
		-- Listening images on or off (macOS's setting, on unless switched off):
		-- Music's lyrics and Masters' Now Playing both follow it
		bridge.listeners = bridge.listeners or {}
		function bridge.listeningOn()
			return macSettings.listeningImages ~= false
		end
		function bridge.setListening(on)
			macSettings.listeningImages = on == true
			saveMacSettings()
			for _, fn in ipairs(table.clone(bridge.listeners)) do
				task.spawn(fn)
			end
			if bridge.repaintListening then
				bridge.repaintListening()
			end
			if bridge.paintListeningSwitch then
				bridge.paintListeningSwitch()
			end
		end
		function bridge.listeningFor(id)
			local song = bridge.listeningOn() and tonumber(id) and bridge.snapshot.songs[tonumber(id)]
			return song and song.listening or nil
		end
		local function updateBridge(root)
			local songs, categories = {}, {}
			local function add(node)
				local ids = {}
				local cover = if node.image ~= nil then assetFor(node.image, node.path) else nil
				for _, song in ipairs(node.songs) do
					local id = bridge.ids[song.path]
					if not id then
						bridge.nextId -= 1
						id = bridge.nextId
						bridge.ids[song.path] = id
					end
					table.insert(ids, id)
					songs[id] = {
						path = song.path, title = song.title, artist = song.artist,
						category = if node.parent then node.title else "Music", lyrics = song.lyrics,
						duration = bridge.durations[song.path],
						cover = (if song.image ~= nil then assetFor(song.image, node.path) else nil) or cover,
						listening = listeningAsset(song, node),
					}
				end
				if #ids > 0 then
					table.insert(categories, {title = node.title, songs = ids, cover = cover, description = node.description})
				end
			end
			add(root)
			eachCategory(root, add)
			bridge.snapshot = {songs = songs, categories = categories}
			-- Lengths, found by loading each song once (quietly, one at a time)
			if not bridge.measuring then
				bridge.measuring = true
				task.spawn(function()
					for _, song in pairs(songs) do
						if not bridge.durations[song.path] then
							local ok, asset = pcall(macSongAsset, song)
							if ok then
								local probe = Instance.new("Sound")
								probe.Volume = 0
								probe.SoundId = asset
								probe.Parent = game:GetService("SoundService")
								local started = os.clock()
								repeat
									task.wait(0.1)
								until probe.TimeLength > 0 or os.clock() - started > 4
								if probe.TimeLength > 0 then
									bridge.durations[song.path] = probe.TimeLength
									song.duration = probe.TimeLength
								end
								probe:Destroy()
							end
						end
					end
					bridge.measuring = false
				end)
			end
		end
		-- A song's lyrics as the Roblox lyrics document Masters reads
		bridge.lyrics = function(id)
			local song = bridge.snapshot.songs[id]
			local lyrics = song and song.lyrics and readLyrics(song.lyrics)
			if not lyrics then
				return nil
			end
			local entries, last = {}, 0
			for i, line in ipairs(lyrics.lines) do
				local start = line.start or 0
				local finish = if line.finish and line.finish ~= math.huge then line.finish else start + 5
				last = math.max(last, finish)
				table.insert(entries, {
					Line = line.text, TimeStart = start, TimeEnd = finish, RightAligned = false, Adlibs = {},
					Id = if line.gap then "GAP_" .. i else "L" .. i,
				})
			end
			if lyrics.credit then
				table.insert(entries, {
					Line = (lyrics.credit:gsub("  ·  ", "\n")), TimeStart = last, TimeEnd = last + 30,
					RightAligned = false, Adlibs = {}, Id = "CERTIFICATION",
				})
			end
			return {SoundId = id, Unsynced = not lyrics.synced, Lyrics = entries}
		end

		appBuilders.music = function(args)
			local sidebarWidth = 214
			openWindow({
				app = "music", title = "", menuName = "Music", width = 920, height = 600, minWidth = 720, minHeight = 420,
				sidebarWidth = sidebarWidth, background = C.window,
				build = function(win)
					win.frame.Name = "Music"
					local body, sidebar, content = win.body, win.sidebar, win.content
					local sound = macNew("Sound", {Name = "coolui_mac_music", Volume = 0.8, Parent = game:GetService("SoundService")})
					table.insert(win.cleanup, function()
						sound:Destroy()
					end)

					local library, fingerprint = readLibrary()
					updateBridge(library)
					local page = {kind = "home"}
					local expanded = {[library.path:lower()] = true}
					local queue, queueIndex, current = {}, 0, nil
					local listed = {} -- the songs on the page showing (Play with nothing queued plays these)
					local listedShuffle = false
					local songRows = {}
					local showPage, paintTree, refreshLyrics

					local function findNode(path)
						path = path:gsub("\\", "/"):gsub("/+$", ""):lower()
						local function search(node)
							if node.path:lower() == path then
								return node
							end
							for _, child in ipairs(node.children) do
								local found = search(child)
								if found then
									return found
								end
							end
							return nil
						end
						return search(library)
					end

					local function hover(button, isOn)
						button.MouseEnter:Connect(function()
							if not (isOn and isOn()) then
								button.BackgroundTransparency = 0.93
							end
						end)
						button.MouseLeave:Connect(function()
							if not (isOn and isOn()) then
								button.BackgroundTransparency = 1
							end
						end)
					end

					-- A cover: the picture if there is one, over a gradient in the
					-- category's color with its first letter
					local function makeCover(parent, node, size, radius, props, song)
						local cover = macNew("Frame", {Size = UDim2.fromOffset(size, size), BackgroundColor3 = white, BorderSizePixel = 0, Parent = parent})
						for key, value in pairs(props or {}) do
							cover[key] = value
						end
						macCorner(cover, radius)
						local color = if node then node.color else PINK
						macNew("UIGradient", {Rotation = 45, Color = ColorSequence.new(color:Lerp(white, 0.3), color), Parent = cover})
						if node and node.parent then
							macLabel(cover, (node.title:match("[%w]") or "?"):upper(), math.max(9, math.round(size * 0.46)), Enum.FontWeight.Bold, white, {
								Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 0.08,
							})
						else
							macImage(cover, I.music, math.round(size * 0.5), white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5)})
						end
						-- The category's picture, and over it the song's own (if it loads)
						local function art(zIndex)
							local label = macNew("ImageLabel", {
								BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop, Visible = false, ZIndex = zIndex, Parent = cover,
							})
							macCorner(label, radius)
							return label
						end
						if node and node.image ~= nil then
							showImage(art(2), node.image, node.path)
						end
						if song and song.image ~= nil and song.category then
							showImage(art(3), song.image, song.category.path)
						end
						return cover
					end
					-- A song's listening image (or the nearest category's) and the
					-- folder it's named from; nil if there's none
					local function listeningOf(song)
						if not song then
							return nil
						end
						if song.listening ~= nil and song.category then
							return song.listening, song.category.path
						end
						local node = song.category
						while node do
							if node.listening ~= nil then
								return node.listening, node.path
							end
							node = node.parent
						end
						return nil
					end

					-- ---- The player, in the title bar ----
					local x0 = sidebarWidth + 22
					local function barButton(icon, size, x)
						local button = macButton(body, {
							AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, 26), Size = UDim2.fromOffset(32, 32),
							BackgroundColor3 = C.line, ZIndex = 3,
						})
						macCorner(button, 8)
						local image = macImage(button, icon, size, C.ink, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5)})
						hover(button)
						return button, image
					end
					local prevButton = barButton(I.skipBack, 17, x0 + 16)
					local playButton, playIcon = barButton(I.play, 21, x0 + 52)
					local nextButton = barButton(I.skipForward, 17, x0 + 88)
					local lcdX = x0 + 118
					-- Lyrics (the speech bubble at the right end)
					local lyricsButton = macButton(body, {
						AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0, 26), Size = UDim2.fromOffset(32, 32),
						BackgroundColor3 = C.line, ZIndex = 3,
					})
					macCorner(lyricsButton, 8)
					local lyricsIcon = macImage(lyricsButton, I.chat, 17, C.ink, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5)})
					local lyricsOpen = false
					hover(lyricsButton, function()
						return lyricsOpen
					end)

					-- The style (a pill left of Lyrics, with a menu): macOS (this
					-- app), Masters (the Masters player, with the Mac's songs too) or
					-- Masters lyrics (this app, with Masters' lyrics view)
					local STYLES = {
						{key = "macos", name = "macOS"},
						{key = "masters", name = "Masters"},
						{key = "masters_lyrics", name = "Masters lyrics"},
					}
					local function styleName(key)
						for _, style in ipairs(STYLES) do
							if style.key == key then
								return style.name
							end
						end
						return "macOS"
					end
					local styleButton = macButton(body, {
						AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -54, 0, 26), Size = UDim2.fromOffset(118, 28),
						BackgroundColor3 = C.line, BackgroundTransparency = 0.92, ZIndex = 3,
					})
					macCorner(styleButton, 8)
					local styleLabel = macLabel(styleButton, "macOS", 12, Enum.FontWeight.SemiBold, C.ink, {
						Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -30, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
					})
					macImage(styleButton, I.forward, 11, C.inkSoft, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -9, 0.5, 0), Rotation = 90})
					styleButton.MouseEnter:Connect(function()
						styleButton.BackgroundTransparency = 0.86
					end)
					styleButton.MouseLeave:Connect(function()
						styleButton.BackgroundTransparency = 0.92
					end)
					local styleCatcher = macButton(body, {Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 29})
					local styleMenu = macNew("Frame", {
						AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -54, 0, 44), Size = UDim2.fromOffset(196, 8 + #STYLES * 30 + 41),
						BackgroundColor3 = C.menu, BorderSizePixel = 0, Visible = false, ZIndex = 30, Parent = body,
					})
					macCorner(styleMenu, 10)
					macStroke(styleMenu, C.line, 0.86, 1)
					local styleRows = {}
					local applyStyle -- (below, once everything it switches exists)
					for i, style in ipairs(STYLES) do
						local row = macButton(styleMenu, {
							Position = UDim2.fromOffset(4, 4 + (i - 1) * 30), Size = UDim2.new(1, -8, 0, 28),
							BackgroundColor3 = C.accent, ZIndex = 31,
						})
						macCorner(row, 6)
						local check = macImage(row, I.check, 13, C.ink, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), ZIndex = 32})
						local label = macLabel(row, style.name, 13, Enum.FontWeight.Medium, C.ink, {
							Position = UDim2.fromOffset(28, 0), Size = UDim2.new(1, -32, 1, 0), ZIndex = 32,
						})
						row.MouseEnter:Connect(function()
							row.BackgroundTransparency = 0
							label.TextColor3 = white
							check.ImageColor3 = white
						end)
						row.MouseLeave:Connect(function()
							row.BackgroundTransparency = 1
							label.TextColor3 = C.ink
							check.ImageColor3 = C.ink
						end)
						row.MouseButton1Click:Connect(function()
							styleMenu.Visible = false
							styleCatcher.Visible = false
							applyStyle(style.key)
						end)
						styleRows[style.key] = {row = row, check = check}
					end
					-- Under the styles: Listening Images, on or off (every style follows it)
					local listeningTop = 4 + #STYLES * 30
					macNew("Frame", {
						BackgroundColor3 = C.line, BackgroundTransparency = 0.88, BorderSizePixel = 0,
						Position = UDim2.new(0, 12, 0, listeningTop + 5), Size = UDim2.new(1, -24, 0, 1), ZIndex = 31, Parent = styleMenu,
					})
					local listeningRow = macButton(styleMenu, {
						Position = UDim2.fromOffset(4, listeningTop + 11), Size = UDim2.new(1, -8, 0, 28),
						BackgroundColor3 = C.accent, ZIndex = 31,
					})
					macCorner(listeningRow, 6)
					local listeningCheck = macImage(listeningRow, I.check, 13, C.ink, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), ZIndex = 32})
					local listeningLabel = macLabel(listeningRow, "Listening Images", 13, Enum.FontWeight.Medium, C.ink, {
						Position = UDim2.fromOffset(28, 0), Size = UDim2.new(1, -32, 1, 0), ZIndex = 32,
					})
					listeningRow.MouseEnter:Connect(function()
						listeningRow.BackgroundTransparency = 0
						listeningLabel.TextColor3 = white
						listeningCheck.ImageColor3 = white
					end)
					listeningRow.MouseLeave:Connect(function()
						listeningRow.BackgroundTransparency = 1
						listeningLabel.TextColor3 = C.ink
						listeningCheck.ImageColor3 = C.ink
					end)
					local function closeStyleMenu()
						styleMenu.Visible = false
						styleCatcher.Visible = false
					end
					styleCatcher.MouseButton1Click:Connect(closeStyleMenu)
					styleButton.MouseButton1Click:Connect(function()
						local open = not styleMenu.Visible
						for key, entry in pairs(styleRows) do
							entry.check.Visible = key == (macSettings.musicMode or "macos")
							entry.row.BackgroundTransparency = 1
						end
						listeningCheck.Visible = macSettings.listeningImages ~= false
						listeningRow.BackgroundTransparency = 1
						styleMenu.Visible = open
						styleCatcher.Visible = open
					end)

					-- Masters (the whole window below the title bar) and its title
					local mastersTitle = macLabel(body, "Masters", 14, Enum.FontWeight.SemiBold, C.ink, {
						Position = UDim2.fromOffset(92, 0), Size = UDim2.fromOffset(200, 52), Visible = false, ZIndex = 3,
					})
					local mastersHolder = macNew("Frame", {
						Position = UDim2.fromOffset(6, 50), Size = UDim2.new(1, -12, 1, -56), BackgroundColor3 = Color3.fromRGB(14, 14, 17),
						BorderSizePixel = 0, Visible = false, ZIndex = 4, Parent = body,
					})
					macCorner(mastersHolder, 14)
					local mastersStatus = macLabel(mastersHolder, "", 15, Enum.FontWeight.Medium, white, {
						AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -80, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
						RichText = true, Visible = false,
					})

					local lcd = macNew("Frame", {
						Position = UDim2.fromOffset(lcdX, 5), Size = UDim2.new(1, -(lcdX + 58 + 124), 0, 42), BackgroundColor3 = C.line,
						BackgroundTransparency = 0.955, BorderSizePixel = 0, ZIndex = 3, Parent = body,
					})
					macCorner(lcd, 9)
					macStroke(lcd, C.line, 0.9, 1)
					macNew("UISizeConstraint", {MaxSize = Vector2.new(560, 42), Parent = lcd})
					local lcdArt = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(5, 5), Size = UDim2.fromOffset(32, 32), Parent = lcd})
					local lcdTitle = macLabel(lcd, "Music", 13, Enum.FontWeight.SemiBold, C.ink, {
						Position = UDim2.fromOffset(46, 4), Size = UDim2.new(1, -142, 0, 17), TextTruncate = Enum.TextTruncate.AtEnd,
					})
					local lcdSub = macLabel(lcd, "Not Playing", 11, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(46, 20), Size = UDim2.new(1, -142, 0, 13), TextTruncate = Enum.TextTruncate.AtEnd,
					})
					local lcdTime = macLabel(lcd, "", 11, Enum.FontWeight.Medium, C.inkSoft, {
						AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(90, 14),
						TextXAlignment = Enum.TextXAlignment.Right,
					})
					-- (click it to jump)
					local seek = macButton(lcd, {Position = UDim2.new(0, 46, 1, -10), Size = UDim2.new(1, -56, 0, 9)})
					local seekTrack = macNew("Frame", {
						AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 3),
						BackgroundColor3 = C.track, BorderSizePixel = 0, Parent = seek,
					})
					macCorner(seekTrack, UDim.new(1, 0))
					local seekFill = macNew("Frame", {BackgroundColor3 = C.trackFill, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = seekTrack})
					macCorner(seekFill, UDim.new(1, 0))

					local function paintPlayer()
						lcdArt:ClearAllChildren()
						if current then
							makeCover(lcdArt, if current.category and current.category.parent then current.category else nil, 32, 6, {}, current)
							lcdTitle.Text = current.title
							local parts = {}
							if current.artist then
								table.insert(parts, current.artist)
							end
							if current.category and current.category.parent then
								table.insert(parts, current.category.title)
							end
							lcdSub.Text = if #parts > 0 then table.concat(parts, " — ") else "coolui"
						else
							makeCover(lcdArt, nil, 32, 6, {})
							lcdTitle.Text = "Music"
							lcdSub.Text = "Not Playing"
						end
					end
					paintPlayer()

					local playingSpeakers = {}
					local function paintSongRows()
						table.clear(playingSpeakers)
						for _, row in ipairs(songRows) do
							local on = current ~= nil and row.song.path == current.path
							row.title.TextColor3 = if on then C.accent else C.ink
							row.number.Visible = not on
							row.speaker.Visible = on
							if on then
								table.insert(playingSpeakers, row.speaker)
							end
						end
					end

					local function play(i)
						local song = queue[i]
						if not song then
							return false
						end
						local ok, id = pcall(macSongAsset, song)
						if not ok then
							lcdTitle.Text = "Can't play " .. song.title
							lcdSub.Text = "The file couldn't be loaded"
							return false
						end
						queueIndex, current = i, song
						sound:Stop()
						sound.SoundId = id
						sound.Volume = song.volume or (song.category and song.category.volume) or 0.8
						sound.TimePosition = 0
						sound:Play()
						paintPlayer()
						paintSongRows()
						if refreshLyrics then
							refreshLyrics()
						end
						return true
					end

					-- Plays `songs` from `start`; shuffled, `start` still goes first
					local function playSongs(songs, start, shuffle)
						if #songs == 0 then
							return
						end
						if shuffle then
							local first = songs[start or 0]
							queue = table.clone(songs)
							for i = #queue, 2, -1 do
								local j = math.random(i)
								queue[i], queue[j] = queue[j], queue[i]
							end
							if first then
								table.remove(queue, table.find(queue, first))
								table.insert(queue, 1, first)
							end
							play(1)
						else
							queue = table.clone(songs)
							play(start or 1)
						end
					end

					local function step(direction)
						if #queue == 0 then
							playSongs(listed, 1, listedShuffle)
							return
						end
						if direction < 0 and sound.TimePosition > 3 then
							sound.TimePosition = 0
							return
						end
						play((queueIndex - 1 + direction) % #queue + 1)
					end

					playButton.MouseButton1Click:Connect(function()
						if sound.IsPlaying then
							sound:Pause()
						elseif current then
							sound:Resume()
						else
							playSongs(listed, 1, listedShuffle)
						end
					end)
					prevButton.MouseButton1Click:Connect(function()
						step(-1)
					end)
					nextButton.MouseButton1Click:Connect(function()
						step(1)
					end)
					sound.Ended:Connect(function()
						step(1)
					end)
					seek.MouseButton1Down:Connect(function(x)
						if sound.TimeLength > 0 then
							local fraction = math.clamp((x - seek.AbsolutePosition.X) / seek.AbsoluteSize.X, 0, 1)
							sound.TimePosition = fraction * sound.TimeLength
						end
					end)
					task.spawn(function()
						while not win.closed do
							local length = sound.TimeLength
							seekFill.Size = UDim2.fromScale(if length > 0 then math.clamp(sound.TimePosition / length, 0, 1) else 0, 1)
							lcdTime.Text = if current and length > 0 then clockText(sound.TimePosition) .. " / " .. clockText(length) else ""
							playIcon.Image = if sound.IsPlaying then I.pause else I.play
							for _, speaker in ipairs(playingSpeakers) do
								speaker.ImageTransparency = if sound.IsPlaying then 0 else 0.5
							end
							task.wait(0.2)
						end
					end)

					-- ---- The sidebar: Songs, and the tree of categories ----
					local tree = macNew("ScrollingFrame", {
						BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(6, 46), Size = UDim2.new(1, -12, 1, -46 - 82),
						CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4,
						ScrollBarImageColor3 = C.line, ScrollBarImageTransparency = 0.6, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = sidebar,
					})
					macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1), Parent = tree})
					local treeItems = {}

					local function pageKey()
						return if page.kind == "category" then page.path:lower() else page.kind
					end

					function paintTree()
						for _, item in ipairs(treeItems) do
							item:Destroy()
						end
						table.clear(treeItems)
						local order = 0
						local function heading(text)
							order += 1
							local label = macLabel(tree, text, 11, Enum.FontWeight.SemiBold, C.inkSoft, {
								Size = UDim2.new(1, 0, 0, 28), LayoutOrder = order, TextYAlignment = Enum.TextYAlignment.Bottom,
							})
							macNew("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingBottom = UDim.new(0, 6), Parent = label})
							table.insert(treeItems, label)
						end
						local function row(depth, title, node, kind)
							order += 1
							local key = if node then node.path:lower() else kind
							local on = key == pageKey()
							local hasChildren = node ~= nil and #node.children > 0
							local button = macButton(tree, {
								Size = UDim2.new(1, -2, 0, 28), LayoutOrder = order, BackgroundTransparency = if on then 0 else 1,
								BackgroundColor3 = if on then C.accent else C.line,
							})
							macCorner(button, 7)
							if not on then
								hover(button)
							end
							local ink = if on then white else C.ink
							local x = 6 + depth * 14
							if hasChildren then
								local toggle = macButton(button, {Position = UDim2.fromOffset(x, 4), Size = UDim2.fromOffset(16, 20)})
								macImage(toggle, I.forward, 12, if on then white else C.inkSoft, {
									AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = if expanded[key] then 90 else 0,
								})
								toggle.MouseButton1Click:Connect(function()
									expanded[key] = not expanded[key]
									paintTree()
								end)
							end
							x += 18
							if node then
								makeCover(button, node, 20, 5, {Position = UDim2.fromOffset(x, 4)})
							else
								macImage(button, I.music, 16, if on then white else C.accent, {Position = UDim2.fromOffset(x + 2, 6)})
							end
							macLabel(button, title, 13, Enum.FontWeight.Medium, ink, {
								Position = UDim2.fromOffset(x + 28, 0), Size = UDim2.new(1, -(x + 34), 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
							})
							button.MouseButton1Click:Connect(function()
								showPage(if node and node.parent then {kind = "category", path = node.path} elseif node then {kind = "home"} else {kind = kind})
							end)
							table.insert(treeItems, button)
						end
						heading("Library")
						row(0, "Songs", nil, "songs")
						heading("Categories")
						-- The library itself is the tree's top ("Music"), so the home page
						-- is its row (the key for that row is "home")
						order += 1
						do
							local key = library.path:lower()
							local on = page.kind == "home"
							local button = macButton(tree, {
								Size = UDim2.new(1, -2, 0, 28), LayoutOrder = order, BackgroundTransparency = if on then 0 else 1,
								BackgroundColor3 = if on then C.accent else C.line,
							})
							macCorner(button, 7)
							if not on then
								hover(button)
							end
							if #library.children > 0 then
								local toggle = macButton(button, {Position = UDim2.fromOffset(6, 4), Size = UDim2.fromOffset(16, 20)})
								macImage(toggle, I.forward, 12, if on then white else C.inkSoft, {
									AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = if expanded[key] then 90 else 0,
								})
								toggle.MouseButton1Click:Connect(function()
									expanded[key] = not expanded[key]
									paintTree()
								end)
							end
							makeCover(button, library, 20, 5, {Position = UDim2.fromOffset(24, 4)})
							macLabel(button, library.title, 13, Enum.FontWeight.Medium, if on then white else C.ink, {
								Position = UDim2.fromOffset(52, 0), Size = UDim2.new(1, -58, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
							})
							button.MouseButton1Click:Connect(function()
								showPage({kind = "home"})
							end)
							table.insert(treeItems, button)
						end
						local function walk(node, depth)
							for _, child in ipairs(node.children) do
								row(depth, child.title, child)
								if #child.children > 0 and expanded[child.path:lower()] then
									walk(child, depth + 1)
								end
							end
						end
						if expanded[library.path:lower()] then
							walk(library, 1)
						end
						if #library.children == 0 then
							order += 1
							local note = macLabel(tree, "No categories yet. Every folder in coolui_music is one.", 12, Enum.FontWeight.Regular, C.inkSoft, {
								Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = order,
							})
							macNew("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), Parent = note})
							table.insert(treeItems, note)
						end
					end

					-- Reads the library again; true if anything changed
					local function reload()
						local ok, newLibrary, newPrint = pcall(readLibrary)
						if not ok or newPrint == fingerprint then
							return false
						end
						library, fingerprint = newLibrary, newPrint
						-- (cleared first, so Masters' copy doesn't keep "no picture" for one
						-- that's only just been saved)
						table.clear(images) -- a picture may have been swapped for another of the same name
						updateBridge(library)
						local byPath = {}
						for _, song in ipairs(songsUnder(library)) do
							byPath[song.path] = song
						end
						local kept = {}
						for _, song in ipairs(queue) do
							if byPath[song.path] then
								table.insert(kept, byPath[song.path])
							end
						end
						queue = kept
						if current and byPath[current.path] then
							current = byPath[current.path]
						end
						queueIndex = if current then table.find(queue, current) or 0 else 0
						paintPlayer()
						return true
					end

					-- Puts a new category in the one showing (or the library) and opens
					-- its info.json in Notes, to name it
					local function newCategory()
						local parentNode = if page.kind == "category" then findNode(page.path) or library else library
						local base = parentNode.path .. "/New Category"
						local path, n = base, 1
						while isfolder(path) do
							n += 1
							path = base .. " " .. n
						end
						local made = pcall(function()
							makefolder(path)
							writefile(path .. "/info.json", infoTemplate("New Category", "What's in this category.", "#5E5CE6", ""))
						end)
						if not made then
							return
						end
						expanded[parentNode.path:lower()] = true
						reload()
						showPage({kind = "category", path = path})
						openApp("notes", {path = path .. "/info.json", newWindow = true})
					end

					local function sidebarAction(icon, text, bottom, onClick)
						local button = macButton(sidebar, {
							AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -bottom), Size = UDim2.new(1, -16, 0, 30),
							BackgroundColor3 = C.line,
						})
						macCorner(button, 8)
						macImage(button, icon, 16, C.inkSoft, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 9, 0.5, 0)})
						macLabel(button, text, 13, Enum.FontWeight.Medium, C.ink, {Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -40, 1, 0)})
						hover(button)
						button.MouseButton1Click:Connect(onClick)
					end
					sidebarAction(I.plus, "New Category", 42, newCategory)
					sidebarAction(I.folder, "Show in Finder", 8, function()
						local node = if page.kind == "category" then findNode(page.path) else nil
						openApp("finder", {path = if node then node.path else MUSIC_FOLDER, newWindow = true})
					end)

					-- ---- The page ----
					local scroller = macNew("ScrollingFrame", {
						BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
						CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5,
						ScrollBarImageColor3 = C.line, ScrollBarImageTransparency = 0.6, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = content,
					})
					macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = scroller})
					macNew("UIPadding", {
						PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 22), Parent = scroller,
					})

					-- ---- Lyrics: over the page, following the song ----
					-- The song's cover on the left, its lines on the right: the one
					-- being sung lights up and scrolls into place, and clicking a line
					-- jumps there. (The lyrics are a file next to the song.)
					local black = Color3.new(0, 0, 0)
					local lyricsPanel = macNew("Frame", {
						Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 1, -12), BackgroundColor3 = white,
						BorderSizePixel = 0, Visible = false, ClipsDescendants = true, Parent = content,
					})
					macCorner(lyricsPanel, 14)
					local lyricsGradient = macNew("UIGradient", {Rotation = 90, Parent = lyricsPanel})
					-- The song's listening image, darkened so the lyrics stay readable
					local lyricsArt = macNew("ImageLabel", {
						BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop, Visible = false, Parent = lyricsPanel,
					})
					local lyricsArtShade = macNew("Frame", {
						BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
						Visible = false, Parent = lyricsPanel,
					})
					lyricsArt:GetPropertyChangedSignal("Visible"):Connect(function()
						lyricsArtShade.Visible = lyricsArt.Visible
					end)
					local lyricsInfo = macNew("Frame", {
						BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 30, 0.5, 0),
						Size = UDim2.fromOffset(210, 300), Parent = lyricsPanel,
					})
					local lyricsList = macNew("ScrollingFrame", {
						BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(268, 0), Size = UDim2.new(1, -290, 1, 0),
						CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 0, ScrollBarImageTransparency = 1,
						ScrollingDirection = Enum.ScrollingDirection.Y, Parent = lyricsPanel,
					})
					macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 16), Parent = lyricsList})
					macNew("UIPadding", {
						PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 120), PaddingBottom = UDim.new(0, 280), Parent = lyricsList,
					})
					local lyricsMessage = macLabel(lyricsPanel, "", 17, Enum.FontWeight.Medium, white, {
						AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 130, 0.5, 0), Size = UDim2.new(1, -330, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
						RichText = true, Visible = false,
					})
					-- (lines ahead, lines already sung, and the line being sung)
					local LINE_AHEAD, LINE_SUNG, LINE_NOW = 0.5, 0.62, 0
					local shownLyrics = {lyrics = nil, rows = {}, active = 0, song = nil, style = nil}

					-- Lyric rows are sized here, not with AutomaticSize: under the
					-- desktop's fractional scale AutomaticSize makes a wrapped line a
					-- hair too short, and Roblox then doesn't draw its last line at all
					-- ("You ban the wrong people, then" with the rest gone). Each row is
					-- measured a little narrower than it is, given a few pixels to
					-- spare, and measured again when the list's width changes.
					local TextService = game:GetService("TextService")
					local measured = {}
					local function textHeight(text, font, size, width)
						local key = table.concat({text, size, width, font.Family, tostring(font.Weight)}, "\0")
						if not measured[key] then
							local params = Instance.new("GetTextBoundsParams")
							params.Text, params.Font, params.Size, params.Width = text, font, size, width
							local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
							-- (a rough guess if Roblox can't measure it)
							measured[key] = if ok then bounds.Y else size * 1.3 * math.max(1, math.ceil(#text * size * 0.55 / width))
						end
						return measured[key]
					end
					-- entries: {label, padX, padY} (the label's own padding); inset: the
					-- list's padding left and right
					local function fitLyricRows(list, entries, inset)
						local width = math.floor(list.AbsoluteSize.X / getScale()) - inset
						if width < 60 then
							return
						end
						for _, entry in ipairs(entries) do
							local label, padX, padY = entry[1], entry[2], entry[3]
							if label.Parent then
								-- (an empty row, an unsynced break, is just a small space)
								local height = if label.Text == "" then label.TextSize else textHeight(label.Text, label.FontFace, label.TextSize, width - padX - 6) + 4
								label.Size = UDim2.new(1, 0, 0, math.ceil(height) + padY)
							end
						end
					end
					-- Fits a list's rows now (it yields while measuring) and whenever
					-- its width changes
					local function keepFitted(list, entries, inset)
						local pending = false
						local function fit()
							if pending then
								return
							end
							pending = true
							task.defer(function()
								pending = false
								fitLyricRows(list, entries, inset)
							end)
						end
						list:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
						return fit
					end
					-- (the macOS style's rows; the list has 12 px either side)
					local lyricEntries = {}
					local refitLyrics = keepFitted(lyricsList, lyricEntries, 24)

					-- ---- Masters lyrics: the same lyrics, Masters' look ----
					-- (Music's "Masters lyrics" style) Lines in Inter that light up as
					-- they're sung with Masters' easing (1 - e^(-rate * dt) each frame),
					-- fading out above and below; breaks shown as three dots that fill
					-- up; and a background made from the cover that breathes with the
					-- music: its brightness, glow and grain follow the song's loudness.
					local INTER = "rbxassetid://12187365364"
					local function mastersStyle()
						return macSettings.musicMode == "masters_lyrics"
					end
					local function ease(rate, dt)
						return 1 - math.exp(-rate * dt)
					end
					local function map(value, fromLow, fromHigh, toLow, toHigh)
						if fromHigh == fromLow then
							return toLow
						end
						return toLow + (value - fromLow) * (toHigh - toLow) / (fromHigh - fromLow)
					end
					local mBack = macNew("CanvasGroup", {
						Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(30, 30, 30), BorderSizePixel = 0,
						Visible = false, ZIndex = 0, Parent = lyricsPanel,
					})
					macCorner(mBack, 14)
					macNew("UIGradient", {Rotation = 90, Color = ColorSequence.new(white, Color3.fromRGB(152, 152, 152)), Parent = mBack})
					-- The cover, blown up so a pixel or two fills the panel: a soft colour
					-- field that drifts slowly from corner to corner
					local mGlow = macNew("CanvasGroup", {
						Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupColor3 = Color3.fromRGB(30, 30, 30), Parent = mBack,
					})
					local mField = macNew("ImageLabel", {
						Size = UDim2.fromOffset(1000, 1000), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Parent = mGlow,
					})
					macNew("UIScale", {Scale = 500, Parent = mField})
					local mNoise = macNew("ImageLabel", {
						AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(2.5, 2.5),
						BackgroundTransparency = 1, Image = "rbxassetid://106566762094574", ImageTransparency = 1, ZIndex = 2, Parent = mBack,
					})
					local mNoiseScale = macNew("UIScale", {Parent = mNoise})
					local mMask = macNew("CanvasGroup", {BackgroundTransparency = 1, Visible = false, ZIndex = 2, Parent = lyricsPanel})
					macNew("UIGradient", {
						Rotation = 90, Parent = mMask,
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0),
							NumberSequenceKeypoint.new(0.399, 0), NumberSequenceKeypoint.new(1, 1),
						}),
					})
					local mList = macNew("ScrollingFrame", {
						BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(),
						AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 0, ScrollBarImageTransparency = 1,
						ScrollingDirection = Enum.ScrollingDirection.Y, Parent = mMask,
					})
					macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = mList})
					macNew("UIPadding", {
						PaddingTop = UDim.new(0, 60), PaddingBottom = UDim.new(0, 260), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = mList,
					})
					local mRows = {}
					local mEntries = {}
					local refitM = keepFitted(mList, mEntries, 20)
					-- (the corners the colour field drifts between, and when the list
					-- may scroll itself again after you've scrolled it)
					local SPOTS = {Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0.5, 0.5), Vector2.new(1, 1), Vector2.new(0, 1), Vector2.new(0.5, 0.5)}
					local mState = {spot = 1, quietUntil = 0}
					mList.InputChanged:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseWheel then
							mState.quietUntil = os.clock() + 4
						end
					end)

					local function mClear()
						for _, child in ipairs(mList:GetChildren()) do
							if child:IsA("GuiObject") then
								child:Destroy()
							end
						end
						table.clear(mRows)
						table.clear(mEntries)
					end

					local function mBuild(lyrics)
						mClear()
						local bold, semibold = Font.new(INTER, Enum.FontWeight.Bold), Font.new(INTER, Enum.FontWeight.SemiBold)
						if not lyrics.synced then
							macLabel(mList, "These lyrics aren't synced to the song", 12, Enum.FontWeight.SemiBold, white, {
								Size = UDim2.new(1, 0, 0, 18), TextTransparency = 0.5, LayoutOrder = 0, FontFace = semibold,
							})
						end
						for i, line in ipairs(lyrics.lines) do
							if line.gap then
								-- A break (2 s or more, the shortest Lyric Studio's Clean Up
								-- makes; shorter pauses just pass)
								local length = (line.finish or 0) - (line.start or 0)
								if lyrics.synced and line.start and length >= 2 and length < math.huge then
									local gap = macNew("Frame", {
										Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, ClipsDescendants = true, LayoutOrder = i, Parent = mList,
									})
									local canvas = macNew("Frame", {
										AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(40, 40),
										BackgroundTransparency = 1, Parent = gap,
									})
									local canvasScale = macNew("UIScale", {Scale = 0.6, Parent = canvas})
									local glow = macNew("ImageLabel", {
										AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(70, 40),
										BackgroundTransparency = 1, Image = "rbxassetid://122971705612181", ImageTransparency = 1, Parent = canvas,
									})
									local back = macNew("ImageLabel", {
										Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "rbxassetid://76210991965982",
										ImageTransparency = 1, Parent = canvas,
									})
									local fill = macNew("Frame", {Size = UDim2.fromScale(0, 1), BackgroundTransparency = 1, ClipsDescendants = true, Parent = canvas})
									macNew("ImageLabel", {
										Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = "rbxassetid://76210991965982", Parent = fill,
									})
									table.insert(mRows, {gap = true, item = gap, scale = canvasScale, glow = glow, back = back, fill = fill, start = line.start, finish = line.finish})
								end
							elseif lyrics.synced and line.start then
								local row = macButton(mList, {
									Size = UDim2.new(1, 0, 0, 46), LayoutOrder = i,
									BackgroundColor3 = white, BackgroundTransparency = 1, Text = line.text, TextWrapped = true,
									TextXAlignment = Enum.TextXAlignment.Left, FontFace = bold, TextSize = 26, TextColor3 = white,
									TextTransparency = 0.9,
								})
								macCorner(row, 10)
								macNew("UIPadding", {
									PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = row,
								})
								row.MouseEnter:Connect(function()
									row.BackgroundTransparency = 0.95
								end)
								row.MouseLeave:Connect(function()
									row.BackgroundTransparency = 1
								end)
								row.MouseButton1Click:Connect(function()
									if current then
										sound.TimePosition = line.start
										if not sound.IsPlaying then
											sound:Resume()
										end
										mState.quietUntil = 0
									end
								end)
								table.insert(mRows, {item = row, start = line.start, finish = line.finish})
								table.insert(mEntries, {row, 24, 20})
							else
								table.insert(mEntries, {macLabel(mList, line.text, 20, Enum.FontWeight.Bold, white, {
									Size = UDim2.new(1, 0, 0, 26), TextWrapped = true,
									LayoutOrder = i, FontFace = bold, TextTransparency = 0.1,
								}), 0, 0})
							end
						end
						if lyrics.credit then
							macLabel(mList, lyrics.credit, 14, Enum.FontWeight.SemiBold, white, {
								Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
								FontFace = semibold, TextTransparency = 0.5, LayoutOrder = #lyrics.lines + 1,
							})
						end
						mList.CanvasPosition = Vector2.zero
						refitM()
					end

					-- The colour field: the song's (or its category's) listening image or
					-- picture, else its colour
					local function mPaintBackground()
						local node = if current and current.category and current.category.parent then current.category else nil
						mField.Image = ""
						mField.BackgroundTransparency = 0
						mField.BackgroundColor3 = if node then node.color else PINK
						local art, artFolder = listeningOf(current)
						if art ~= nil and macSettings.listeningImages ~= false then
							showImage(mField, art, artFolder)
						elseif current and current.image ~= nil and current.category then
							showImage(mField, current.image, current.category.path)
						elseif node and node.image ~= nil then
							showImage(mField, node.image, node.path)
						end
					end

					-- Every frame while it's showing (Masters' numbers: brightness 0.3-1
					-- and grain 1-0.7 from loudness 0-1000 and 0-500, grain size 1-5)
					local function mFrame(dt)
						local playing = sound.IsPlaying
						local loud = if playing then sound.PlaybackLoudness else 0
						if playing then
							mGlow.GroupColor3 = mGlow.GroupColor3:Lerp(Color3.fromHSV(0, 0, math.clamp(map(loud, 0, 1000, 0.3, 1), 0, 1)), ease(1.6, dt))
							mNoise.ImageTransparency += (math.clamp(map(loud, 0, 500, 1, 0.7), 0, 1) - mNoise.ImageTransparency) * ease(8, dt)
							mNoiseScale.Scale += (map(loud, 0, 1000, 1, 5) - mNoiseScale.Scale) * ease(8, dt)
						else
							mGlow.GroupColor3 = mGlow.GroupColor3:Lerp(Color3.fromRGB(30, 30, 30), ease(1.6, dt))
							mNoise.ImageTransparency += (1 - mNoise.ImageTransparency) * ease(1.6, dt)
							mNoiseScale.Scale += (1 - mNoiseScale.Scale) * ease(8, dt)
						end
						mNoise.Rotation = (mNoise.Rotation + dt * 7.2) % 360
						local target = SPOTS[mState.spot]
						local drift = ease(0.02 + loud * 0.0000004, dt)
						local position = Vector2.new(mField.Position.X.Scale, mField.Position.Y.Scale):Lerp(target, drift)
						mField.Position = UDim2.fromScale(position.X, position.Y)
						mField.AnchorPoint = mField.AnchorPoint:Lerp(target, drift)
						if (position - target).Magnitude < 0.05 then
							mState.spot = mState.spot % #SPOTS + 1
						end
						if shownLyrics.coverScale then
							shownLyrics.coverScale.Scale += ((if playing then 1 else 0.8) - shownLyrics.coverScale.Scale) * ease(10, dt)
						end

						local lyrics = shownLyrics.lyrics
						if not lyrics or not lyrics.synced then
							return
						end
						local time = sound.TimePosition
						local active = nil
						for _, row in ipairs(mRows) do
							local on = active == nil and time >= row.start and time <= row.finish
							if on then
								active = row
							end
							if row.gap then
								local progress = math.clamp(map(time, row.start, row.finish, 0, 1), 0, 1)
								local height = row.item.Size.Y.Offset
								row.item.Size = UDim2.new(1, 0, 0, height + ((if on then 72 else 0) - height) * ease(8, dt))
								row.scale.Scale += ((if on then map(progress, 0, 1, 0.6, 1.2) else 0.6) - row.scale.Scale) * ease(16, dt)
								local width = row.fill.Size.X.Scale
								row.fill.Size = UDim2.fromScale(width + ((if on then progress else 0) - width) * ease(16, dt), 1)
								row.back.ImageTransparency += ((if on then 0.9 else 1) - row.back.ImageTransparency) * ease(16, dt)
								row.glow.ImageTransparency += ((if on then map(progress, 0, 1, 1, 0.9) else 1) - row.glow.ImageTransparency) * ease(16, dt)
							else
								row.item.TextTransparency += ((if on then 0 else 0.9) - row.item.TextTransparency) * ease(10, dt)
							end
						end
						-- The sung line slides up into the clear band near the top
						if active and os.clock() > mState.quietUntil then
							local scale = getScale()
							local goal = (active.item.AbsolutePosition.Y - mList.AbsolutePosition.Y) / scale + mList.CanvasPosition.Y
								- mList.AbsoluteSize.Y / scale * 0.14
							goal = math.clamp(goal, 0, math.max(0, (mList.AbsoluteCanvasSize.Y - mList.AbsoluteWindowSize.Y) / scale))
							local y = mList.CanvasPosition.Y
							if math.abs(goal - y) > 0.5 then
								mList.CanvasPosition = Vector2.new(0, y + (goal - y) * ease(4, dt))
							end
						end
					end

					-- Narrow windows: just the lines
					local function layoutLyrics()
						local wide = lyricsPanel.AbsoluteSize.X / getScale() >= 600
						lyricsInfo.Visible = wide
						lyricsList.Position = UDim2.fromOffset(if wide then 268 else 10, 0)
						lyricsList.Size = UDim2.new(1, if wide then -290 else -20, 1, 0)
						mMask.Position = lyricsList.Position
						mMask.Size = lyricsList.Size
						lyricsMessage.Position = UDim2.new(0.5, if wide then 130 else 0, 0.5, 0)
						lyricsMessage.Size = UDim2.new(1, if wide then -330 else -60, 0, 0)
					end
					lyricsPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutLyrics)

					local function paintLyricsInfo()
						local node = if current and current.category and current.category.parent then current.category else nil
						local color = if node then node.color else PINK
						lyricsGradient.Color = ColorSequence.new(color:Lerp(black, 0.3), color:Lerp(black, 0.74))
						-- (its listening image, or its category's, in both lyrics styles: over
						-- Masters lyrics' moving background, which is made from it too;
						-- unless Listening Images is switched off)
						lyricsArt.Visible = false
						lyricsArt.Image = ""
						-- (in Masters lyrics it goes inside the glow, so it brightens and
						-- dims with the music, under the moving grain)
						local inMasters = mastersStyle()
						lyricsArt.Parent = if inMasters then mGlow else lyricsPanel
						lyricsArtShade.Parent = lyricsArt.Parent
						lyricsArt.ZIndex = if inMasters then 2 else 1
						lyricsArtShade.ZIndex = lyricsArt.ZIndex
						-- (the glow already darkens it, between 30 % and full brightness)
						lyricsArtShade.BackgroundTransparency = if inMasters then 1 else 0.45
						local art, artFolder = listeningOf(current)
						if art ~= nil and macSettings.listeningImages ~= false then
							showImage(lyricsArt, art, artFolder)
						end
						lyricsInfo:ClearAllChildren()
						local cover = makeCover(lyricsInfo, node, 200, 12, {Position = UDim2.fromOffset(0, 0)}, current)
						-- (Masters lyrics: the cover breathes, and the background is made from it)
						shownLyrics.coverScale = nil
						if mastersStyle() then
							shownLyrics.coverScale = macNew("UIScale", {Scale = if sound.IsPlaying then 1 else 0.8, Parent = cover})
							mPaintBackground()
						end
						macLabel(lyricsInfo, if current then current.title else "Not Playing", 18, Enum.FontWeight.Bold, white, {
							Position = UDim2.fromOffset(0, 214), Size = UDim2.new(1, 0, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd,
						})
						macLabel(lyricsInfo, if current then (current.artist or (if node then node.title else "")) else "", 14, Enum.FontWeight.Medium, white, {
							Position = UDim2.fromOffset(0, 240), Size = UDim2.new(1, 0, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd, TextTransparency = 0.35,
						})
					end

					local function clearLyrics()
						for _, child in ipairs(lyricsList:GetChildren()) do
							if child:IsA("GuiObject") then
								child:Destroy()
							end
						end
						table.clear(shownLyrics.rows)
						table.clear(lyricEntries)
						shownLyrics.lyrics = nil
						shownLyrics.active = 0
						mClear()
					end

					local function buildLyrics(lyrics)
						clearLyrics()
						shownLyrics.lyrics = lyrics
						if not lyrics.synced then
							macLabel(lyricsList, "These lyrics aren't synced to the song", 12, Enum.FontWeight.Medium, white, {
								Size = UDim2.new(1, 0, 0, 18), TextTransparency = 0.45, LayoutOrder = 0,
							})
						end
						for i, line in ipairs(lyrics.lines) do
							local row = macButton(lyricsList, {
								Size = UDim2.new(1, 0, 0, 30), LayoutOrder = i,
								Text = if line.gap then (if lyrics.synced then "•  •  •" else "") else line.text,
								TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, FontFace = macFont(Enum.FontWeight.Bold),
								TextSize = if line.gap then (if lyrics.synced then 20 else 6) else 24, TextColor3 = white,
								TextTransparency = if lyrics.synced then LINE_AHEAD else 0.08,
							})
							row.MouseButton1Click:Connect(function()
								if lyrics.synced and line.start and current then
									sound.TimePosition = line.start
									if not sound.IsPlaying then
										sound:Resume()
									end
								end
							end)
							shownLyrics.rows[i] = row
							table.insert(lyricEntries, {row, 0, 0})
						end
						if lyrics.credit then
							macLabel(lyricsList, lyrics.credit, 12, Enum.FontWeight.Medium, white, {
								Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
								TextTransparency = 0.45, LayoutOrder = #lyrics.lines + 1,
							})
						end
						lyricsList.CanvasPosition = Vector2.zero
						refitLyrics()
					end

					-- Shows the playing song's lyrics (or why there are none)
					function refreshLyrics()
						if not lyricsOpen then
							return
						end
						-- (switching between the macOS and Masters looks rebuilds everything)
						local masters = mastersStyle()
						if shownLyrics.style ~= masters then
							shownLyrics.style = masters
							shownLyrics.song = false
							clearLyrics()
							lyricsGradient.Enabled = not masters
							mBack.Visible = masters
						end
						if shownLyrics.song ~= current then
							shownLyrics.song = current
							paintLyricsInfo()
						end
						local message, lyrics = nil, nil
						if not current then
							message = "Play a song to see its lyrics here."
						elseif not current.lyrics then
							local bare = (current.file or current.title):gsub("%.%w+$", "")
							message = "<b>No lyrics for this song</b>\n\n<font size=\"14\">Put a “" .. bare .. ".lyrics.json” (Lyric Studio makes these), a .lrc or a .txt next to the song.</font>"
						else
							local problem
							lyrics, problem = readLyrics(current.lyrics)
							if not lyrics then
								message = "<b>These lyrics can't be shown</b>\n\n<font size=\"14\">" .. problem .. "</font>"
							elseif #lyrics.lines == 0 then
								message = "<b>The lyrics file is empty</b>"
							end
						end
						lyricsMessage.Visible = message ~= nil
						lyricsList.Visible = message == nil and not masters
						mMask.Visible = message == nil and masters
						if message then
							lyricsMessage.Text = message
							clearLyrics()
						elseif shownLyrics.lyrics ~= lyrics then
							-- (readLyrics hands back the same table while the file is unchanged)
							if masters then
								clearLyrics()
								shownLyrics.lyrics = lyrics
								mBuild(lyrics)
							else
								buildLyrics(lyrics)
							end
						end
					end

					local function setLyricsOpen(open)
						lyricsOpen = open
						lyricsPanel.Visible = open
						scroller.Visible = not open
						lyricsButton.BackgroundColor3 = if open then C.accent else C.line
						lyricsButton.BackgroundTransparency = if open then 0.84 else 1
						lyricsIcon.ImageColor3 = if open then C.accent else C.ink
						if open then
							shownLyrics.song = false -- (repaint the cover side)
							layoutLyrics()
							refreshLyrics()
						end
					end
					lyricsButton.MouseButton1Click:Connect(function()
						setLyricsOpen(not lyricsOpen)
					end)

					-- The line being sung: lit, and scrolled to a third of the way down
					local follow = RunService.Heartbeat:Connect(function(dt)
						if lyricsOpen and shownLyrics.style then
							mFrame(dt)
							return
						end
						local lyrics = shownLyrics.lyrics
						if not lyricsOpen or not lyrics or not lyrics.synced then
							return
						end
						local position = sound.TimePosition + 0.15
						local active = 0
						for i, line in ipairs(lyrics.lines) do
							if line.start <= position then
								active = i
							else
								break
							end
						end
						if active == shownLyrics.active then
							return
						end
						shownLyrics.active = active
						local fade = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
						for i, row in ipairs(shownLyrics.rows) do
							local target = if i == active then LINE_NOW elseif i < active then LINE_SUNG else LINE_AHEAD
							if row.TextTransparency ~= target then
								TweenService:Create(row, fade, {TextTransparency = target}):Play()
							end
						end
						local row = shownLyrics.rows[active]
						local scale = getScale()
						local goal = 0
						if row then
							goal = (row.AbsolutePosition.Y - lyricsList.AbsolutePosition.Y) / scale + lyricsList.CanvasPosition.Y
								- lyricsList.AbsoluteSize.Y / scale * 0.3
						end
						TweenService:Create(lyricsList, TweenInfo.new(0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
							CanvasPosition = Vector2.new(0, math.max(0, goal)),
						}):Play()
					end)
					table.insert(win.cleanup, function()
						follow:Disconnect()
					end)

					local function countText(node)
						local songs, categories = #songsUnder(node), 0
						eachCategory(node, function()
							categories += 1
						end)
						local parts = {}
						if categories > 0 then
							table.insert(parts, categories .. (if categories == 1 then " category" else " categories"))
						end
						table.insert(parts, songs .. (if songs == 1 then " song" else " songs"))
						return table.concat(parts, " · ")
					end

					local function editInfo(node)
						local infoPath = node.path .. "/info.json"
						if not fileExists(infoPath) then
							pcall(writefile, infoPath, infoTemplate(node.title, node.description or "What's in this category.",
								"#" .. node.color:ToHex():upper(), node.genre or ""))
						end
						openApp("notes", {path = infoPath, newWindow = true})
					end

					local function sectionTitle(order, text)
						macLabel(scroller, text, 18, Enum.FontWeight.Bold, C.ink, {
							Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order, TextYAlignment = Enum.TextYAlignment.Bottom,
						})
					end

					local function pill(parent, text, icon, x, width, filled, color, onClick)
						local button = macButton(parent, {
							Position = UDim2.fromOffset(x, 158), Size = UDim2.fromOffset(width, 30), BackgroundTransparency = if filled then 0 else 0.92,
							BackgroundColor3 = if filled then color else C.line,
						})
						macCorner(button, 8)
						local ink = if filled then white else color
						local label = macLabel(button, text, 13, Enum.FontWeight.SemiBold, ink, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})
						if icon then
							macImage(button, icon, 14, ink, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0)})
							label.Position = UDim2.fromOffset(10, 0)
						end
						button.MouseEnter:Connect(function()
							button.BackgroundTransparency = if filled then 0.12 else 0.86
						end)
						button.MouseLeave:Connect(function()
							button.BackgroundTransparency = if filled then 0 else 0.92
						end)
						button.MouseButton1Click:Connect(onClick)
						return button
					end

					local function iconButton(parent, icon, x, onClick)
						local button = macButton(parent, {
							Position = UDim2.fromOffset(x, 158), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 0.92, BackgroundColor3 = C.line,
						})
						macCorner(button, UDim.new(1, 0))
						macImage(button, icon, 15, C.ink, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5)})
						button.MouseEnter:Connect(function()
							button.BackgroundTransparency = 0.86
						end)
						button.MouseLeave:Connect(function()
							button.BackgroundTransparency = 0.92
						end)
						button.MouseButton1Click:Connect(onClick)
					end

					-- The top of a page: cover, title, what's in it, Play and Shuffle
					local function header(order, spec)
						local frame = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 204), LayoutOrder = order, Parent = scroller})
						makeCover(frame, spec.node, 176, 12, {Position = UDim2.fromOffset(0, 14)})
						local x = 198
						local color = if spec.node then spec.node.color else PINK
						macLabel(frame, spec.kicker, 12, Enum.FontWeight.SemiBold, C.inkSoft, {
							Position = UDim2.fromOffset(x, 22), Size = UDim2.new(1, -x, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd,
						})
						macLabel(frame, spec.title, 28, Enum.FontWeight.Bold, C.ink, {
							Position = UDim2.fromOffset(x, 40), Size = UDim2.new(1, -x, 0, 34), TextTruncate = Enum.TextTruncate.AtEnd,
						})
						macLabel(frame, spec.subtitle or "", 15, Enum.FontWeight.Medium, color, {
							Position = UDim2.fromOffset(x, 76), Size = UDim2.new(1, -x, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd,
						})
						macLabel(frame, spec.meta or "", 12, Enum.FontWeight.Regular, C.inkSoft, {
							Position = UDim2.fromOffset(x, 98), Size = UDim2.new(1, -x, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd,
						})
						macLabel(frame, spec.description or "", 13, Enum.FontWeight.Regular, C.ink, {
							Position = UDim2.fromOffset(x, 118), Size = UDim2.new(1, -x, 0, 34), TextWrapped = true,
							TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.AtEnd,
						})
						local songs = spec.songs
						pill(frame, "Play", I.play, x, 92, true, color, function()
							playSongs(songs, 1, spec.shuffle)
						end)
						pill(frame, "Shuffle", nil, x + 102, 92, false, color, function()
							playSongs(songs, nil, true)
						end)
						local nextX = x + 204
						if spec.node then
							iconButton(frame, I.info, nextX, function()
								editInfo(spec.node)
							end)
							nextX += 40
						end
						iconButton(frame, I.folder, nextX, function()
							openApp("finder", {path = if spec.node then spec.node.path else MUSIC_FOLDER, newWindow = true})
						end)
					end

					-- A list of songs; `withCategory` adds a column saying where each is
					local function songList(order, songs, withCategory, shuffle)
						local holder = macNew("Frame", {
							BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = scroller,
						})
						macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = holder})
						local titleWidth, artistWidth = if withCategory then 0.44 else 0.6, if withCategory then 0.28 else 0.4
						local headings = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 0, Parent = holder})
						local function heading(text, position, size)
							return macLabel(headings, text, 11, Enum.FontWeight.SemiBold, C.inkSoft, {Position = position, Size = size, TextTruncate = Enum.TextTruncate.AtEnd})
						end
						heading("#", UDim2.fromOffset(6, 0), UDim2.fromOffset(30, 26)).TextXAlignment = Enum.TextXAlignment.Center
						heading("Title", UDim2.fromOffset(84, 0), UDim2.new(titleWidth, -90, 1, 0))
						heading("Artist", UDim2.new(titleWidth, 0, 0, 0), UDim2.new(artistWidth, -10, 1, 0))
						if withCategory then
							heading("Category", UDim2.new(titleWidth + artistWidth, 0, 0, 0), UDim2.new(1 - titleWidth - artistWidth, -10, 1, 0))
						end
						macNew("Frame", {
							BackgroundColor3 = C.line, BackgroundTransparency = 0.9, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1),
							Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 1), Parent = headings,
						})
						for i, song in ipairs(songs) do
							local striped = i % 2 == 0
							local button = macButton(holder, {
								Size = UDim2.new(1, 0, 0, 40), LayoutOrder = i, BackgroundTransparency = if striped then 0 else 1, BackgroundColor3 = C.zebra,
							})
							macCorner(button, 6)
							button.MouseEnter:Connect(function()
								button.BackgroundColor3 = C.line
								button.BackgroundTransparency = 0.93
							end)
							button.MouseLeave:Connect(function()
								button.BackgroundColor3 = C.zebra
								button.BackgroundTransparency = if striped then 0 else 1
							end)
							local number = macLabel(button, tostring(i), 12, Enum.FontWeight.Regular, C.inkSoft, {
								Position = UDim2.fromOffset(6, 0), Size = UDim2.fromOffset(30, 40), TextXAlignment = Enum.TextXAlignment.Center,
							})
							local speaker = macImage(button, I.music, 14, C.accent, {
								AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(21, 20), Visible = false,
							})
							makeCover(button, if song.category and song.category.parent then song.category else nil, 28, 5, {Position = UDim2.fromOffset(44, 6)}, song)
							local title = macLabel(button, song.title, 13, Enum.FontWeight.Medium, C.ink, {
								Position = UDim2.fromOffset(84, 0), Size = UDim2.new(titleWidth, -90, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
							})
							macLabel(button, song.artist or "", 13, Enum.FontWeight.Regular, C.inkSoft, {
								Position = UDim2.new(titleWidth, 0, 0, 0), Size = UDim2.new(artistWidth, -10, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
							})
							if withCategory then
								macLabel(button, if song.category and song.category.parent then song.category.title else "", 13, Enum.FontWeight.Regular, C.inkSoft, {
									Position = UDim2.new(titleWidth + artistWidth, 0, 0, 0), Size = UDim2.new(1 - titleWidth - artistWidth, -10, 1, 0),
									TextTruncate = Enum.TextTruncate.AtEnd,
								})
							end
							button.MouseButton1Click:Connect(function()
								playSongs(songs, i, shuffle)
							end)
							table.insert(songRows, {song = song, title = title, number = number, speaker = speaker})
						end
					end

					-- Categories as cards with their covers; hover one to play it
					local function cardGrid(order, nodes)
						local holder = macNew("Frame", {
							BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = scroller,
						})
						macNew("UIGridLayout", {
							CellSize = UDim2.fromOffset(140, 186), CellPadding = UDim2.fromOffset(18, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = holder,
						})
						for i, node in ipairs(nodes) do
							local card = macButton(holder, {LayoutOrder = i})
							local cover = makeCover(card, node, 140, 10, {})
							macStroke(cover, C.line, 0.92, 1)
							macLabel(card, node.title, 13, Enum.FontWeight.SemiBold, C.ink, {
								Position = UDim2.fromOffset(2, 146), Size = UDim2.new(1, -4, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd,
							})
							macLabel(card, countText(node), 12, Enum.FontWeight.Regular, C.inkSoft, {
								Position = UDim2.fromOffset(2, 164), Size = UDim2.new(1, -4, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd,
							})
							local quick = macButton(cover, {
								AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -8), Size = UDim2.fromOffset(32, 32),
								BackgroundTransparency = 0.35, BackgroundColor3 = Color3.new(0, 0, 0), Visible = false, ZIndex = 4,
							})
							macCorner(quick, UDim.new(1, 0))
							macImage(quick, I.play, 16, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 1, 0.5, 0)})
							card.MouseEnter:Connect(function()
								quick.Visible = true
							end)
							card.MouseLeave:Connect(function()
								quick.Visible = false
							end)
							quick.MouseButton1Click:Connect(function()
								playSongs(songsUnder(node), 1, node.shuffle)
							end)
							card.MouseButton1Click:Connect(function()
								showPage({kind = "category", path = node.path})
							end)
						end
					end

					local function note(order, text, color, onClick)
						local button = macButton(scroller, {
							Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order,
							BackgroundTransparency = if color then 0.85 else 1, BackgroundColor3 = color or C.line, Active = onClick ~= nil,
						})
						macCorner(button, 8)
						macNew("UIPadding", {
							PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 9), Parent = button,
						})
						macLabel(button, text, 13, Enum.FontWeight.Regular, C.inkSoft, {
							Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, RichText = true,
						})
						if onClick then
							button.MouseButton1Click:Connect(onClick)
						end
					end

					function showPage(target, keepScroll)
						if lyricsOpen and not keepScroll then
							setLyricsOpen(false)
						end
						local node = nil
						if target.kind == "category" then
							node = findNode(target.path)
							if not node or not node.parent then
								node = nil
								target = {kind = "home"}
							else
								target = {kind = "category", path = node.path}
							end
						end
						page = target
						win.reopenArgs = {category = if node then node.path elseif target.kind == "songs" then "::songs" else ""}
						-- Opening a category shows it, and what's in it, in the tree
						if node and not keepScroll then
							expanded[node.path:lower()] = true
						end
						local up = node and node.parent
						while up do
							expanded[up.path:lower()] = true
							up = up.parent
						end

						local scroll = scroller.CanvasPosition
						for _, child in ipairs(scroller:GetChildren()) do
							if child:IsA("GuiObject") then
								child:Destroy()
							end
						end
						table.clear(songRows)

						if target.kind == "songs" then
							local songs = songsUnder(library)
							listed, listedShuffle = songs, false
							header(1, {
								kicker = "Library", title = "Songs", subtitle = countText(library),
								meta = "Every song in coolui_music and its categories",
								songs = songs, shuffle = false,
							})
							if #songs > 0 then
								songList(3, songs, true, false)
							else
								note(3, "No songs yet. Put mp3, ogg or wav files in <b>coolui_music</b>, or in one of its categories.")
							end
						elseif node then
							local songs = songsUnder(node)
							listed, listedShuffle = songs, node.shuffle
							local crumbs = {}
							local up2 = node.parent
							while up2 do
								table.insert(crumbs, 1, up2.title)
								up2 = up2.parent
							end
							local meta = {}
							if node.artist and node.genre then
								table.insert(meta, node.genre)
							end
							if node.year then
								table.insert(meta, node.year)
							end
							table.insert(meta, countText(node))
							header(1, {
								node = node, kicker = table.concat(crumbs, " › "), title = node.title,
								subtitle = node.artist or node.genre or (if node.depth > 1 then "Subcategory" else "Category"),
								meta = table.concat(meta, " · "), description = node.description,
								songs = songs, shuffle = node.shuffle,
							})
							if node.problem then
								note(2, "<b>Problem with info.json.</b> " .. node.problem .. " Click here to open it.", Color3.fromRGB(255, 159, 10), function()
									editInfo(node)
								end)
							end
							if #node.children > 0 then
								sectionTitle(3, "Categories")
								cardGrid(4, node.children)
							end
							if #songs > 0 then
								if #node.children > 0 then
									sectionTitle(5, "Songs")
								end
								songList(6, songs, #node.children > 0, node.shuffle)
							else
								note(6, "No songs here yet. Put mp3, ogg or wav files in <b>" .. node.path .. "</b> (Show in Finder opens it).")
							end
						else
							listed, listedShuffle = songsUnder(library), false
							header(1, {
								node = library, kicker = "Library", title = library.title, subtitle = countText(library),
								description = library.description or "Every folder in coolui_music is a category, and categories can hold more. Give one an info.json for its title, picture and description.",
								songs = listed, shuffle = false,
							})
							if library.problem then
								note(2, "<b>Problem with info.json.</b> " .. library.problem .. " Click here to open it.", Color3.fromRGB(255, 159, 10), function()
									editInfo(library)
								end)
							end
							if #library.children > 0 then
								sectionTitle(3, "Categories")
								cardGrid(4, library.children)
							else
								note(4, "No categories yet. Click <b>New Category</b>, or make folders in coolui_music.")
							end
							if #library.songs > 0 then
								sectionTitle(5, "Not in a Category")
								songList(6, library.songs, false, false)
							end
						end
						paintSongRows()
						paintTree()
						if keepScroll then
							task.defer(function()
								scroller.CanvasPosition = scroll
							end)
						else
							scroller.CanvasPosition = Vector2.zero
						end
					end

					-- Folder changes (from Finder, Notes or anywhere) show up by themselves
					task.spawn(function()
						while not win.closed do
							task.wait(2.5)
							if not win.closed and reload() then
								showPage(page, true)
								refreshLyrics()
							end
						end
					end)

					local function showCategoryArg(value)
						if value == "::songs" then
							showPage({kind = "songs"})
						elseif type(value) == "string" and value ~= "" then
							showPage({kind = "category", path = value})
						else
							showPage({kind = "home"})
						end
					end

					-- An audio file from Finder: played in its category, or by itself
					-- if it's somewhere else; a category's folder: shown
					function win.openPath(path)
						path = path:gsub("\\", "/")
						reload()
						local okFolder, isFolder = pcall(isfolder, path)
						if okFolder and isFolder then
							showCategoryArg(path)
							return
						end
						for _, song in ipairs(songsUnder(library)) do
							if song.path:lower() == path:lower() then
								local songs = song.category.songs
								if song.category.parent then
									showPage({kind = "category", path = song.category.path})
								end
								playSongs(songs, table.find(songs, song), false)
								return
							end
						end
						local fileName = path:match("([^/]+)$") or path
						queue = {{path = path, file = fileName, title = (fileName:gsub("%.%w+$", ""))}}
						play(1)
					end
					function win.handle(handleArgs)
						if handleArgs.category then
							showCategoryArg(handleArgs.category)
						end
					end

					-- For Ask: "play" (a song or a category whose name contains `wanted`,
					-- or carry on), "pause", "next", "previous" or "status". Returns
					-- what's playing, every song and every category, or nil and what
					-- went wrong.
					function win.control(command, wanted)
						reload()
						local everything = songsUnder(library)
						if command == "play" then
							if type(wanted) == "string" and wanted:match("%S") then
								local lower = wanted:lower():match("^%s*(.-)%s*$")
								local found = nil
								for _, song in ipairs(everything) do
									if song.title:lower() == lower or song.file:lower() == lower then
										found = song
										break
									end
								end
								local category = nil
								eachCategory(library, function(node)
									if not category and (node.title:lower() == lower or node.name:lower() == lower) then
										category = node
									end
								end)
								if not found and not category then
									for _, song in ipairs(everything) do
										if song.title:lower():find(lower, 1, true) then
											found = song
											break
										end
									end
								end
								if not found and not category then
									eachCategory(library, function(node)
										if not category and (node.title:lower():find(lower, 1, true) or node.name:lower():find(lower, 1, true)) then
											category = node
										end
									end)
								end
								if found then
									local songs = found.category.songs
									playSongs(songs, table.find(songs, found), false)
								elseif category then
									local songs = songsUnder(category)
									if #songs == 0 then
										return nil, "The " .. category.title .. " category has no songs yet (put audio files in " .. category.path .. ")"
									end
									showPage({kind = "category", path = category.path})
									playSongs(songs, 1, category.shuffle)
								else
									return nil, "There's no song or category called \"" .. wanted .. "\""
								end
							elseif not current then
								playSongs(if #listed > 0 then listed else everything, 1, listedShuffle)
							elseif not sound.IsPlaying then
								sound:Resume()
							end
						elseif command == "pause" then
							sound:Pause()
						elseif command == "next" then
							step(1)
						elseif command == "previous" then
							step(-1)
						elseif command == "style" then
							-- (macos, masters or masters_lyrics: the style switch's own path)
							local known = false
							for _, style in ipairs(STYLES) do
								known = known or style.key == wanted
							end
							if not known or not applyStyle then
								return nil, "There's no Music style called \"" .. tostring(wanted) .. "\" (macos, masters or masters_lyrics)"
							end
							applyStyle(wanted)
						end
						local names, categories = {}, {}
						for i, song in ipairs(everything) do
							if i > 150 then
								table.insert(names, "and " .. (#everything - 150) .. " more")
								break
							end
							table.insert(names, if song.category.parent then song.title .. " (" .. song.category.title .. ")" else song.title)
						end
						eachCategory(library, function(node)
							local count = #songsUnder(node)
							table.insert(categories, node.title .. " (" .. count .. (if count == 1 then " song)" else " songs)"))
						end)
						return {
							playing = sound.IsPlaying, track = if current then current.title else nil,
							songs = names, categories = categories, style = macSettings.musicMode or "macos",
						}
					end

					-- ---- Styles: macOS, Masters, Masters lyrics ----
					local function setMacChrome(visible)
						sidebar.Visible = visible
						content.Visible = visible
						prevButton.Visible = visible
						playButton.Visible = visible
						nextButton.Visible = visible
						lcd.Visible = visible
						lyricsButton.Visible = visible
					end
					-- Masters in the window (it starts once, the first time; downloads
					-- itself if it isn't on this PC)
					local mastersAttempt = 0
					local function showMasters()
						mastersAttempt += 1
						local attempt = mastersAttempt
						mastersStatus.Visible = true
						mastersStatus.Text = "Starting Masters…"
						task.spawn(function()
							local ok, problem = macMasters.start(function(title, detail)
								if attempt == mastersAttempt and not win.closed then
									mastersStatus.Text = title .. (if detail and detail ~= "" then "\n<font size=\"12\" transparency=\"0.45\">" .. detail .. "</font>" else "")
								end
							end)
							if win.closed or attempt ~= mastersAttempt or macSettings.musicMode ~= "masters" then
								return
							end
							if ok then
								mastersStatus.Visible = false
								macMasters.attach(mastersHolder, function()
									if not win.closed then
										win.close()
									end
								end)
							else
								mastersStatus.Text = "<b>Masters couldn't start</b>\n\n<font size=\"13\">" .. tostring(problem) .. "</font>"
							end
						end)
					end
					-- Listening Images: macOS's setting (Masters' Settings > Extras has it too)
					local listeningBridge = macMasters.bridge()
					local function listeningChanged()
						if not win.closed then
							paintLyricsInfo()
						end
					end
					table.insert(listeningBridge.listeners, listeningChanged)
					table.insert(win.cleanup, function()
						local at = table.find(listeningBridge.listeners, listeningChanged)
						if at then
							table.remove(listeningBridge.listeners, at)
						end
					end)
					listeningRow.MouseButton1Click:Connect(function()
						closeStyleMenu()
						listeningBridge.setListening(macSettings.listeningImages == false)
					end)
					function applyStyle(key)
						if macSettings.musicMode ~= key then
							macSettings.musicMode = key
							saveMacSettings()
						end
						local masters = key == "masters"
						styleLabel.Text = styleName(key)
						setMacChrome(not masters)
						mastersTitle.Visible = masters
						mastersHolder.Visible = masters
						styleButton.Position = UDim2.new(1, if masters then -14 else -54, 0, 26)
						styleMenu.Position = UDim2.new(1, if masters then -14 else -54, 0, 44)
						if masters then
							if sound.IsPlaying then
								sound:Pause()
							end
							showMasters()
						else
							mastersAttempt += 1
							macMasters.detach()
							refreshLyrics()
						end
					end
					table.insert(win.cleanup, function()
						mastersAttempt += 1
						macMasters.detach()
					end)

					showCategoryArg(args.category)
					applyStyle(macSettings.musicMode or "macos")
					if args.path then
						win.openPath(args.path)
					end
				end,
			})
		end

		-- ---------- Lyric Studio ----------
		-- The PC's Lyric Studio, inside macOS: pick a song from Music (or bring
		-- one in from the PC with Open File…), Auto-Sync it, tidy it with Clean
		-- Up, fix lines and times while it plays, and Save the lyrics next to the
		-- song (Music shows them straight away). Whisper can't run inside Roblox,
		-- so Auto-Sync sends the song to Groq's Whisper (a free key from
		-- console.groq.com). Clean Up asks Claude Sonnet 5.5 with the Ask key
		-- (System Settings > Ask). The music repo's owner also gets Upload.
		appBuilders.lyrics = function(args)
			local LYRICS_MODEL = "claude-sonnet-5-5"
			-- Only this Roblox account sees Upload, and it also needs a GitHub token
			-- that can push to ASSET_REPO: nobody else can change the repo
			local MUSIC_REPO_OWNER = 3681686378
			local GROQ_URL = "https://api.groq.com/openai/v1/audio/transcriptions"
			local GROQ_LIMIT = 24 * 1024 * 1024
			local SoundService = game:GetService("SoundService")
			local Players = game:GetService("Players")
			local AssetService = game:GetService("AssetService")

			-- A key kept in a file of its own (never in settings.json), shown masked
			local function secretFile(path)
				local store = {}
				function store.read()
					local ok, value = pcall(function()
						return if isfile(path) then readfile(path) else nil
					end)
					value = if ok and type(value) == "string" then value:match("^%s*(.-)%s*$") else nil
					return if value and value ~= "" then value else nil
				end
				function store.save(value)
					return pcall(function()
						if not isfolder(MACOS_FOLDER) then
							makefolder(MACOS_FOLDER)
						end
						writefile(path, value)
					end)
				end
				return store
			end
			local groqKey = secretFile(MACOS_FOLDER .. "/groq_api_key.txt")
			local githubToken = secretFile(MACOS_FOLDER .. "/github_token.txt")
			local function masked(value)
				return value:sub(1, 6) .. "…" .. value:sub(-4)
			end

			local function web(options)
				local send = (syn and syn.request) or http_request or request or (http and http.request)
				if not send then
					return nil, "This executor can't make web requests."
				end
				local ok, response = pcall(send, options)
				if not ok or type(response) ~= "table" then
					return nil, "Couldn't connect. Check your connection and try again."
				end
				return response
			end
			local function decode(text)
				local ok, value = pcall(HttpService.JSONDecode, HttpService, text or "")
				return if ok then value else nil
			end
			local function round3(value)
				return math.floor(value * 1000 + 0.5) / 1000
			end
			local function timeText(seconds)
				seconds = math.max(0, seconds or 0)
				return string.format("%d:%05.2f", seconds // 60, seconds % 60)
			end
			local function isLyric(entry)
				return type(entry) == "table" and entry.Id ~= "CERTIFICATION" and not tostring(entry.Id or ""):match("^GAP_")
					and type(entry.Line) == "string" and entry.Line:match("%S") ~= nil
			end
			local function normal(text)
				return (text:lower():gsub("[^%w'\128-\255]", ""))
			end

			-- ---- Lines from words (like lyricsync) and the lyrics document ----
			local function groupWords(words)
				local lines, current = {}, nil
				for _, word in ipairs(words) do
					if current then
						local joined = current.text .. " " .. word.text
						if word.start - current.finish >= 0.7 or #joined > 42 or word.finish - current.start > 7
							or current.text:match("[%.%?!]$") then
							table.insert(lines, current)
							current = nil
						else
							current.text, current.finish = joined, word.finish
						end
					end
					if not current then
						current = {text = word.text, start = word.start, finish = word.finish}
					end
				end
				if current then
					table.insert(lines, current)
				end
				return lines
			end
			-- Each line stays up until the next starts, breaks of 6 s or more get a
			-- blank line (Music shows ••• there), and so do breaks of 2 s or more
			-- after a line marked breakAfter (Clean Up marks instrumental parts)
			-- and an intro of 3 s or more before the first line. The credits (if
			-- any) come last.
			local function buildDocument(lines, old)
				local items = {}
				if lines[1] and lines[1].start >= 3 then
					table.insert(items, {text = "", start = 0, finish = lines[1].start, gap = true})
				end
				for i, line in ipairs(lines) do
					table.insert(items, line)
					local nextLine = lines[i + 1]
					local pause = if nextLine then nextLine.start - line.finish else 0
					local sung = line.sungUntil or line.finish
					if nextLine and pause < 6 and line.breakAfter and nextLine.start - sung >= 2 then
						table.insert(items, {text = "", start = sung, finish = nextLine.start, gap = true})
					elseif nextLine and pause >= 6 then
						table.insert(items, {text = "", start = line.finish, finish = nextLine.start, gap = true})
					end
				end
				local entries, number = {}, 0
				for i, item in ipairs(items) do
					local nextItem = items[i + 1]
					local finish = if nextItem then math.max(nextItem.start, item.start + 0.001) else math.max(item.finish, item.start + 0.05)
					local id
					if item.gap then
						id = "GAP_" .. i
					else
						number += 1
						id = "L" .. number
					end
					entries[i] = {RightAligned = false, Line = item.text, Id = id, TimeStart = round3(item.start), TimeEnd = round3(finish), Adlibs = {}}
				end
				for _, entry in ipairs(old and old.Lyrics or {}) do
					if type(entry) == "table" and entry.Id == "CERTIFICATION" and #entries > 0 then
						local credits = table.clone(entry)
						credits.TimeStart = entries[#entries].TimeEnd
						credits.TimeEnd = math.max(tonumber(entry.TimeEnd) or 0, credits.TimeStart + 0.05)
						table.insert(entries, credits)
					end
				end
				return {SoundId = old and old.SoundId or 0, Lyrics = entries, Unsynced = false}
			end
			-- Ids in order (L1, L2…, GAP_<place>), as lyricsync numbers them
			local function renumber(doc)
				local number = 0
				for i, entry in ipairs(doc.Lyrics) do
					if entry.Id ~= "CERTIFICATION" then
						if entry.Line:match("%S") then
							number += 1
							entry.Id = "L" .. number
						else
							entry.Id = "GAP_" .. i
						end
					end
				end
			end

			-- ---- Auto-Sync: Groq's Whisper ----
			-- Groq names the language it heard; it takes the code back
			local LANGUAGE_CODES = {
				english = "en", spanish = "es", french = "fr", german = "de", italian = "it", portuguese = "pt", dutch = "nl",
				russian = "ru", ukrainian = "uk", polish = "pl", czech = "cs", romanian = "ro", hungarian = "hu", greek = "el",
				turkish = "tr", arabic = "ar", hebrew = "he", hindi = "hi", japanese = "ja", korean = "ko", chinese = "zh",
				indonesian = "id", malay = "ms", tagalog = "tl", vietnamese = "vi", thai = "th", swedish = "sv",
				norwegian = "no", danish = "da", finnish = "fi",
			}
			-- Sends audio to Groq (in `language` if given). Returns its answer
			-- (words and segments), or nil, why and the HTTP status.
			local function groqListen(key, data, name, kind, language)
				local boundary = "macOSLyricStudio" .. HttpService:GenerateGUID(false):gsub("%-", "")
				local parts = {}
				local function field(fieldName, value)
					table.insert(parts, "--" .. boundary .. "\r\nContent-Disposition: form-data; name=\"" .. fieldName .. "\"\r\n\r\n" .. value .. "\r\n")
				end
				-- (the full model: on some songs the turbo one times its words on a
				-- 2-second grid, seconds early, crammed at each step's end)
				field("model", "whisper-large-v3")
				field("response_format", "verbose_json")
				field("timestamp_granularities[]", "word")
				field("timestamp_granularities[]", "segment")
				field("temperature", "0")
				if language then
					field("language", language)
				end
				table.insert(parts, "--" .. boundary .. "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"" .. name .. "\"\r\nContent-Type: " .. kind .. "\r\n\r\n")
				table.insert(parts, data)
				table.insert(parts, "\r\n--" .. boundary .. "--\r\n")
				local response, problem = web({
					Url = GROQ_URL, Method = "POST", Body = table.concat(parts),
					Headers = {Authorization = "Bearer " .. key, ["Content-Type"] = "multipart/form-data; boundary=" .. boundary},
				})
				if not response then
					return nil, problem, 0
				end
				local status = tonumber(response.StatusCode) or 0
				local result = decode(response.Body)
				-- (counted against the free limits: the audio it heard, and what
				-- Groq says is left)
				pcall(macGroqUsage.note, if status == 200 and type(result) == "table" then tonumber(result.duration) or 0 else nil, response.Headers)
				if status ~= 200 or type(result) ~= "table" then
					local detail = if type(result) == "table" and type(result.error) == "table" then tostring(result.error.message or "") else ""
					if status == 401 then
						return nil, "Groq didn't accept the key. Check you copied all of it.", status
					elseif status == 413 then
						return nil, "The song is too big for Groq.", status
					elseif status == 429 then
						return nil, "Groq says to slow down. Try again in a minute.", status
					end
					return nil, string.format("Groq answered %d%s", status, if detail ~= "" then ": " .. detail else "."), status
				end
				return result
			end
			-- What Whisper writes when it hears music or quiet instead of singing
			local NOT_SUNG = {}
			for _, phrase in ipairs({"thank you", "thanks for watching", "thank you for watching", "thanks for listening", "subscribe", "please subscribe",
				"like and subscribe", "bye", "bye bye", "goodbye", "you", "the end", "amen", "music", "outro", "intro", "silence", "applause",
				"instrumental", "copyright", "all rights reserved"}) do
				NOT_SUNG[phrase] = true
			end
			-- The words in Groq's answer, `offset` seconds later. With `vet`, words
			-- from a stretch that sounds like Whisper guessing at the quiet are left out.
			local function heardWords(result, offset, vet)
				local segments = if type(result.segments) == "table" then result.segments else {}
				local heard = if type(result.words) == "table" then result.words else {}
				local function segmentAt(middle)
					for _, segment in ipairs(segments) do
						local from, to = tonumber(segment.start), tonumber(segment["end"])
						if from and to and middle >= from - 0.1 and middle <= to + 0.1 then
							return segment, to - from
						end
					end
					return nil, 0
				end
				local counts = {}
				for _, word in ipairs(if vet then heard else {}) do
					local start, finish = tonumber(word.start), tonumber(word["end"])
					local segment = if start and finish then segmentAt((start + finish) / 2) else nil
					if segment then
						counts[segment] = (counts[segment] or 0) + 1
					end
				end
				local function believable(middle)
					local segment, length = segmentAt(middle)
					if not segment then
						return true
					end
					local quiet, sure = tonumber(segment.no_speech_prob) or 0, tonumber(segment.avg_logprob) or 0
					local said = tostring(segment.text or ""):lower():gsub("[^%w%s']", ""):match("^%s*(.-)%s*$")
					-- (a word or two stretched over a long run of music is a guess too)
					local sparse = length > 6 and (counts[segment] or 0) * 4 < length
					return sure >= -1 and not (quiet > 0.6 and sure < -0.6) and not sparse and said ~= "" and not NOT_SUNG[said]
				end
				local words = {}
				local latest = -math.huge
				for _, word in ipairs(heard) do
					local text = tostring(word.word or ""):match("^%s*(.-)%s*$")
					local start, finish = tonumber(word.start), tonumber(word["end"])
					if text ~= "" and text:match("[%w\128-\255]") and start and finish and (not vet or believable((start + finish) / 2)) then
						-- (Groq's order is right but its times sometimes step back: a word
						-- never starts before the one before it, or lines would go backwards)
						start = math.max(start, latest)
						latest = start
						table.insert(words, {text = text, start = start + offset, finish = math.max(finish, start) + offset})
					end
				end
				return words
			end

			-- ---- Auto-Sync's second listen ----
			-- Whisper sometimes skips a whole sung part (a voice under loud music can
			-- sound like nobody singing) and leaves a hole with no words. As in the
			-- PC's Lyric Studio, each hole of 6 s or more (the ones that would show
			-- as ♪ instrumental) gets listened to again on its own: that stretch of
			-- the MP3, cut at frame edges with a second either side, goes back to
			-- Groq, and the words it hears inside the hole are added. At most
			-- HOLE_LIMIT listens a song (Groq's free tier allows 20 a minute).
			local HOLE_MIN, HOLE_PAD, HOLE_PIECE, HOLE_LIMIT = 6, 1, 25, 12
			local MP3_KBPS = {
				[3] = {32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320},
				[2] = {8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160},
			}
			local MP3_RATES = {[3] = {44100, 48000, 32000}, [2] = {22050, 24000, 16000}, [0] = {11025, 12000, 8000}}
			-- The MP3 frame header at `at`: the frame's size in bytes and its length in seconds
			local function mp3Header(data, at)
				local a, b, c = string.byte(data, at, at + 2)
				if not c or a ~= 0xFF or bit32.band(b, 0xE0) ~= 0xE0 then
					return nil
				end
				local version, layer = bit32.extract(b, 3, 2), bit32.extract(b, 1, 2)
				local kbpsIndex, rateIndex = bit32.extract(c, 4, 4), bit32.extract(c, 2, 2)
				if version == 1 or layer ~= 1 or kbpsIndex == 0 or kbpsIndex == 15 or rateIndex == 3 then
					return nil
				end
				local mpeg1 = version == 3
				local rate = MP3_RATES[version][rateIndex + 1]
				local size = ((if mpeg1 then 144000 else 72000) * MP3_KBPS[if mpeg1 then 3 else 2][kbpsIndex]) // rate + bit32.extract(c, 1, 1)
				return size, (if mpeg1 then 1152 else 576) / rate
			end
			-- Where each frame of an MP3 starts and ends, and when it plays
			local function mp3Frames(data)
				local at = 1
				if data:sub(1, 3) == "ID3" and #data >= 10 then
					local s1, s2, s3, s4 = string.byte(data, 7, 10)
					at = 11 + s1 * 2097152 + s2 * 16384 + s3 * 128 + s4 + (if bit32.band(string.byte(data, 6), 0x10) ~= 0 then 10 else 0)
				end
				local frames = {starts = {}, ends = {}, times = {}, length = 0}
				local first, synced = true, false
				while at + 3 <= #data do
					local size, length = mp3Header(data, at)
					-- (after junk, a header only counts if another follows it)
					if size and (synced or mp3Header(data, at + size)) then
						local head = if first then data:sub(at, at + math.min(size, 64) - 1) else nil
						first, synced = false, true
						if not (head and (head:find("Xing", 5, true) or head:find("Info", 5, true))) then
							-- (the encoder's info frame plays nothing, so it's left out)
							table.insert(frames.starts, at)
							table.insert(frames.ends, math.min(at + size - 1, #data))
							table.insert(frames.times, frames.length)
							frames.length += length
						end
						at += size
					else
						synced = false
						at = string.find(data, "\255", at + 1, true) or #data + 1
					end
				end
				return if #frames.starts > 0 then frames else nil
			end
			-- The MP3 from `from` to `to` seconds in whole frames, and when that starts
			local function mp3Piece(data, frames, from, to)
				local first, last = 1, #frames.times
				for i, time in ipairs(frames.times) do
					if time <= from then
						first = i
					end
					if time < to then
						last = i
					end
				end
				return data:sub(frames.starts[first], frames.ends[last]), frames.times[first]
			end
			-- Stretches of HOLE_MIN s or more that no word covers, in pieces short
			-- enough for Whisper to hear in one go. Each knows the word that ends
			-- just before it (`after`, nil at the start of the song).
			local function holesIn(words, length)
				-- (by time: Groq's own order sometimes steps back a little)
				local sorted = table.clone(words)
				table.sort(sorted, function(a, b)
					return a.start < b.start
				end)
				local holes = {}
				local function add(from, to, after)
					if to - from >= HOLE_MIN then
						local count = math.ceil((to - from) / HOLE_PIECE)
						for i = 1, count do
							table.insert(holes, {from = from + (to - from) * (i - 1) / count, to = from + (to - from) * i / count, after = after})
						end
					end
				end
				local reach, last = 0, nil
				for _, word in ipairs(sorted) do
					add(reach, word.start, last)
					if word.finish > reach then
						reach, last = word.finish, word
					end
				end
				add(reach, length, last)
				return holes
			end
			local function clock(seconds)
				return string.format("%d:%02d", seconds // 60, math.floor(seconds % 60))
			end
			-- Puts words heard on a second listen into the hole they came from:
			-- after the word before it, and after any found there already. The
			-- rest keep Groq's order. Skips a word heard twice (once per listen).
			-- Returns how many went in.
			local function addToHole(words, hole, more, added)
				if #more == 0 then
					return 0
				end
				local at = if hole.after then (table.find(words, hole.after) or #words) + 1 else 1
				while words[at] and added[words[at]] and words[at].start <= more[1].start do
					at += 1
				end
				local count = 0
				for _, word in ipairs(more) do
					local function same(near)
						return near ~= nil and normal(near.text) == normal(word.text) and math.abs(near.start - word.start) < 0.25
					end
					-- (a word lying mostly on top of one already heard is that word again,
					-- like "Doctor" over "Dr.")
					local onTop = false
					local length = math.max(word.finish - word.start, 0.05)
					for _, heard in ipairs(words) do
						onTop = onTop or (not added[heard] and math.min(word.finish, heard.finish) - math.max(word.start, heard.start) > length / 2)
					end
					if not (onTop or same(words[at - 1]) or same(words[at])) then
						table.insert(words, at, word)
						added[word] = true
						at += 1
						count += 1
					end
				end
				return count
			end
			-- A Roblox sound's audio, downloaded once into coolui_assets/sound_cache,
			-- so Auto-Sync can send it to Groq like a song's file. Returns its
			-- path, or nil and why.
			local SOUND_CACHE = MACOS_FOLDER .. "/sound_cache"
			-- Roblox's asset server only hands most sounds' audio to a signed-in
			-- account (error 401), and the game can't sign in. But the game can
			-- play the sound, and the Roblox app keeps a copy of what it plays:
			-- load it here, then the PC helper finds that copy by its length.
			-- Returns the audio, or nil and why.
			local function soundFromRobloxCopy(id)
				local ping = macHelper.json("ping")
				if not ping then
					return nil, "Roblox only hands this sound's audio to signed-in accounts. Run the PC helper (macos_helper.py) and macOS takes it from Roblox's own copy on your PC instead."
				elseif (tonumber(ping.version) or 0) < 5 then
					return nil, "Roblox only hands this sound's audio to signed-in accounts. Update the PC helper (download macos_helper.py again) and macOS takes it from Roblox's own copy on your PC instead."
				end
				local sound = Instance.new("Sound")
				sound.SoundId = "rbxassetid://" .. id
				sound.Volume = 0
				sound.Parent = game:GetService("SoundService")
				pcall(function()
					game:GetService("ContentProvider"):PreloadAsync({sound})
				end)
				local deadline = os.clock() + 12
				while not sound.IsLoaded and os.clock() < deadline do
					task.wait(0.1)
				end
				local loaded, seconds = sound.IsLoaded, sound.TimeLength
				sound:Destroy()
				if not loaded or not seconds or seconds <= 0 then
					return nil, "This game can't play that sound (it may be private to its owner), so there's no copy of it to use."
				end
				task.wait(0.3) -- (the Roblox app notes it in its cache just after loading)
				local response = macHelper.request(string.format("roblox/sound?seconds=%.3f", seconds))
				local code = response and tonumber(response.StatusCode)
				if code ~= 200 or type(response.Body) ~= "string" or #response.Body < 1000 then
					return nil, "Roblox only hands this sound's audio to signed-in accounts, and the PC helper couldn't find Roblox's copy of it"
						.. (if code == 404 then "" elseif code then " (error " .. code .. ")" else "") .. "."
				end
				return response.Body
			end
			-- The Creator Store's details of a sound: {title, artist, musicGenre,
			-- musicAlbum, ...} (no sign-in needed), or nil
			local function storeDetails(id)
				local response = web({Url = "https://apis.roblox.com/toolbox-service/v1/items/details?assetIds=" .. id, Method = "GET"})
				if not response or tonumber(response.StatusCode) ~= 200 then
					return nil
				end
				local ok, decoded = pcall(function()
					return game:GetService("HttpService"):JSONDecode(response.Body)
				end)
				local item = ok and type(decoded) == "table" and type(decoded.data) == "table" and decoded.data[1]
				local asset = type(item) == "table" and item.asset
				return type(asset) == "table" and type(asset.audioDetails) == "table" and asset.audioDetails or nil
			end
			-- A genre as a category folder: "Hip Hop & Rap" -> "hip hop and rap"
			local function genreCategory(genre)
				local name = tostring(genre or ""):lower():gsub("&", " and "):gsub("[^%w%s%-]", " "):gsub("%s+", " ")
				return name:match("^%s*(.-)%s*$")
			end
			local function soundAudioFile(id)
				for _, extension in ipairs({"ogg", "mp3", "wav"}) do
					local path = SOUND_CACHE .. "/" .. id .. "." .. extension
					if fileExists(path) then
						return path
					end
				end
				local response = web({Url = "https://assetdelivery.roblox.com/v1/asset/?id=" .. id, Method = "GET"})
				local code = response and tonumber(response.StatusCode)
				local data = response and response.Body
				if code ~= 200 or type(data) ~= "string" or #data < 1000 then
					-- (a sound Roblox keeps to signed-in accounts: Roblox's own copy)
					if code == 401 or code == 403 then
						local copy, problem = soundFromRobloxCopy(id)
						if not copy then
							return nil, problem
						end
						data = copy
					else
						return nil, "Roblox wouldn't hand over that sound's audio" .. (if code then " (error " .. code .. ")" else "") .. "."
					end
				end
				local extension = if data:sub(1, 4) == "OggS" then "ogg"
					elseif data:sub(1, 3) == "ID3" or data:byte(1) == 255 then "mp3"
					elseif data:sub(1, 4) == "RIFF" then "wav"
					else nil
				if not extension then
					return nil, "That sound's audio is in a format Auto-Sync can't send."
				end
				local path = SOUND_CACHE .. "/" .. id .. "." .. extension
				local ok, problem = pcall(function()
					if not isfolder(MACOS_FOLDER) then
						makefolder(MACOS_FOLDER)
					end
					if not isfolder(SOUND_CACHE) then
						makefolder(SOUND_CACHE)
					end
					writefile(path, data)
				end)
				if not ok then
					return nil, "The sound couldn't be saved: " .. tostring(problem)
				end
				return path
			end
			-- (dev hooks: Roblox sounds, as Lyric Studio gets them)
			macDev.lyricStudio = {soundAudio = soundAudioFile, soundDetails = storeDetails, genreCategory = genreCategory, soundCache = SOUND_CACHE}
			-- Where each page of an Ogg Vorbis file (Roblox's own sounds) starts
			-- and ends and when it plays, like mp3Frames; `header` is the pages
			-- every piece needs first (the stream's setup)
			local function oggFrames(data)
				local rate = nil
				local frames = {starts = {}, ends = {}, times = {}, length = 0, header = nil}
				local at, headerEnd, last = 1, nil, 0
				while at + 27 <= #data and data:sub(at, at + 3) == "OggS" do
					local segments = data:byte(at + 26)
					local size = 27 + segments
					for i = 1, segments do
						size += data:byte(at + 26 + i)
					end
					local granule = 0
					for i = 7, 0, -1 do
						granule = granule * 256 + data:byte(at + 6 + i)
					end
					if not rate then
						local vorbis = data:find("\1vorbis", at + 27, true)
						if vorbis and vorbis < at + size then
							rate = string.unpack("<I4", data, vorbis + 12)
						end
					end
					if granule == 0 or granule >= 2 ^ 63 then
						-- (the setup pages, and pages where no sound ends)
						if #frames.starts == 0 then
							headerEnd = at + size - 1
						end
					elseif rate and rate > 0 then
						table.insert(frames.starts, at)
						table.insert(frames.ends, at + size - 1)
						table.insert(frames.times, last / rate)
						last = granule
					end
					at += size
				end
				if not rate or not headerEnd or #frames.starts == 0 then
					return nil
				end
				frames.header = data:sub(1, headerEnd)
				frames.length = last / rate
				return frames
			end

			-- Auto-Sync's listening: the whole song, then each hole again on its own.
			-- Returns the words and {again = words the second listens added, left =
			-- holes they couldn't get to}, or nil and why. report(text) tells the user.
			local function listenToSong(key, path, report)
				local okRead, data = pcall(readfile, path)
				if not okRead or type(data) ~= "string" then
					return nil, "The song couldn't be read."
				end
				if #data > GROQ_LIMIT then
					return nil, string.format("Groq takes songs up to 24 MB, and this one is %.1f MB.", #data / 1048576)
				end
				local name = (path:match("([^/]+)$") or "song.mp3"):gsub('"', "")
				local extension = macExtension(path)
				local kind = ({mp3 = "audio/mpeg", ogg = "audio/ogg", wav = "audio/wav"})[extension] or "application/octet-stream"
				report("Listening… (about half a minute)")
				local result, problem = groqListen(key, data, name, kind)
				if not result then
					return nil, problem
				end
				local words = heardWords(result, 0, false)
				local second = {again = 0, left = 0}
				local frames = if extension == "mp3" then mp3Frames(data) elseif extension == "ogg" then oggFrames(data) else nil
				-- (a short piece on its own can sound like another language, so it
				-- gets the song's)
				local language = LANGUAGE_CODES[tostring(result.language or ""):lower()]
				local tried, added, asked, limited = {}, {}, 0, false
				-- Round after round: Whisper often hears the start of a piece and then
				-- stops, so what's still a hole gets its own listen, until a round
				-- adds nothing (or HOLE_LIMIT listens). A hole isn't sent again if
				-- half of it was listened to already with nothing found, or if it's
				-- most of a piece listened to already (a long hole's pieces shift a
				-- little between rounds): it would sound the same.
				local function heardBefore(hole)
					local length = hole.to - hole.from
					local quiet = {}
					for _, old in ipairs(tried) do
						if old.found == 0 and math.min(old.to, hole.to) > math.max(old.from, hole.from) then
							table.insert(quiet, {math.max(old.from, hole.from), math.min(old.to, hole.to)})
						end
					end
					table.sort(quiet, function(a, b)
						return a[1] < b[1]
					end)
					local covered, reach = 0, hole.from
					for _, part in ipairs(quiet) do
						local from = math.max(part[1], reach)
						if part[2] > from then
							covered, reach = covered + part[2] - from, part[2]
						end
					end
					if covered >= length / 2 then
						return true
					end
					for _, old in ipairs(tried) do
						if math.min(old.to, hole.to) - math.max(old.from, hole.from) >= length * 0.8 and length > (old.to - old.from) * 0.75 then
							return true
						end
					end
					return false
				end
				while frames and not limited do
					local fresh = {}
					for _, hole in ipairs(holesIn(words, frames.length)) do
						if not heardBefore(hole) then
							table.insert(fresh, hole)
						end
					end
					local before = second.again
					for index, hole in ipairs(fresh) do
						if asked >= HOLE_LIMIT then
							second.left += #fresh - index + 1
							limited = true
							break
						end
						asked += 1
						hole.found = 0
						table.insert(tried, hole)
						report(string.format("Whisper heard nothing at %s–%s, so it's listening to that part again…", clock(hole.from), clock(hole.to)))
						local piece, startsAt = mp3Piece(data, frames, hole.from - HOLE_PAD, hole.to + HOLE_PAD)
						if frames.header then
							piece = frames.header .. piece
						end
						local again, _, status = groqListen(key, piece, if extension == "ogg" then "part.ogg" else "part.mp3", kind, language)
						if again then
							local inside = {}
							for _, word in ipairs(heardWords(again, startsAt, true)) do
								local middle = (word.start + word.finish) / 2
								if middle > hole.from - 0.1 and middle < hole.to + 0.1 then
									table.insert(inside, word)
								end
							end
							hole.found = addToHole(words, hole, inside, added)
							second.again += hole.found
						elseif status == 429 then
							-- (Groq's free limit: what's heard so far is kept)
							second.left += #fresh - index + 1
							limited = true
							break
						end
					end
					if second.again == before then
						break
					end
				end
				if #words == 0 then
					return nil, "Groq didn't hear any words in this song."
				end
				return words, second
			end

			-- ---- Clean Up: Claude ----
			local CLEANUP_PROMPT = [[You clean up song lyrics that Whisper (speech-to-text) transcribed and timed, for a karaoke-style lyrics display.

You get the song's words in order, each numbered and with its start and end time in seconds, and the current line breaks. Return the lyrics as the lines they should be, each line being a run of consecutive words (first_word..last_word, the numbers shown).

Line breaks:
- One sung phrase or sentence per line, the way a lyrics site would lay the song out. Whisper often puts the end of one sentence at the start of the next line, or the start of the next sentence at the end of this one; move those words to the line they belong to.
- A gap of about 0.6 s or more between two words is a strong hint of a new line, and a line should rarely span a long gap.
- Keep lines short enough to read at a glance: usually 3 to 10 words. Split a long run-on line at its natural pause.
- A repeated chorus keeps the same line breaks every time it comes back.

Words:
- Fix misheard words using the context, the title and artist, and the same line sung elsewhere in the song. Fix spelling.
- Capitalize the first word of each line. Keep punctuation light: commas, question marks and exclamation marks where they clearly belong, no full stop at the end of a line.
- Keep the artist's own wording, slang, contractions, names and swearing. Don't censor, translate or rewrite the meaning.
- Background vocals and ad-libs go in parentheses inside the line they're sung in.
- A line's text is its own words (corrected), never words taken from another part of the song.
- Leave out words that clearly aren't sung (Whisper hallucinations in silence, like "Thank you for watching", or noise transcribed as words) by not including them in any line. Otherwise use every word, in order, with no line overlapping another.

Instrumental breaks:
- While only music plays, the display shows ••• instead of a line. Set instrumental_after on a line when the singing stops after it for a while before the next line (a solo, a beat drop, the music between a verse and the chorus). Without it, that line stays on screen through the break.
- Judge it from the word times: usually 3 s or more with no words, at a natural break in the song. Not for a breath between two lines of the same verse.
- Breaks of 6 s or more always get •••, and so does an intro of 3 s or more before the first line, so marking those is optional. The current lines show the breaks there are now.
- Words Whisper invented over an instrumental part (see above) are left out, which opens the break up; mark it on the line before.

If the user adds a note, follow it; it overrides these defaults.

In "notes", say in one or two short sentences what you changed.]]
			local CLEANUP_SCHEMA = {
				type = "object",
				properties = {
					lines = {
						type = "array",
						items = {
							type = "object",
							properties = {
								text = {type = "string"}, first_word = {type = "integer"}, last_word = {type = "integer"},
								instrumental_after = {type = "boolean"},
							},
							required = {"text", "first_word", "last_word", "instrumental_after"},
							additionalProperties = false,
						},
					},
					notes = {type = "string"},
				},
				required = {"lines", "notes"},
				additionalProperties = false,
			}
			-- The lyrics' words in order, timed: Whisper's own times while the lines
			-- still read as Groq heard them (walking its words in order), otherwise
			-- spread across the line
			local function wordsFor(doc, heard)
				local words = {}
				local pointer = 1
				for _, entry in ipairs(doc.Lyrics) do
					if isLyric(entry) then
						local start = tonumber(entry.TimeStart) or 0
						local finish = math.max(tonumber(entry.TimeEnd) or start, start + 0.05)
						local tokens = {}
						for token in entry.Line:gmatch("%S+") do
							table.insert(tokens, token)
						end
						local same = heard ~= nil and #tokens > 0
						for i, token in ipairs(if same then tokens else {}) do
							local word = heard[pointer + i - 1]
							if not word or normal(word.text) ~= normal(token) then
								same = false
								break
							end
						end
						if same then
							for i, token in ipairs(tokens) do
								local word = heard[pointer + i - 1]
								table.insert(words, {text = token, start = word.start, finish = word.finish})
							end
							pointer += #tokens
						else
							-- (and carry on from the first word heard after this line)
							while heard and heard[pointer] and heard[pointer].start < finish - 0.01 do
								pointer += 1
							end
							local total = 0
							for _, token in ipairs(tokens) do
								total += math.max(1, #token)
							end
							local position = start
							for _, token in ipairs(tokens) do
								local span = (finish - start) * math.max(1, #token) / math.max(1, total)
								table.insert(words, {text = token, start = round3(position), finish = round3(position + span), spread = true})
								position += span
							end
						end
					end
				end
				return words
			end
			local function cleanUp(key, doc, heard, note, song)
				local words = wordsFor(doc, heard)
				if #words == 0 then
					return nil, "There are no lyrics to clean up yet."
				end
				local text = {}
				table.insert(text, "Song: " .. (song.title or "unknown") .. (if song.artist and song.artist ~= "" then " by " .. song.artist else ""))
				table.insert(text, "Words (number [start-end] word):")
				local spread = false
				for i, word in ipairs(words) do
					table.insert(text, string.format("%d [%.2f-%.2f] %s", i - 1, word.start, word.finish, word.text))
					spread = spread or word.spread == true
				end
				if spread then
					table.insert(text, "(Some lines were typed or loaded rather than heard, so their words are spread evenly over the time the line is on screen. A line on screen much longer than its words take to sing is likely followed by a break.)")
				end
				table.insert(text, "")
				table.insert(text, "Current lines ([start-end] text):")
				for _, entry in ipairs(doc.Lyrics) do
					if isLyric(entry) then
						table.insert(text, string.format("[%.2f-%.2f] %s", tonumber(entry.TimeStart) or 0, tonumber(entry.TimeEnd) or 0, entry.Line))
					elseif entry.Id ~= "CERTIFICATION" then
						table.insert(text, string.format("[%.2f-%.2f] ••• (instrumental)", tonumber(entry.TimeStart) or 0, tonumber(entry.TimeEnd) or 0))
					end
				end
				table.insert(text, "")
				table.insert(text, if note:match("%S") then "Note from the user: " .. note else "No note from the user: clean it up in general.")
				local response, problem = web({
					Url = "https://api.anthropic.com/v1/messages", Method = "POST",
					Headers = {["Content-Type"] = "application/json", ["x-api-key"] = key, ["anthropic-version"] = "2026-10-21"},
					Body = HttpService:JSONEncode({
						model = LYRICS_MODEL, max_tokens = 16000, system = CLEANUP_PROMPT,
						messages = {{role = "user", content = table.concat(text, "\n")}},
						output_config = {effort = "medium", format = {type = "json_schema", schema = CLEANUP_SCHEMA}},
					}),
				})
				if not response then
					return nil, problem
				end
				local status = tonumber(response.StatusCode) or 0
				local reply = decode(response.Body)
				if status ~= 200 then
					local detail = if type(reply) == "table" and type(reply.error) == "table" then tostring(reply.error.message or "") else ""
					if status == 401 then
						return nil, "Anthropic didn't accept the Claude key. Check it in System Settings > Ask."
					elseif status == 429 then
						return nil, "Too many requests just now. Try again in a moment."
					elseif status >= 500 then
						return nil, "Claude is busy right now. Try again in a moment."
					end
					return nil, string.format("Claude couldn't answer (%d)%s", status, if detail ~= "" then ": " .. detail else ".")
				end
				if type(reply) ~= "table" then
					return nil, "Claude's reply couldn't be read."
				elseif reply.stop_reason == "refusal" then
					return nil, "Claude declined to clean up these lyrics."
				elseif reply.stop_reason == "max_tokens" then
					return nil, "The song is too long for one Clean Up."
				end
				local answer
				for _, block in ipairs(reply.content or {}) do
					if type(block) == "table" and block.type == "text" then
						answer = decode(block.text)
					end
				end
				if type(answer) ~= "table" or type(answer.lines) ~= "table" then
					return nil, "Claude's answer couldn't be read."
				end
				local lines, previous = {}, -1
				for _, item in ipairs(answer.lines) do
					local first, last = tonumber(item.first_word), tonumber(item.last_word)
					local lineText = tostring(item.text or ""):match("^%s*(.-)%s*$")
					if lineText ~= "" then
						if not first or not last or first > last or first <= previous or first < 0 or last >= #words then
							return nil, "Claude's lines didn't match the song's words, so nothing was changed."
						end
						previous = last
						local start, lastWord = words[first + 1].start, words[last + 1]
						-- (words spread over the line don't say when the singing stops:
						-- about 0.45 s a word, erring long)
						local sung = if lastWord.spread then math.min(lastWord.finish, start + 0.45 * (last - first + 1) + 0.5) else lastWord.finish
						table.insert(lines, {text = lineText, start = start, finish = lastWord.finish, sungUntil = sung, breakAfter = item.instrumental_after == true})
					end
				end
				if #lines == 0 then
					return nil, "Claude returned no lines, so nothing was changed."
				end
				return buildDocument(lines, doc), tostring(answer.notes or "")
			end

			-- ---- info.json: a song's title and artist, added without reformatting ----
			local function quoted(text)
				return HttpService:JSONEncode(text)
			end
			local function withSong(text, file, title, artist)
				local info = decode(text)
				if type(info) ~= "table" then
					return nil, "its info.json isn't valid JSON"
				end
				if type(info.songs) == "table" then
					if #info.songs > 0 then
						for _, entry in ipairs(info.songs) do
							if type(entry) == "table" and tostring(entry.file or ""):lower() == file:lower() then
								return text
							end
						end
						return nil, "its info.json lists songs in order; add this one to it by hand"
					end
					for name in pairs(info.songs) do
						if tostring(name):lower() == file:lower() then
							return text
						end
					end
				end
				local entry = quoted(file) .. ': {"title": ' .. quoted(title) .. (if artist ~= "" then ', "artist": ' .. quoted(artist) else "") .. "}"
				local newText
				local _, opened = text:find('"songs"%s*:%s*{')
				if opened then
					local indent = text:match('\n([ \t]*)"songs"%s*:') or "  "
					local rest = text:sub(opened + 1)
					if rest:match("^%s*}") then
						newText = text:sub(1, opened) .. "\n" .. indent .. "  " .. entry .. "\n" .. indent .. rest:gsub("^%s*", "")
					else
						newText = text:sub(1, opened) .. "\n" .. indent .. "  " .. entry .. "," .. rest
					end
				else
					local body, closing = text:match("^(.*)(}%s*)$")
					if not body then
						return nil, "its info.json isn't an object"
					end
					body = body:gsub("%s*$", "")
					newText = body .. (if body:match("{$") then "" else ",") .. '\n  "songs": {\n    ' .. entry .. "\n  }\n}\n"
				end
				local check = decode(newText)
				if type(check) ~= "table" then
					return nil, "its info.json couldn't be changed safely"
				end
				return newText
			end

			-- ---- info.json as it's written (keys in their order), to change one value ----
			local function readOrdered(text)
				local pos = 1
				local function skip()
					pos = text:find("[^ \t\r\n]", pos) or #text + 1
				end
				local function readString()
					local start, i = pos, pos + 1
					while true do
						local character = text:sub(i, i)
						if character == "\\" then
							i += 2
						elseif character == '"' then
							break
						elseif character == "" then
							error("unfinished text")
						else
							i += 1
						end
					end
					pos = i + 1
					return text:sub(start, i)
				end
				local readValue
				function readValue()
					skip()
					local character = text:sub(pos, pos)
					if character == "{" or character == "[" then
						local object = character == "{"
						local closing = if object then "}" else "]"
						local node = {kind = if object then "object" else "array", keys = {}, values = {}}
						pos += 1
						skip()
						if text:sub(pos, pos) == closing then
							pos += 1
							return node
						end
						while true do
							skip()
							if object then
								if text:sub(pos, pos) ~= '"' then
									error("expected a key")
								end
								table.insert(node.keys, readString())
								skip()
								if text:sub(pos, pos) ~= ":" then
									error("expected a colon")
								end
								pos += 1
							end
							table.insert(node.values, readValue())
							skip()
							local after = text:sub(pos, pos)
							pos += 1
							if after == closing then
								return node
							elseif after ~= "," then
								error("expected a comma")
							end
						end
					elseif character == '"' then
						return {kind = "raw", raw = readString()}
					end
					local first, last = text:find("^[%w%.%+%-]+", pos)
					if not first then
						error("unexpected " .. character)
					end
					pos = last + 1
					return {kind = "raw", raw = text:sub(first, last)}
				end
				local ok, node = pcall(readValue)
				return if ok then node else nil
			end
			-- (two spaces a level, like Lyric Studio and Python write it)
			local function writeOrdered(node, indent)
				indent = indent or ""
				if node.kind == "raw" then
					return node.raw
				end
				local opening, closing = if node.kind == "object" then "{" else "[", if node.kind == "object" then "}" else "]"
				if #node.values == 0 then
					return opening .. closing
				end
				local inner = indent .. "  "
				local parts = {}
				for i, value in ipairs(node.values) do
					table.insert(parts, inner .. (if node.kind == "object" then node.keys[i] .. ": " else "") .. writeOrdered(value, inner))
				end
				return opening .. "\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. closing
			end
			local function rawText(raw)
				local value = decode("[" .. raw .. "]")
				return if type(value) == "table" then value[1] else nil
			end
			local function keyIndex(node, name)
				for i, key in ipairs(node.keys) do
					if rawText(key) == name then
						return i
					end
				end
				return nil
			end
			-- The song's cover in info.json text (or the category's, with no
			-- file): its "image" if it has one, else "cover" (the rest of the
			-- file stays as it is, apart from spacing)
			-- (`field`: "listening" for a listening image; a cover otherwise)
			local function withCover(text, file, coverName, field)
				local root = readOrdered(text)
				if not root or root.kind ~= "object" then
					return nil, "its info.json isn't valid JSON"
				end
				local songsIndex = keyIndex(root, "songs")
				local songs = songsIndex and root.values[songsIndex]
				local entry = if file == nil then root else nil
				if file == nil then
					songs = nil
				end
				if songs and songs.kind == "object" then
					for i, key in ipairs(songs.keys) do
						if tostring(rawText(key) or ""):lower() == file:lower() and songs.values[i].kind == "object" then
							entry = songs.values[i]
						end
					end
				elseif songs and songs.kind == "array" then
					for _, item in ipairs(songs.values) do
						local fileIndex = item.kind == "object" and keyIndex(item, "file")
						if fileIndex and tostring(rawText(item.values[fileIndex].raw or "") or ""):lower() == file:lower() then
							entry = item
						end
					end
				end
				if not entry then
					return nil, "the song isn't in its info.json"
				end
				local key = if field then field elseif keyIndex(entry, "image") then "image" else "cover"
				local index = keyIndex(entry, key)
				local value = {kind = "raw", raw = quoted(coverName)}
				if index then
					entry.values[index] = value
				else
					table.insert(entry.keys, quoted(key))
					table.insert(entry.values, value)
				end
				local newText = writeOrdered(root) .. "\n"
				if type(decode(newText)) ~= "table" then
					return nil, "its info.json couldn't be changed safely"
				end
				return newText
			end

			-- ---- Covers: the square of a picture you choose, as a PNG ----
			local COVER_SIZE = 512
			-- A PNG's or JPEG's width and height, read from its header
			local function imageSize(data)
				if data:sub(1, 8) == "\137PNG\r\n\26\n" and #data >= 24 then
					return string.unpack(">I4I4", data, 17)
				elseif data:sub(1, 2) == "\255\216" then
					local at = 3
					while at + 8 <= #data do
						if data:byte(at) ~= 255 then
							return nil
						end
						local marker = data:byte(at + 1)
						if marker == 255 then
							at += 1
						elseif marker == 0xD8 or marker == 0x01 or (marker >= 0xD0 and marker <= 0xD7) then
							at += 2
						else
							-- (a frame's header holds the size: SOF0-SOF15, but not DHT, JPG or DAC)
							if marker >= 0xC0 and marker <= 0xCF and marker ~= 0xC4 and marker ~= 0xC8 and marker ~= 0xCC then
								local height, width = string.unpack(">I2I2", data, at + 5)
								return width, height
							end
							at += 2 + string.unpack(">I2", data, at + 2)
						end
					end
				end
				return nil
			end
			-- A picture file, opened: {path, data, width, height, pixels}. The
			-- pixels (RGBA) are nil when Roblox can't open it for editing (over
			-- 1024 pixels a side, or no room left for pictures, then `problem` says
			-- which): it can still be shown and saved as it is, just not cropped.
			-- Returns nil and why if it isn't a PNG or JPEG at all.
			local function openPicture(path)
				local okRead, data = pcall(readfile, path)
				if not okRead or type(data) ~= "string" then
					return nil, "it couldn't be read"
				end
				local width, height = imageSize(data)
				if not width or width < 1 or height < 1 then
					return nil, "it isn't a PNG or JPEG"
				end
				local picture = {path = path, data = data, width = width, height = height}
				if width > 1024 or height > 1024 then
					picture.problem = string.format("it's %d × %d, and Roblox only edits pictures up to 1024 a side", width, height)
					return picture
				end
				local ok, image = pcall(function()
					return AssetService:CreateEditableImageAsync(Content.fromUri(macCustomAsset(path)))
				end)
				if ok and image then
					-- (its pixels are kept and the picture let go at once: Roblox only
					-- has room for so many open pictures)
					picture.width, picture.height = image.Size.X, image.Size.Y
					local okPixels, pixels = pcall(function()
						return image:ReadPixelsBuffer(Vector2.zero, image.Size)
					end)
					picture.pixels = if okPixels then pixels else nil
					picture.problem = if okPixels then nil else tostring(pixels)
					image:Destroy()
				else
					picture.problem = "Roblox wouldn't open it (" .. tostring(image):gsub("^.-:%d+: ", "") .. ")"
				end
				return picture
			end
			-- A picture shrunk by the PC helper to fit `limit` pixels a side (a
			-- WebP or GIF becomes a JPEG or PNG): its new file's path, or nil
			local function shrinkPicture(path, data, limit)
				local response = macHelper.request("image/fit?max=" .. limit, "POST", data)
				local body = response and tonumber(response.StatusCode) == 200 and response.Body
				if type(body) ~= "string" then
					return nil
				end
				local kind = if body:sub(1, 4) == "\137PNG" then ".png" elseif body:sub(1, 3) == "\255\216\255" then ".jpg" else nil
				local newPath = path:gsub("%.%w+$", "") .. "-fit" .. (kind or "")
				if not kind or not pcall(writefile, newPath, body) then
					return nil
				end
				return newPath
			end
			-- The square at (focusX, focusY) (0 to 1 along whichever side is
			-- longer) of an opened picture, shrunk to at most COVER_SIZE, as PNG bytes
			local function squarePng(picture, focusX, focusY)
				local width, height, pixels = picture.width, picture.height, picture.pixels
				local side = math.min(width, height)
				local left = math.floor((width - side) * focusX + 0.5)
				local top = math.floor((height - side) * focusY + 0.5)
				local size = math.min(COVER_SIZE, side)
				local step = side / size
				-- (see-through pixels keep an alpha channel; otherwise plain RGB)
				local opaque = true
				for i = 0, side * side - 1, 97 do
					if buffer.readu8(pixels, ((top + i // side) * width + left + i % side) * 4 + 3) < 255 then
						opaque = false
						break
					end
				end
				local channels = if opaque then 3 else 4
				local rowBytes = size * channels + 1
				local raw = buffer.create(rowBytes * size)
				for y = 0, size - 1 do
					local y0 = math.floor(y * step)
					local y1 = math.max(y0 + 1, math.floor((y + 1) * step))
					local base = y * rowBytes
					buffer.writeu8(raw, base, 0) -- filter: none
					for x = 0, size - 1 do
						local x0 = math.floor(x * step)
						local x1 = math.max(x0 + 1, math.floor((x + 1) * step))
						local r, g, b, a, count = 0, 0, 0, 0, 0
						for sy = y0, y1 - 1 do
							local row = ((top + sy) * width + left) * 4
							for sx = x0, x1 - 1 do
								local at = row + sx * 4
								r += buffer.readu8(pixels, at)
								g += buffer.readu8(pixels, at + 1)
								b += buffer.readu8(pixels, at + 2)
								a += buffer.readu8(pixels, at + 3)
								count += 1
							end
						end
						local at = base + 1 + x * channels
						buffer.writeu8(raw, at, r // count)
						buffer.writeu8(raw, at + 1, g // count)
						buffer.writeu8(raw, at + 2, b // count)
						if channels == 4 then
							buffer.writeu8(raw, at + 3, a // count)
						end
					end
					if y % 32 == 31 then
						task.wait()
					end
				end
				return macMakePng(size, size, if opaque then 2 else 6, buffer.tostring(raw))
			end
			-- Lyric Studio names each cover it makes "<song> cover-<id>.png" (or
			-- .jpg, kept as it was), so a new crop is a new file (Roblox keeps
			-- showing a file's old picture); listening images are
			-- "<song> listening-<id>.<ext>"
			local function madeCover(name, bare, kind)
				kind = kind or "cover"
				return name:lower():sub(1, #bare + #kind + 2) == bare:lower() .. " " .. kind .. "-" and name:lower():match(" " .. kind .. "%-%x+%.%a+$") ~= nil
			end
			-- (and a category's "cover-<id>.png" or "listening-<id>.jpg")
			local function madeCategoryCover(name, kind)
				return name:lower():match("^" .. (kind or "cover") .. "%-%x+%.%a+$") ~= nil
			end

			-- ---- Finding covers online (iTunes and Deezer: no key needed) ----
			local function searchText(text)
				return (text:gsub("[^%w%-%._~ ]", function(character)
					return string.format("%%%02X", string.byte(character))
				end):gsub(" ", "+"))
			end
			-- Up to 15 album covers for `query`: {title, artist, small, large}
			local function findCovers(query)
				local found, seen = {}, {}
				local function add(title, artist, small, large)
					if type(small) ~= "string" or type(large) ~= "string" or #found >= 15 then
						return
					end
					local key = (tostring(title or "") .. "|" .. tostring(artist or "")):lower()
					if seen[key] or seen[large] then
						return
					end
					seen[key], seen[large] = true, true
					table.insert(found, {title = tostring(title or ""), artist = tostring(artist or ""), small = small, large = large})
				end
				local function get(url)
					local response = web({Url = url, Method = "GET", Headers = {["User-Agent"] = "macOS-in-Roblox"}})
					return if response and tonumber(response.StatusCode) == 200 then decode(response.Body) else nil
				end
				local apple = get("https://itunes.apple.com/search?media=music&entity=song&limit=20&term=" .. searchText(query))
				for _, item in ipairs(type(apple) == "table" and type(apple.results) == "table" and apple.results or {}) do
					local art = type(item) == "table" and item.artworkUrl100
					if type(art) == "string" then
						add(item.collectionName or item.trackName, item.artistName, (art:gsub("100x100bb", "200x200bb")), (art:gsub("100x100bb", "600x600bb")))
					end
				end
				local deezer = get("https://api.deezer.com/search?limit=20&q=" .. searchText(query))
				for _, item in ipairs(type(deezer) == "table" and type(deezer.data) == "table" and deezer.data or {}) do
					local album = type(item) == "table" and type(item.album) == "table" and item.album or {}
					add(album.title or item.title, type(item.artist) == "table" and item.artist.name or "", album.cover_medium, album.cover_xl or album.cover_big)
				end
				return found
			end
			-- Up to 24 pictures from a web image search (Bing's, no key needed),
			-- for songs that have no album: {title, artist (the site), small, large}.
			-- `large` is the picture itself, `small` Bing's copy (always a JPEG).
			local function findWebPictures(query)
				local response = web({
					Url = "https://www.bing.com/images/async?first=0&count=35&mmasync=1&q=" .. searchText(query), Method = "GET",
					Headers = {["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"},
				})
				local found = {}
				if not response or tonumber(response.StatusCode) ~= 200 or type(response.Body) ~= "string" then
					return found
				end
				local function unescape(text)
					return (text:gsub("&quot;", '"'):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&#39;", "'"):gsub("&amp;", "&"))
				end
				local seen = {}
				for blob in response.Body:gmatch('%sm="({.-})"') do
					local item = decode(unescape(blob))
					if type(item) == "table" and type(item.turl) == "string" and type(item.murl) == "string" and not seen[item.murl] and #found < 24 then
						seen[item.murl] = true
						local site = type(item.purl) == "string" and item.purl:match("^https?://([^/]+)") or ""
						table.insert(found, {
							title = unescape(tostring(item.t or "")):gsub("</?[^>]+>", ""), artist = site:gsub("^www%.", ""),
							small = item.turl, large = item.murl, web = true,
						})
					end
				end
				return found
			end
			-- A YouTube video's id, from a link
			local function youtubeId(text)
				text = tostring(text or "")
				local id = text:match("youtu%.be/([%w_%-]+)") or text:match("[?&]v=([%w_%-]+)") or text:match("/shorts/([%w_%-]+)")
					or text:match("/live/([%w_%-]+)") or text:match("/embed/([%w_%-]+)")
				return if id and #id >= 11 then id:sub(1, 11) else nil
			end
			-- YouTube videos' thumbnails, as covers to pick: {title, artist (the
			-- channel), small, urls (the biggest first), web, youtube (its id)}.
			-- `query` is a YouTube link (no helper needed), or words to search for
			-- with the PC helper. Returns up to 12, or nil and why.
			local function findYouTubeThumbnails(query)
				local function thumbnail(id, title, channel)
					local base = "https://i.ytimg.com/vi/" .. id .. "/"
					return {
						title = if title ~= "" then title else "YouTube video", artist = if channel ~= "" then channel else "YouTube",
						small = base .. "mqdefault.jpg", urls = {base .. "maxresdefault.jpg", base .. "hq720.jpg", base .. "mqdefault.jpg"},
						web = true, youtube = id,
					}
				end
				local id = youtubeId(query)
				if id then
					-- (its title and channel, from YouTube's oEmbed: no key needed)
					local response = web({Url = "https://www.youtube.com/oembed?format=json&url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3D" .. id, Method = "GET"})
					local info = response and tonumber(response.StatusCode) == 200 and decode(response.Body) or {}
					return {thumbnail(id, tostring(type(info) == "table" and info.title or ""), tostring(type(info) == "table" and info.author_name or ""))}
				end
				local found = macHelper.json("search?type=video&limit=12&q=" .. HttpService:UrlEncode(query))
				if not found then
					return nil, "Paste a YouTube link here, or start the PC helper to search YouTube."
				end
				local out = {}
				for _, item in ipairs(type(found.results) == "table" and found.results or {}) do
					if type(item) == "table" and type(item.id) == "string" and #item.id == 11 then
						table.insert(out, thumbnail(item.id, tostring(item.title or ""), tostring(item.channel or "")))
					end
				end
				return out
			end
			-- A picture from the web saved as `path` (without its extension);
			-- returns the file's path, or nil. (A page that isn't there doesn't
			-- count, even with a picture in it: YouTube's grey "no thumbnail".)
			local function downloadPicture(url, path)
				local response = web({Url = url, Method = "GET"})
				local ok, data = response ~= nil and tonumber(response.StatusCode) == 200, response and response.Body
				if not response then
					ok, data = pcall(game.HttpGet, game, url)
				end
				if not ok or type(data) ~= "string" then
					return nil
				end
				local kind = if data:sub(1, 4) == "\137PNG" then ".png" elseif data:sub(1, 3) == "\255\216\255" then ".jpg" else nil
				if not kind or not pcall(writefile, path .. kind, data) then
					return nil
				end
				return path .. kind
			end

			-- ---- Upload: the repo's owner only ----
			local function base64(data)
				for _, encode in ipairs({
					type(crypt) == "table" and crypt.base64encode, type(crypt) == "table" and crypt.base64_encode,
					type(crypt) == "table" and type(crypt.base64) == "table" and crypt.base64.encode, rawget(getgenv and getgenv() or {}, "base64_encode"),
				}) do
					if type(encode) == "function" then
						local ok, encoded = pcall(encode, data)
						if ok and type(encoded) == "string" then
							return encoded
						end
					end
				end
				local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
				local out = table.create(#data // 3 + 1)
				for i = 1, #data, 3 do
					local a, b, c = string.byte(data, i, i + 2)
					local n = a * 65536 + (b or 0) * 256 + (c or 0)
					local s1, s2 = n // 262144 % 64 + 1, n // 4096 % 64 + 1
					local s3, s4 = n // 64 % 64 + 1, n % 64 + 1
					out[#out + 1] = alphabet:sub(s1, s1) .. alphabet:sub(s2, s2) .. (if b then alphabet:sub(s3, s3) else "=") .. (if c then alphabet:sub(s4, s4) else "=")
				end
				return table.concat(out)
			end
			local function gitSha(data)
				local hash = type(crypt) == "table" and crypt.hash
				if type(hash) ~= "function" then
					return nil
				end
				local ok, digest = pcall(hash, "blob " .. #data .. "\0" .. data, "sha1")
				return if ok and type(digest) == "string" then digest:lower() else nil
			end
			local function github(token, method, path, body)
				local response, problem = web({
					Url = "https://api.github.com/repos/" .. ASSET_REPO .. path, Method = method,
					-- (a string is JSON already: a tree that deletes needs "sha": null)
					Body = if type(body) == "string" then body elseif body then HttpService:JSONEncode(body) else nil,
					Headers = {
						Authorization = "Bearer " .. token, Accept = "application/vnd.github+json",
						["X-GitHub-Api-Version"] = "2022-11-28", ["User-Agent"] = "macOS-in-Roblox", ["Content-Type"] = "application/json",
					},
				})
				if not response then
					return nil, problem
				end
				local status = tonumber(response.StatusCode) or 0
				local data = decode(response.Body)
				if status < 200 or status >= 300 then
					local message = if type(data) == "table" and data.message then tostring(data.message) else ""
					if status == 401 then
						return nil, "GitHub didn't accept the token."
					elseif status == 403 or status == 404 then
						return nil, "This token can't write to " .. ASSET_REPO .. (if message ~= "" then " (" .. message .. ")" else "") .. "."
					end
					return nil, string.format("GitHub answered %d%s", status, if message ~= "" then ": " .. message else ".")
				end
				return data or {}
			end
			-- One commit with `files` ({path, data}); files GitHub already has are
			-- left out, and the repo paths `remove(path)` says yes to are deleted.
			-- Returns the commit's short id, or nil and why
			local function upload(token, files, message, progress, remove)
				progress("Asking GitHub where main is…")
				local ref, problem = github(token, "GET", "/git/ref/heads/" .. ASSET_BRANCH)
				if not ref then
					return nil, problem
				end
				local parent = ref.object and ref.object.sha
				local commit = github(token, "GET", "/git/commits/" .. tostring(parent))
				local baseTree = commit and commit.tree and commit.tree.sha
				if not baseTree then
					return nil, "GitHub's answer about main couldn't be read."
				end
				local have = {}
				local listing = github(token, "GET", "/git/trees/" .. baseTree .. "?recursive=1")
				for _, item in ipairs(listing and listing.tree or {}) do
					have[item.path] = item.sha
				end
				local entries = {}
				for i, file in ipairs(files) do
					local sha = gitSha(file.data)
					if not sha or have[file.path] ~= sha then
						progress(string.format("Uploading %d of %d: %s", i, #files, file.path:match("([^/]+)$")))
						local blob, blobProblem = github(token, "POST", "/git/blobs", {content = base64(file.data), encoding = "base64"})
						if not blob or not blob.sha then
							return nil, blobProblem or "GitHub didn't take " .. file.path
						end
						table.insert(entries, '{"path":' .. quoted(file.path) .. ',"mode":"100644","type":"blob","sha":' .. quoted(blob.sha) .. "}")
					end
				end
				local keep = {}
				for _, file in ipairs(files) do
					keep[file.path] = true
				end
				for path in pairs(have) do
					if remove and not keep[path] and remove(path) then
						table.insert(entries, '{"path":' .. quoted(path) .. ',"mode":"100644","type":"blob","sha":null}')
					end
				end
				if #entries == 0 then
					return "", nil
				end
				progress("Making the commit…")
				local tree, treeProblem = github(token, "POST", "/git/trees", '{"base_tree":' .. quoted(baseTree) .. ',"tree":[' .. table.concat(entries, ",") .. "]}")
				if not tree or not tree.sha then
					return nil, treeProblem
				end
				local made, madeProblem = github(token, "POST", "/git/commits", {message = message, tree = tree.sha, parents = {parent}})
				if not made or not made.sha then
					return nil, madeProblem
				end
				local moved, moveProblem = github(token, "PATCH", "/git/refs/heads/" .. ASSET_BRANCH, {sha = made.sha})
				if not moved then
					return nil, moveProblem
				end
				return made.sha:sub(1, 7)
			end

			-- ---- Open File… (Real's file picker) ----
			-- What the picker gave back, as (file name, bytes)
			local function readPicked(item)
				local function get(key)
					local ok, value = pcall(function()
						return item[key]
					end)
					return if ok then value else nil
				end
				local name, path, data
				if type(item) == "string" then
					path = item
				else
					-- (Real's picker gives a file item: item:GetName(), item:Read())
					for _, key in ipairs({"GetName", "getName"}) do
						local method = get(key)
						if type(method) == "function" then
							local ok, value = pcall(method, item)
							if ok and type(value) == "string" and value ~= "" then
								name = value
								break
							end
						end
					end
					for _, key in ipairs({"Name", "name", "FileName", "fileName"}) do
						if name then
							break
						end
						local value = get(key)
						if type(value) == "string" and value ~= "" then
							name = value
							break
						end
					end
					for _, key in ipairs({"Path", "path", "FullPath", "fullPath"}) do
						local value = get(key)
						if type(value) == "string" and value ~= "" then
							path = value
							break
						end
					end
					for _, key in ipairs({"Read", "read", "ReadAsync", "readAsync", "ReadAll", "readAll"}) do
						local reader = get(key)
						if type(reader) == "function" then
							local ok, value = pcall(reader, item)
							if ok and type(value) == "string" then
								data = value
								break
							end
						end
					end
					if not data then
						for _, key in ipairs({"Contents", "contents", "Content", "content", "Data", "data"}) do
							local value = get(key)
							if type(value) == "string" then
								data = value
								break
							end
						end
					end
				end
				if not data and path then
					local ok, value = pcall(readfile, path)
					data = if ok and type(value) == "string" then value else nil
				end
				name = name or (path and path:match("([^/\\]+)$"))
				return name, data
			end
			local function safeName(text)
				text = text:gsub('[<>:"/\\|%?%*%c]', ""):match("^%s*(.-)%s*$")
				return if text == "" then "song" else text
			end

			openWindow({
				app = "lyrics", title = "Lyric Studio", width = 1040, height = 660, minWidth = 800, minHeight = 480,
				sidebarWidth = 236, background = C.window,
				build = function(win)
					local sidebar, content = win.sidebar, win.content
					local isOwner = Players.LocalPlayer and Players.LocalPlayer.UserId == MUSIC_REPO_OWNER
					local sound = macNew("Sound", {Name = "coolui_lyricstudio", Volume = 0.8, Parent = SoundService})
					local state = {song = nil, doc = nil, dirty = false, heard = nil, before = nil, selected = nil, follow = true, cleaned = false}
					table.insert(win.cleanup, function()
						sound:Destroy()
					end)

					local function chip(parent, text, props, primary)
						props = props or {}
						props.BackgroundTransparency = 0
						props.BackgroundColor3 = if primary then C.accent else C.line
						props.Size = props.Size or UDim2.fromOffset(math.max(64, #text * 7 + 26), 30)
						local button = macButton(parent, props)
						if not primary then
							button.BackgroundTransparency = 0.92
						end
						macCorner(button, 8)
						local label = macLabel(button, text, 13, Enum.FontWeight.Medium, if primary then Color3.new(1, 1, 1) else C.ink, {
							Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = (props.ZIndex or 3) + 1,
						})
						return button, label
					end
					local function setEnabled(button, enabled)
						button.Active = enabled
						button.AutoButtonColor = false
						for _, child in ipairs(button:GetChildren()) do
							if child:IsA("TextLabel") then
								child.TextTransparency = if enabled then 0 else 0.6
							end
						end
					end

					-- ---- The sidebar: songs in Music, by category ----
					-- (below the traffic lights)
					macLabel(sidebar, "Songs", 13, Enum.FontWeight.SemiBold, C.inkSoft, {Position = UDim2.fromOffset(14, 50), Size = UDim2.new(1, -28, 0, 18), ZIndex = 3})
					local songList = macNew("ScrollingFrame", {
						BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 74), Size = UDim2.new(1, 0, 1, -156),
						CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4,
						ScrollBarImageColor3 = C.inkSoft, ZIndex = 3, Parent = sidebar,
					})
					macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2), Parent = songList})
					macNew("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = songList})
					local openButton = chip(sidebar, "Open File…", {Position = UDim2.new(0, 10, 1, -76), Size = UDim2.new(0.5, -13, 0, 32), ZIndex = 3}, true)
					local soundButton = chip(sidebar, "Sound ID…", {Position = UDim2.new(0.5, 3, 1, -76), Size = UDim2.new(0.5, -13, 0, 32), ZIndex = 3}, true)
					local reloadButton = chip(sidebar, "Reload Songs", {Position = UDim2.new(0, 10, 1, -40), Size = UDim2.new(1, -20, 0, 30), ZIndex = 3})

					-- ---- The header: cover, title, buttons ----
					local cover = macNew("Frame", {BackgroundColor3 = C.line, BackgroundTransparency = 0.9, Position = UDim2.fromOffset(16, 12), Size = UDim2.fromOffset(64, 64), ZIndex = 3, Parent = content})
					macCorner(cover, 10)
					macImage(cover, I.music, 26, C.inkSoft, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 4})
					local coverImage = macNew("ImageLabel", {BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 5, Parent = cover})
					macCorner(coverImage, 10)
					-- (the cover is a button too: it opens Cover)
					local coverButton = macButton(cover, {Size = UDim2.fromScale(1, 1), ZIndex = 6})
					local titleLabel = macLabel(content, "Lyric Studio", 18, Enum.FontWeight.Bold, C.ink, {
						Position = UDim2.fromOffset(94, 14), Size = UDim2.new(1, -94 - 500, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3,
					})
					local artistLabel = macLabel(content, "", 13, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(94, 38), Size = UDim2.new(1, -94 - 500, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3,
					})
					local statusLabel = macLabel(content, "", 12, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(94, 58), Size = UDim2.new(1, -110, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3,
					})
					local actions = macNew("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 16), Size = UDim2.fromOffset(500, 30), ZIndex = 3, Parent = content})
					macNew("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
						SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = actions,
					})
					local coverChip = chip(actions, "Cover", {LayoutOrder = 0, ZIndex = 3})
					local syncButton = chip(actions, "Auto-Sync", {LayoutOrder = 1, ZIndex = 3})
					local cleanButton = chip(actions, "✨ Clean Up", {LayoutOrder = 2, ZIndex = 3})
					local saveButton, saveLabel = chip(actions, "Save", {LayoutOrder = 3, ZIndex = 3}, true)
					local uploadButton = chip(actions, "Upload", {LayoutOrder = 4, ZIndex = 3, Visible = isOwner})

					-- ---- Playing it ----
					local playerBar = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 88), Size = UDim2.new(1, -32, 0, 34), ZIndex = 3, Parent = content})
					local playButton = macButton(playerBar, {Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 0, BackgroundColor3 = C.accent, ZIndex = 3})
					macCorner(playButton, UDim.new(1, 0))
					local playIcon = macImage(playButton, I.play, 16, Color3.new(1, 1, 1), {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.53, 0.5), ZIndex = 4})
					local timeLabel = macLabel(playerBar, "0:00.00 / 0:00", 13, Enum.FontWeight.Medium, C.inkSoft, {Position = UDim2.fromOffset(46, 0), Size = UDim2.fromOffset(130, 34), ZIndex = 3})
					local seekBar = macButton(playerBar, {Position = UDim2.new(0, 184, 0.5, -8), Size = UDim2.new(1, -184 - 96, 0, 16), ZIndex = 3})
					local track = macNew("Frame", {BackgroundColor3 = C.track, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 4), ZIndex = 3, Parent = seekBar})
					macCorner(track, UDim.new(1, 0))
					local fill = macNew("Frame", {BackgroundColor3 = C.accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 4, Parent = track})
					macCorner(fill, UDim.new(1, 0))
					local followButton, followLabel = chip(playerBar, "Follow ✓", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 2), Size = UDim2.fromOffset(84, 30), ZIndex = 3})

					-- ---- The lines ----
					local list = macNew("ScrollingFrame", {
						BackgroundColor3 = C.surface, BorderSizePixel = 0, Position = UDim2.fromOffset(16, 132), Size = UDim2.new(1, -32, 1, -132 - 56),
						CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5,
						ScrollBarImageColor3 = C.inkSoft, ZIndex = 3, Parent = content,
					})
					macCorner(list, 10)
					macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = list})
					macNew("UIPadding", {PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = list})
					local emptyLabel = macLabel(content, "Pick a song on the left, or press Open File… to bring one in from your PC.", 14, Enum.FontWeight.Regular, C.inkSoft, {
						AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 40), Size = UDim2.new(1, -80, 0, 60),
						TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, ZIndex = 4,
					})

					-- ---- Tools under the lines ----
					local tools = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, 16, 1, -46), Size = UDim2.new(1, -32, 0, 34), ZIndex = 3, Parent = content})
					macNew("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center, Parent = tools})
					local addButton = chip(tools, "+ Line", {LayoutOrder = 1, ZIndex = 3})
					local earlierButton = chip(tools, "− 0.1 s", {LayoutOrder = 2, ZIndex = 3})
					local laterButton = chip(tools, "+ 0.1 s", {LayoutOrder = 3, ZIndex = 3})
					local stampButton = chip(tools, "Start Here", {LayoutOrder = 4, ZIndex = 3})
					local undoButton = chip(tools, "Undo Clean Up", {LayoutOrder = 5, ZIndex = 3, Visible = false})
					local revertButton = chip(tools, "Revert", {LayoutOrder = 6, ZIndex = 3, Visible = false})
					macLabel(tools, "Click a time to jump there. Start Here sets the chosen line to start where the song is.", 12, Enum.FontWeight.Regular, C.inkSoft, {
						Size = UDim2.new(1, -520, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 9, ZIndex = 3,
					})

					local function setStatus(text)
						statusLabel.Text = text or ""
					end
					local scheduleSave -- (Autosave, further down)
					local function markDirty()
						state.dirty = true
						saveLabel.Text = "Save •"
						if scheduleSave then
							scheduleSave()
						end
					end
					local function markSaved()
						state.dirty = false
						saveLabel.Text = "Save"
					end

					-- ---- Rows ----
					local rows = {}
					local rebuildRows
					local function paintRows(current)
						for index, row in pairs(rows) do
							local chosen = state.selected == index
							row.frame.BackgroundTransparency = if index == current then 0.88 elseif chosen then 0.93 else 1
							row.frame.BackgroundColor3 = if index == current then C.accent else C.line
							row.time.TextColor3 = if index == current then C.accent else C.inkSoft
						end
					end
					local function select(index)
						state.selected = index
						paintRows(state.current)
					end
					function rebuildRows()
						for _, row in pairs(rows) do
							row.frame:Destroy()
						end
						table.clear(rows)
						local doc = state.doc
						emptyLabel.Visible = doc == nil or #doc.Lyrics == 0
						if doc and #doc.Lyrics == 0 then
							emptyLabel.Text = "No lyrics yet. Press Auto-Sync to make them, or + Line to type them in while it plays."
						elseif not doc then
							emptyLabel.Text = "Pick a song on the left, or press Open File… to bring one in from your PC."
						end
						if not doc then
							return
						end
						for index, entry in ipairs(doc.Lyrics) do
							if entry.Id ~= "CERTIFICATION" then
								local frame = macNew("Frame", {BackgroundColor3 = C.line, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = index, ZIndex = 4, Parent = list})
								local timeButton = macButton(frame, {Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(78, 34), ZIndex = 5})
								local time = macLabel(timeButton, timeText(tonumber(entry.TimeStart)), 13, Enum.FontWeight.Medium, C.inkSoft, {Size = UDim2.fromScale(1, 1), ZIndex = 6})
								timeButton.MouseButton1Click:Connect(function()
									select(index)
									sound.TimePosition = tonumber(entry.TimeStart) or 0
								end)
								if entry.Line:match("%S") then
									local box = macNew("TextBox", {
										BackgroundTransparency = 1, ClearTextOnFocus = false, Text = entry.Line, TextColor3 = C.ink, PlaceholderText = "(a line)",
										PlaceholderColor3 = C.inkSoft, FontFace = macFont(Enum.FontWeight.Regular), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
										TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(92, 0), Size = UDim2.new(1, -92 - 40, 1, 0), ZIndex = 5, Parent = frame,
									})
									box.Focused:Connect(function()
										select(index)
									end)
									box.FocusLost:Connect(function()
										local text = box.Text:match("^%s*(.-)%s*$")
										if text ~= entry.Line then
											entry.Line = if text == "" then entry.Line else text
											box.Text = entry.Line
											markDirty()
										end
									end)
								else
									macLabel(frame, "♪  instrumental", 13, Enum.FontWeight.Regular, C.inkSoft, {Position = UDim2.fromOffset(92, 0), Size = UDim2.new(1, -132, 1, 0), ZIndex = 5})
								end
								local remove = macButton(frame, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(26, 26), ZIndex = 5})
								macImage(remove, I.close, 14, C.inkSoft, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 6})
								remove.MouseButton1Click:Connect(function()
									local previous = doc.Lyrics[index - 1]
									table.remove(doc.Lyrics, index)
									-- (the line before now holds until the one after)
									local nextEntry = doc.Lyrics[index]
									if previous and nextEntry then
										previous.TimeEnd = nextEntry.TimeStart
									end
									state.selected = nil
									markDirty()
									rebuildRows()
								end)
								rows[index] = {frame = frame, time = time}
							end
						end
						paintRows(state.current)
					end
					-- A line's start: kept between its neighbours, and the line before
					-- held until it
					local function setStart(index, seconds)
						local entries = state.doc and state.doc.Lyrics
						local entry = entries and entries[index]
						if not entry then
							return
						end
						local previous, nextEntry = entries[index - 1], entries[index + 1]
						local low = if previous then (tonumber(previous.TimeStart) or 0) + 0.05 else 0
						local high = if nextEntry and nextEntry.Id ~= "CERTIFICATION" then (tonumber(nextEntry.TimeStart) or math.huge) - 0.05 else math.huge
						local start = round3(math.clamp(seconds, low, math.max(low, high)))
						local oldStart = tonumber(entry.TimeStart) or 0
						entry.TimeStart = start
						if previous and ((tonumber(previous.TimeEnd) or 0) > start or math.abs((tonumber(previous.TimeEnd) or 0) - oldStart) < 0.01) then
							previous.TimeEnd = start
						end
						if (tonumber(entry.TimeEnd) or 0) <= start then
							entry.TimeEnd = if nextEntry then nextEntry.TimeStart else start + 3
						end
						if rows[index] then
							rows[index].time.Text = timeText(start)
						end
						markDirty()
					end

					-- ---- Sheets (a panel over the window for each step) ----
					local sheet = nil
					local function closeSheet()
						if sheet then
							sheet:Destroy()
							sheet = nil
						end
					end
					local function openSheet(title, text)
						closeSheet()
						local shade = macButton(content, {BackgroundTransparency = 0.45, BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), ZIndex = 20})
						sheet = shade
						local panel = macNew("Frame", {
							BackgroundColor3 = C.window, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
							Size = UDim2.fromOffset(480, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 21, Parent = shade,
						})
						macCorner(panel, 14)
						macStroke(panel, C.line, 0.85, 1)
						macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = panel})
						macNew("UIPadding", {PaddingLeft = UDim.new(0, 20), PaddingRight = UDim.new(0, 20), PaddingTop = UDim.new(0, 18), PaddingBottom = UDim.new(0, 18), Parent = panel})
						macLabel(panel, title, 17, Enum.FontWeight.Bold, C.ink, {Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 1, ZIndex = 22})
						if text then
							local label = macLabel(panel, text, 13, Enum.FontWeight.Regular, C.inkSoft, {
								Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = 2, ZIndex = 22,
								TextYAlignment = Enum.TextYAlignment.Top,
							})
							-- (a few pixels spare: under the desktop's scaling Roblox can size
							-- wrapped text a hair short and then drop its last line)
							macNew("UIPadding", {PaddingBottom = UDim.new(0, 4), Parent = label})
						end
						return panel
					end
					local function sheetField(panel, placeholder, order, height)
						local box = macNew("TextBox", {
							BackgroundColor3 = C.line, BackgroundTransparency = 0.93, ClearTextOnFocus = false, Text = "", PlaceholderText = placeholder,
							PlaceholderColor3 = C.inkSoft, TextColor3 = C.ink, FontFace = macFont(Enum.FontWeight.Regular), TextSize = 14,
							TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = if height then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center,
							MultiLine = height ~= nil, TextWrapped = height ~= nil, ClipsDescendants = true,
							Size = UDim2.new(1, 0, 0, height or 34), LayoutOrder = order, ZIndex = 22, Parent = panel,
						})
						macCorner(box, 8)
						macNew("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, if height then 8 else 0), Parent = box})
						return box
					end
					local function sheetButtons(panel, order, okText)
						local row = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = order, ZIndex = 22, Parent = panel})
						macNew("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = row})
						local cancel = chip(row, "Cancel", {LayoutOrder = 1, ZIndex = 22})
						local ok = chip(row, okText, {LayoutOrder = 2, ZIndex = 22}, true)
						cancel.MouseButton1Click:Connect(closeSheet)
						return ok, cancel
					end
					local function sheetStatus(panel, order)
						return macLabel(panel, "", 13, Enum.FontWeight.Medium, C.ink, {
							Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = order, ZIndex = 22,
						})
					end
					-- A key's row: masked when there's one, a field to paste it otherwise
					local function keyRow(panel, store, order, placeholder)
						local holder = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order, ZIndex = 22, Parent = panel})
						local shown = macLabel(holder, "", 13, Enum.FontWeight.Regular, C.inkSoft, {Size = UDim2.new(1, -90, 1, 0), ZIndex = 22})
						local box = sheetField(holder, placeholder, 1)
						box.Size = UDim2.new(1, -90, 1, 0)
						local change = chip(holder, "Change", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 2), Size = UDim2.fromOffset(80, 30), ZIndex = 22})
						local function paint()
							local value = store.read()
							shown.Text = if value then "Key: " .. masked(value) else ""
							shown.Visible = value ~= nil
							box.Visible = value == nil
							change.Visible = value ~= nil
						end
						box.FocusLost:Connect(function()
							local value = box.Text:match("^%s*(.-)%s*$")
							box.Text = ""
							if value ~= "" then
								store.save(value)
							end
							paint()
						end)
						change.MouseButton1Click:Connect(function()
							shown.Visible, change.Visible, box.Visible = false, false, true
							box:CaptureFocus()
						end)
						paint()
					end

					-- ---- Songs ----
					local openCover -- (Cover, further down)
					local function songsByCategory()
						local root = readLibrary()
						local groups = {}
						local function walk(node, label)
							if #node.songs > 0 then
								table.insert(groups, {title = label, node = node})
							end
							for _, child in ipairs(node.children) do
								walk(child, if node == root then child.title else label .. " › " .. child.title)
							end
						end
						walk(root, "Music")
						return groups
					end
					local function lyricsFileFor(song)
						if song.lyrics and macExtension(song.lyrics) == "json" then
							return song.lyrics
						end
						return song.path:gsub("%.%w+$", "") .. ".lyrics.json"
					end
					local function loadDocument(song)
						if song.lyrics then
							if macExtension(song.lyrics) == "json" then
								local ok, raw = pcall(readfile, song.lyrics)
								local doc = ok and decode(raw)
								if type(doc) == "table" and type(doc.Lyrics) == "table" then
									for _, entry in ipairs(doc.Lyrics) do
										entry.Line = tostring(entry.Line or "")
										entry.TimeStart = tonumber(entry.TimeStart) or 0
										entry.TimeEnd = tonumber(entry.TimeEnd) or entry.TimeStart
									end
									return doc
								end
							end
							local lyrics = readLyrics(song.lyrics)
							if lyrics then
								local lines = {}
								for _, line in ipairs(lyrics.lines) do
									if line.start and line.text ~= "" then
										table.insert(lines, {text = line.text, start = line.start, finish = line.finish or line.start + 3})
									end
								end
								if #lines > 0 then
									return buildDocument(lines, nil)
								end
							end
						end
						return {SoundId = 0, Lyrics = {}, Unsynced = false}
					end
					local songRows = {}
					local function paintSongs()
						for path, row in pairs(songRows) do
							row.BackgroundTransparency = if state.song and state.song.path == path then 0.85 else 1
						end
					end
					local save -- (Save, further down)
					local function openSong(song)
						-- (changes not saved yet save themselves first)
						if state.dirty and state.song and not save(true) then
							return
						end
						sound:Stop()
						state.song, state.doc, state.heard, state.before, state.selected, state.cleaned = song, loadDocument(song), nil, nil, nil, false
						-- (what Revert goes back to)
						state.opened, state.openedLyrics = HttpService:JSONDecode(HttpService:JSONEncode(state.doc)), song.lyrics
						state.backedUp = false
						undoButton.Visible = false
						revertButton.Visible = false
						markSaved()
						titleLabel.Text = song.title
						artistLabel.Text = if song.artist and song.artist ~= "" then song.artist .. "  ·  " .. song.category.title else song.category.title
						local count = 0
						for _, entry in ipairs(state.doc.Lyrics) do
							if isLyric(entry) then
								count += 1
							end
						end
						setStatus(if count > 0 then count .. " lyric lines" else "No lyrics yet")
						coverImage.Visible = false
						local picture = if song.image ~= nil then song.image else song.category.image
						if picture ~= nil then
							showImage(coverImage, picture, song.category.path)
						end
						local okAsset, asset = pcall(macSongAsset, song)
						sound.SoundId = if okAsset then asset else ""
						sound.TimePosition = 0
						paintSongs()
						rebuildRows()
					end
					local function fillSongs(selectPath)
						for _, child in ipairs(songList:GetChildren()) do
							if child:IsA("GuiObject") then
								child:Destroy()
							end
						end
						table.clear(songRows)
						local order = 0
						local found = nil
						for _, group in ipairs(songsByCategory()) do
							order += 1
							local node = group.node
							if node.parent then
								-- (a category: click it to set its cover)
								local header = macButton(songList, {Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, BackgroundColor3 = C.line, LayoutOrder = order, ZIndex = 4})
								macCorner(header, 7)
								local thumb = macNew("ImageLabel", {BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Position = UDim2.fromOffset(2, 4), Size = UDim2.fromOffset(18, 18), Visible = false, ZIndex = 5, Parent = header})
								macCorner(thumb, 4)
								if node.image ~= nil then
									showImage(thumb, node.image, node.path)
								end
								macLabel(header, group.title, 12, Enum.FontWeight.SemiBold, C.inkSoft, {
									Position = UDim2.fromOffset(if node.image ~= nil then 26 else 2, 0), Size = UDim2.new(1, if node.image ~= nil then -50 else -26, 1, 0),
									TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5,
								})
								local icon = macImage(header, I.image, 13, C.inkSoft, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), ImageTransparency = 0.6, ZIndex = 5})
								header.MouseEnter:Connect(function()
									header.BackgroundTransparency, icon.ImageTransparency = 0.93, 0
								end)
								header.MouseLeave:Connect(function()
									header.BackgroundTransparency, icon.ImageTransparency = 1, 0.6
								end)
								header.MouseButton1Click:Connect(function()
									openCover({category = node})
								end)
							else
								macLabel(songList, group.title, 12, Enum.FontWeight.SemiBold, C.inkSoft, {Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order, ZIndex = 4, TextTruncate = Enum.TextTruncate.AtEnd})
							end
							for _, song in ipairs(group.node.songs) do
								order += 1
								local row = macButton(songList, {Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, BackgroundColor3 = C.accent, LayoutOrder = order, ZIndex = 4})
								macCorner(row, 7)
								macLabel(row, song.title, 13, Enum.FontWeight.Regular, C.ink, {Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -34, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5})
								if song.lyrics then
									macImage(row, I.check, 13, C.inkSoft, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), ZIndex = 5})
								end
								row.MouseButton1Click:Connect(function()
									openSong(song)
								end)
								songRows[song.path] = row
								if selectPath and song.path:lower() == selectPath:lower() then
									found = song
								end
							end
						end
						paintSongs()
						return found
					end
					fillSongs()
					reloadButton.MouseButton1Click:Connect(function()
						fillSongs()
					end)

					-- ---- Playing, and following the line being sung ----
					local function setPlaying(playing)
						if playing then
							for _, other in ipairs(SoundService:GetChildren()) do
								if other:IsA("Sound") and other.Name == "coolui_mac_music" and other.IsPlaying then
									other:Pause()
								end
							end
							if sound.TimePosition > 0 then
								sound:Resume()
							else
								sound:Play()
							end
						else
							sound:Pause()
						end
					end
					playButton.MouseButton1Click:Connect(function()
						if state.song then
							setPlaying(not sound.IsPlaying)
						end
					end)
					seekBar.MouseButton1Down:Connect(function(x)
						if sound.TimeLength > 0 then
							sound.TimePosition = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1) * sound.TimeLength
						end
					end)
					followButton.MouseButton1Click:Connect(function()
						state.follow = not state.follow
						followLabel.Text = if state.follow then "Follow ✓" else "Follow"
					end)
					table.insert(win.cleanup, RunService.Heartbeat:Connect(function()
						local now = sound.TimePosition
						playIcon.Image = if sound.IsPlaying then I.pause else I.play
						timeLabel.Text = timeText(now) .. " / " .. clockText(sound.TimeLength)
						fill.Size = UDim2.fromScale(if sound.TimeLength > 0 then now / sound.TimeLength else 0, 1)
						local doc = state.doc
						if not doc then
							return
						end
						local current = nil
						for index, entry in ipairs(doc.Lyrics) do
							if entry.Id ~= "CERTIFICATION" and (tonumber(entry.TimeStart) or 0) <= now then
								current = index
							end
						end
						if current ~= state.current then
							state.current = current
							paintRows(current)
							local row = current and rows[current]
							if row and state.follow and sound.IsPlaying then
								local top = row.frame.AbsolutePosition.Y - list.AbsolutePosition.Y + list.CanvasPosition.Y
								local target = math.max(0, top - list.AbsoluteSize.Y * 0.35)
								TweenService:Create(list, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CanvasPosition = Vector2.new(0, target)}):Play()
							end
						end
					end))

					-- ---- Editing tools ----
					addButton.MouseButton1Click:Connect(function()
						if not state.doc then
							return
						end
						local entries = state.doc.Lyrics
						local at = sound.TimePosition
						local place = 1
						for index, entry in ipairs(entries) do
							if entry.Id ~= "CERTIFICATION" and (tonumber(entry.TimeStart) or 0) <= at then
								place = index + 1
							end
						end
						local nextEntry = entries[place]
						local entry = {
							RightAligned = false, Line = "New line", Id = "L0", TimeStart = round3(at),
							TimeEnd = round3(if nextEntry then nextEntry.TimeStart else at + 3), Adlibs = {},
						}
						local previous = entries[place - 1]
						if previous and (tonumber(previous.TimeEnd) or 0) > entry.TimeStart then
							previous.TimeEnd = entry.TimeStart
						end
						table.insert(entries, place, entry)
						state.selected = place
						markDirty()
						rebuildRows()
					end)
					earlierButton.MouseButton1Click:Connect(function()
						local entry = state.doc and state.selected and state.doc.Lyrics[state.selected]
						if entry then
							setStart(state.selected, (tonumber(entry.TimeStart) or 0) - 0.1)
						end
					end)
					laterButton.MouseButton1Click:Connect(function()
						local entry = state.doc and state.selected and state.doc.Lyrics[state.selected]
						if entry then
							setStart(state.selected, (tonumber(entry.TimeStart) or 0) + 0.1)
						end
					end)
					stampButton.MouseButton1Click:Connect(function()
						if state.doc and state.selected then
							setStart(state.selected, sound.TimePosition)
						end
					end)
					-- Undo Clean Up: the lines from before it; false if there's nothing to undo
					local function undoCleanUp()
						if not state.before then
							return false
						end
						state.doc, state.before, state.cleaned = state.before, nil, false
						undoButton.Visible = false
						markDirty()
						rebuildRows()
						setStatus("Back to the lyrics from before Clean Up.")
						return true
					end
					undoButton.MouseButton1Click:Connect(undoCleanUp)

					-- ---- Save ----
					-- The lyrics file as it was before this opening first wrote over it
					-- goes to coolui_assets/lyric_backups (one per song), since Auto-Sync
					-- and Clean Up replace every line and now save straight away
					local function backUp(song, path)
						if not (song.lyrics and macExtension(song.lyrics) == "json" and isfile(path)) then
							return
						end
						local ok, raw = pcall(readfile, path)
						if not ok or type(raw) ~= "string" or raw == "" then
							return
						end
						local folder = MACOS_FOLDER .. "/lyric_backups"
						local name = song.path:gsub("^[^/]*/", ""):gsub("%.%w+$", ""):gsub("/", " - "):gsub('[<>:"\\|%?%*%c]', "")
						pcall(function()
							if not isfolder(folder) then
								makefolder(folder)
							end
							writefile(folder .. "/" .. name .. ".lyrics.json", raw)
						end)
					end
					-- auto: an autosave (the status line keeps what it says)
					function save(auto)
						local song, doc = state.song, state.doc
						if not song or not doc then
							return false
						end
						renumber(doc)
						local path = lyricsFileFor(song)
						if not state.backedUp then
							backUp(song, path)
							state.backedUp = true
						end
						local ok, problem = pcall(writefile, path, HttpService:JSONEncode(doc))
						if not ok then
							setStatus("Couldn't save: " .. tostring(problem))
							return false
						end
						song.lyrics = path
						markSaved()
						saveLabel.Text = "Saved"
						revertButton.Visible = state.opened ~= nil
						if not auto then
							setStatus("Saved next to the song. Music shows these lyrics now.")
						end
						return true
					end
					saveButton.MouseButton1Click:Connect(function()
						save()
					end)

					-- ---- Autosave ----
					-- Changes save themselves a moment after the last one, and before
					-- another song opens or the window closes, so closing or reloading
					-- macOS loses nothing
					local saveTicket = 0
					function scheduleSave()
						saveTicket += 1
						local ticket, song = saveTicket, state.song
						task.delay(1.5, function()
							if ticket == saveTicket and state.dirty and state.song == song and not win.closed then
								save(true)
							end
						end)
					end
					table.insert(win.cleanup, function()
						if state.dirty then
							save(true)
						end
					end)
					-- Revert: the lyrics as they were when the song was opened, after the
					-- user confirms. done(text), if given, hears what happened.
					local function openRevert(done)
						local song = state.song
						if not song or not state.opened then
							if done then
								task.spawn(done, "There's nothing to revert: the lyrics are as they were when the song was opened.")
							end
							return
						end
						local outcome = nil
						local panel = openSheet("Revert to Opened", "Put back the lyrics of “" .. song.title .. "” as they were when you opened it? Everything changed since then is dropped.")
						sheet.Destroying:Connect(function()
							if done then
								local tell = done
								done = nil
								task.spawn(tell, outcome or "The user kept the lyrics (they didn't revert).")
							end
						end)
						local go = sheetButtons(panel, 3, "Revert")
						go.MouseButton1Click:Connect(function()
							outcome = if state.song == song then "The user reverted “" .. song.title .. "” to the lyrics from when it was opened."
								else "Another song was opened meanwhile, so nothing was reverted."
							closeSheet()
							if state.song ~= song then
								return
							end
							saveTicket += 1
							local path = lyricsFileFor(song)
							if state.openedLyrics == path then
								state.doc = HttpService:JSONDecode(HttpService:JSONEncode(state.opened))
								save(true)
							else
								-- (it had no lyrics file of its own then: the one made since goes)
								if isfile(path) then
									pcall(delfile, path)
								end
								song.lyrics = state.openedLyrics
								state.doc = loadDocument(song)
								markSaved()
							end
							state.before, state.cleaned, state.selected = nil, false, nil
							undoButton.Visible, revertButton.Visible = false, false
							rebuildRows()
							setStatus("Back to the lyrics from when you opened this song.")
						end)
					end
					revertButton.MouseButton1Click:Connect(function()
						openRevert()
					end)

					-- ---- Auto-Sync ----
					-- The open song's audio goes to Groq's Whisper, and its words become
					-- the lines. report(text) says how it's going. Returns a summary, or
					-- nil and why.
					local syncing = false
					local function runAutoSync(report)
						local song = state.song
						local key = groqKey.read()
						if not song then
							return nil, "No song is open."
						elseif not key then
							return nil, "There's no Groq key yet: paste one in Auto-Sync (it's free at console.groq.com)."
						elseif syncing then
							return nil, "Auto-Sync is already running."
						end
						syncing = true
						-- (a Roblox sound is downloaded from Roblox first)
						local audio, problem = song.path, nil
						if song.soundId then
							report("Getting the sound from Roblox…")
							audio, problem = soundAudioFile(song.soundId)
						end
						local words, second = nil, problem
						if audio then
							words, second = listenToSong(key, audio, report)
						end
						syncing = false
						if state.song ~= song then
							return nil, "Another song was opened meanwhile, so nothing was changed."
						elseif not words then
							return nil, second
						end
						state.before = nil
						undoButton.Visible = false
						state.heard = words
						state.doc = buildDocument(groupWords(words), state.doc)
						markDirty()
						rebuildRows()
						local count = 0
						for _, entry in ipairs(state.doc.Lyrics) do
							if isLyric(entry) then
								count += 1
							end
						end
						return string.format("Synced %d lines from %d words%s. ✨ Clean Up can fix the line breaks.", count, #words,
							(if second.again > 0 then string.format(" (%d heard on a second listen)", second.again) else "")
							.. (if second.left > 0 then string.format(", %d quiet part%s not checked again", second.left, if second.left == 1 then "" else "s") else ""))
					end
					syncButton.MouseButton1Click:Connect(function()
						local song = state.song
						if not song then
							setStatus("Pick a song first.")
							return
						end
						local has = false
						for _, entry in ipairs(state.doc.Lyrics) do
							has = has or isLyric(entry)
						end
						local panel = openSheet("Auto-Sync", "Whisper can't run inside Roblox, so this sends the song to Groq's Whisper, which writes and times the lyrics. Any part where it hears nothing for 6 s or more is sent again on its own, which catches singing it skipped. It's free: make a key at console.groq.com (API Keys) and paste it here."
							.. (if has then " The lines below get replaced." else "") .. "\n\n" .. macGroqUsage.text(sound.TimeLength))
						keyRow(panel, groqKey, 3, "Paste your Groq key (gsk_…)")
						local status = sheetStatus(panel, 4)
						local go = sheetButtons(panel, 5, "Sync")
						local busy = false
						go.MouseButton1Click:Connect(function()
							local key = groqKey.read()
							if busy then
								return
							elseif not key then
								status.Text = "Paste a Groq key first."
								return
							end
							busy = true
							task.spawn(function()
								local function report(text)
									if status.Parent then
										status.Text = text
									elseif state.song == song then
										setStatus(text)
									end
								end
								local summary, problem = runAutoSync(report)
								busy = false
								if state.song ~= song then
									return
								end
								if not summary then
									report(problem)
									return
								end
								closeSheet()
								setStatus(summary)
							end)
						end)
					end)

					-- ---- Clean Up ----
					-- Claude fixes the open song's lines; returns a summary, or nil and why
					local cleaning = false
					local function runCleanUp(key, noteText)
						local song, doc = state.song, state.doc
						local has = false
						for _, entry in ipairs(doc and doc.Lyrics or {}) do
							has = has or isLyric(entry)
						end
						if not song or not has then
							return nil, "There are no lyric lines to clean up yet: Auto-Sync or type some first."
						elseif cleaning then
							return nil, "Clean Up is already running."
						end
						cleaning = true
						local before = HttpService:JSONDecode(HttpService:JSONEncode(doc))
						local cleaned, notes = cleanUp(key, before, state.heard, tostring(noteText or ""), song)
						cleaning = false
						if state.song ~= song then
							return nil, "Another song was opened meanwhile, so nothing was changed."
						elseif not cleaned then
							return nil, notes
						end
						local old, new, breaks = 0, 0, 0
						for _, entry in ipairs(before.Lyrics) do
							old += if isLyric(entry) then 1 else 0
						end
						for _, entry in ipairs(cleaned.Lyrics) do
							new += if isLyric(entry) then 1 else 0
							breaks += if not isLyric(entry) and entry.Id ~= "CERTIFICATION" then 1 else 0
						end
						state.before, state.doc, state.cleaned = before, cleaned, true
						undoButton.Visible = true
						markDirty()
						rebuildRows()
						local summary = string.format("Cleaned up: %d lines became %d%s. %s", old, new,
							if breaks > 0 then string.format(", with %d instrumental break%s (•••)", breaks, if breaks == 1 then "" else "s") else "", notes)
						setStatus(summary)
						return summary
					end
					cleanButton.MouseButton1Click:Connect(function()
						local doc = state.doc
						local has = false
						for _, entry in ipairs(doc and doc.Lyrics or {}) do
							has = has or isLyric(entry)
						end
						if not state.song or not has then
							setStatus("Auto-Sync or type some lines first.")
							return
						end
						local key = macClaudeKey.read()
						local panel = openSheet("Clean Up with Claude", "Claude Sonnet 5.5 puts each sung phrase on its own line, fixes misheard words and marks the instrumental parts, where Music shows •••. The timing stays Whisper's. It's billed to your Anthropic account (a few cents a song)."
							.. (if key then "" else " It uses your Claude key from System Settings > Ask, and there isn't one yet."))
						local note = sheetField(panel, "Anything else to fix? (optional) Like: the singer says Farex, not Phyrex", 3, 80)
						local status = sheetStatus(panel, 4)
						local go, cancel = sheetButtons(panel, 5, if key then "Clean Up" else "Open Settings")
						local busy = false
						go.MouseButton1Click:Connect(function()
							if busy then
								return
							end
							if not key then
								closeSheet()
								openApp("settings", {pane = "Ask"})
								return
							end
							busy = true
							setEnabled(go, false)
							status.Text = "Cleaning up… (usually under a minute)"
							task.spawn(function()
								local summary, problem = runCleanUp(key, note.Text)
								busy = false
								if not note.Parent then
									return
								elseif summary then
									closeSheet()
								else
									status.Text = problem
									setEnabled(go, true)
								end
							end)
						end)
						cancel.MouseButton1Click:Connect(closeSheet)
						note:CaptureFocus()
					end)

					-- ---- Cover: a picture, dragged into place in its square ----
					local function freshId(length)
						return (HttpService:GenerateGUID(false):gsub("%-", "")):sub(1, length):lower()
					end
					-- The cover's file, when it's a picture in the category's folder
					local function coverFile(value, folder)
						if type(value) ~= "string" or value:match("^%a[%w%+%.%-]*://") or value:match("^%s*%d+%s*$") then
							return nil
						end
						local relative = value:match("^%s*(.-)%s*$"):gsub("\\", "/"):gsub("^%./", "")
						local path = folder .. "/" .. relative
						return if relative ~= "" and fileExists(path) then path else nil
					end
					-- The header's picture: the open song's cover, or its category's
					local function paintCover()
						coverImage.Visible = false
						local song = state.song
						local picture = song and (if song.image ~= nil then song.image else song.category.image)
						if picture ~= nil then
							showImage(coverImage, picture, song.category.path)
						end
					end
					-- target: {song = song} or {category = node}. options: find (a
					-- search to show right away), note (said first), done(text) (called
					-- once the panel closes, with what happened)
					function openCover(target, options)
						options = options or {}
						local song = target and target.song
						local category = if song then song.category else target and target.category
						local outcome = nil
						local function finished()
							local done = options.done
							options.done = nil
							if done then
								task.spawn(done, outcome or "The user closed Cover without saving a picture.")
							end
						end
						if not category then
							setStatus("Pick a song first.")
							outcome = "No song is open in Lyric Studio."
							finished()
							return
						end
						local forCategory = song == nil
						-- Two pictures: the cover (a square: lists, the player) and the
						-- listening image (any shape: behind the lyrics while it plays)
						local mode = if options.mode == "listening" then "listening" else "cover"
						local listening = mode == "listening"
						local panel = openSheet(if forCategory then (if listening then "Listening Image for " else "Cover for ") .. category.title else (if listening then "Listening Image" else "Cover"),
							(if options.note then options.note .. " " else "")
							.. (if listening then
								(if forCategory then "Songs in " .. category.title .. " without one of their own show this one" else "This picture fills the lyrics screen")
									.. " while the song plays, behind the lyrics. Any shape works: wide ones fit best. Find Pictures searches the web."
								else (if forCategory then "Songs in " .. category.title .. " without a cover of their own show this one." else "Choose a picture for this song.")
									.. " Find Covers looks for album covers, or any picture on the web. If a picture isn't square, drag it to pick the part that shows."))
						local shade = sheet
						local SIZE = 240
						-- Cover / Listening Image
						local modeRow = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3, ZIndex = 22, Parent = panel})
						macNew("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
							SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = modeRow,
						})
						local coverTab = chip(modeRow, "Cover", {LayoutOrder = 1, Size = UDim2.fromOffset(120, 28), ZIndex = 22}, not listening)
						local listeningTab = chip(modeRow, "Listening Image", {LayoutOrder = 2, Size = UDim2.fromOffset(140, 28), ZIndex = 22}, listening)
						local holder = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, SIZE), LayoutOrder = 4, ZIndex = 22, Parent = panel})
						local square = macNew("Frame", {
							BackgroundColor3 = C.line, BackgroundTransparency = 0.9, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
							Size = if listening then UDim2.fromOffset(360, 202) else UDim2.fromOffset(SIZE, SIZE), ClipsDescendants = true, ZIndex = 22, Parent = holder,
						})
						macCorner(square, if listening then 10 else 0)
						local hint = macLabel(square, "No picture yet", 13, Enum.FontWeight.Medium, C.inkSoft, {
							Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 23,
						})
						local picture = macNew("ImageLabel", {
							BackgroundTransparency = 1, ScaleType = if listening then Enum.ScaleType.Crop else Enum.ScaleType.Stretch, Visible = false, ZIndex = 24, Parent = square,
						})
						local grab = macButton(square, {Size = UDim2.fromScale(1, 1), ZIndex = 25})
						-- (the covers found online, to choose from, take the square's place)
						local results = macNew("ScrollingFrame", {
							BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(),
							AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = C.inkSoft,
							Visible = false, ZIndex = 22, Parent = holder,
						})
						macNew("UIGridLayout", {
							CellSize = UDim2.fromOffset(72, 72), CellPadding = UDim2.fromOffset(8, 8),
							HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = results,
						})
						local resultsHint = macLabel(holder, "", 13, Enum.FontWeight.Medium, C.inkSoft, {
							Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Visible = false, ZIndex = 23,
						})
						local row = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 5, ZIndex = 22, Parent = panel})
						macNew("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
							SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = row,
						})
						local chooseButton = chip(row, "Choose Picture…", {LayoutOrder = 1, ZIndex = 22})
						local findButton = chip(row, if listening then "Find Pictures…" else "Find Covers…", {LayoutOrder = 2, ZIndex = 22})
						local youtubeButton = chip(row, "YouTube…", {LayoutOrder = 3, ZIndex = 22})
						local centerButton = chip(row, "Center", {LayoutOrder = 4, ZIndex = 22, Visible = not listening})
						local searchRow = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 5, Visible = false, ZIndex = 22, Parent = panel})
						local searchBox = sheetField(searchRow, "An album, a song or an artist", 1)
						searchBox.Size = UDim2.new(1, -262, 1, 0)
						-- Albums (iTunes and Deezer), Web (any picture, for songs with no
						-- album) or YouTube (a video's thumbnail: a link, or a search)
						local source = if options.source == "web" or options.source == "youtube" then options.source
							elseif listening and options.source ~= "albums" then "web" else "albums"
						local sourceButton, sourceLabel = chip(searchRow, "", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -176, 0, 2), Size = UDim2.fromOffset(80, 30), ZIndex = 22})
						local function paintSource()
							sourceLabel.Text = if source == "web" then "Web" elseif source == "youtube" then "YouTube" else "Albums"
							searchBox.PlaceholderText = if source == "web" then "Anything: a song, a video, a picture"
								elseif source == "youtube" then "A YouTube link, or a video to search for"
								else "An album, a song or an artist"
						end
						paintSource()
						local searchButton = chip(searchRow, "Search", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -88, 0, 2), Size = UDim2.fromOffset(80, 30), ZIndex = 22}, true)
						local backButton = chip(searchRow, "Back", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 2), Size = UDim2.fromOffset(80, 30), ZIndex = 22})
						local status = sheetStatus(panel, 6)
						local saveCover = sheetButtons(panel, 7, "Save")

						local open = true
						-- picture: the openPicture result shown; temps: files made here, deleted at the end
						local current = {picture = nil, temp = nil, temps = {}, width = 0, height = 0, focusX = 0.5, focusY = 0.5, from = nil}
						local thumbs = {}
						local function place()
							if not current.picture then
								picture.Visible, hint.Visible = false, true
								return
							end
							if listening then
								picture.Size, picture.Position = UDim2.fromScale(1, 1), UDim2.new()
							else
								local wide = current.width >= current.height
								local width = if wide then SIZE * current.width / current.height else SIZE
								local height = if wide then SIZE else SIZE * current.height / current.width
								picture.Size = UDim2.fromOffset(width, height)
								picture.Position = UDim2.fromOffset(-(width - SIZE) * current.focusX, -(height - SIZE) * current.focusY)
							end
							picture.Visible, hint.Visible = true, false
						end
						-- Shows a picture file; for a cover, one Roblox can't edit (too big,
						-- say) is first shrunk by the PC helper if it's running
						local function load(path)
							local opened, problem = openPicture(path)
							if opened and not opened.pixels and not listening then
								local smaller = shrinkPicture(path, opened.data, 1024)
								if smaller then
									table.insert(current.temps, smaller)
									local again = openPicture(smaller)
									if again and again.pixels then
										opened = again
									end
								end
							end
							if not opened then
								status.Text = "That picture couldn't be opened: " .. problem .. "."
								return false
							end
							current.picture, current.width, current.height = opened, opened.width, opened.height
							current.focusX, current.focusY, current.from = 0.5, 0.5, nil
							local ok, asset = pcall(macCustomAsset, opened.path)
							picture.Image = if ok then asset else ""
							place()
							status.Text = if listening then "Press Save to show it behind the lyrics."
								elseif not opened.pixels then "Roblox can't crop this one (" .. tostring(opened.problem) .. "), so it'll show from the middle. Start the PC helper to crop big pictures."
								elseif current.width == current.height then "It's square already."
								else "Drag it to pick the part that shows."
							return true
						end
						-- A picture saved to try: the last one goes
						local function keep(path)
							if load(path) then
								if current.temp then
									pcall(delfile, current.temp)
								end
								current.temp = path
								return true
							end
							pcall(delfile, path)
							return false
						end
						local field = if listening then "listening" else "image"
						local existing = coverFile((song or category)[field], category.path)
						if existing then
							load(existing)
						end

						-- Dragging moves the picture inside the square
						local dragging = nil
						grab.MouseButton1Down:Connect(function()
							if current.picture and current.picture.pixels and not listening then
								dragging = {start = UserInputService:GetMouseLocation(), x = current.focusX, y = current.focusY}
							end
						end)
						local moved = UserInputService.InputChanged:Connect(function(input)
							if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
								local delta = (UserInputService:GetMouseLocation() - dragging.start) / getScale()
								local spareX, spareY = picture.Size.X.Offset - SIZE, picture.Size.Y.Offset - SIZE
								current.focusX = if spareX > 0.5 then math.clamp(dragging.x - delta.X / spareX, 0, 1) else 0.5
								current.focusY = if spareY > 0.5 then math.clamp(dragging.y - delta.Y / spareY, 0, 1) else 0.5
								place()
							end
						end)
						local released = UserInputService.InputEnded:Connect(function(input)
							if input.UserInputType == Enum.UserInputType.MouseButton1 then
								dragging = nil
							end
						end)
						shade.Destroying:Connect(function()
							open = false
							moved:Disconnect()
							released:Disconnect()
							current.picture = nil
							if current.temp then
								pcall(delfile, current.temp)
								current.temp = nil
							end
							for _, path in ipairs(current.temps) do
								pcall(delfile, path)
							end
							for _, path in ipairs(thumbs) do
								pcall(delfile, path)
							end
							finished()
						end)

						-- ---- Finding covers online ----
						local finding = false
						local function setFinding(on)
							finding = on
							square.Visible, row.Visible = not on, not on
							results.Visible, searchRow.Visible = on, on
							resultsHint.Visible = on and resultsHint.Text ~= ""
						end
						local picking = false
						local function pick(cover)
							if picking then
								return
							end
							picking = true
							status.Text = if cover.web then "Getting that picture…" else "Getting that cover…"
							-- The picture itself, else its smaller copy. A cover wants one
							-- Roblox can crop (up to 1024 pixels a side: a bigger one is shrunk
							-- by the PC helper if it's running); failing that, the first that
							-- opens at all is used as it is.
							local chosen, spares = nil, {}
							for _, url in ipairs(cover.urls or {cover.large, cover.small}) do
								local file = downloadPicture(url, MACOS_FOLDER .. "/cover_pick_" .. freshId(8))
								if not open then
									if file then
										pcall(delfile, file)
									end
									break
								end
								local opened = file and openPicture(file)
								if opened and not opened.pixels and not listening then
									local smaller = shrinkPicture(file, opened.data, 1024)
									local again = smaller and openPicture(smaller)
									if again and again.pixels then
										pcall(delfile, file)
										file, opened = smaller, again
									elseif smaller then
										pcall(delfile, smaller)
									end
								end
								if opened and (listening or opened.pixels) then
									chosen = file
									break
								elseif file then
									table.insert(spares, {file = file, opens = opened ~= nil})
								end
							end
							for _, spare in ipairs(spares) do
								if not chosen and spare.opens and open then
									chosen = spare.file
								elseif spare.file ~= chosen then
									pcall(delfile, spare.file)
								end
							end
							picking = false
							if not open then
								if chosen then
									pcall(delfile, chosen)
								end
								return
							elseif not chosen or not keep(chosen) then
								status.Text = "That picture couldn't be downloaded or opened. Try another one."
								return
							end
							current.from = cover
							setFinding(false)
							status.Text = "“" .. cover.title .. "”" .. (if cover.artist ~= "" then (if cover.web then " from " else " by ") .. cover.artist else "")
								.. (if listening then ". Press Save to show it behind the lyrics."
									elseif not current.picture.pixels then ". Roblox can't crop this one, so it'll show from the middle."
									elseif current.width == current.height then ". Press Save to use it."
									else ". Drag it to pick the part that shows.")
						end
						local searchId = 0
						local function search(query)
							query = tostring(query or ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
							if query == "" then
								resultsHint.Text = "Type what to look for."
								resultsHint.Visible = finding
								return 0
							end
							searchId += 1
							local id = searchId
							for _, child in ipairs(results:GetChildren()) do
								if child:IsA("GuiObject") then
									child:Destroy()
								end
							end
							resultsHint.Text = if source == "web" then "Looking on the web…" elseif source == "youtube" then "Looking on YouTube…" else "Looking for covers…"
							resultsHint.Visible = finding
							local found, problem = nil, nil
							if source == "web" then
								found = findWebPictures(query)
							elseif source == "youtube" then
								found, problem = findYouTubeThumbnails(query)
							else
								found = findCovers(query)
							end
							found = found or {}
							if id ~= searchId or not open then
								return 0
							end
							resultsHint.Text = if #found > 0 then ""
								elseif problem then problem
								elseif source == "web" then "Nothing found on the web for “" .. query .. "”."
								elseif source == "youtube" then "Nothing found on YouTube for “" .. query .. "”."
								else "No album covers for “" .. query .. "”. Try the album's name, or Web for any picture."
							resultsHint.Visible = finding and #found == 0
							status.Text = if #found == 0 then ""
								elseif source == "youtube" then "Pick a video's thumbnail (point at one to see which video)."
								elseif source == "web" then "Pick a picture (point at one to see where it's from)."
								else "Pick a cover (point at one to see its album)."
							for index, cover in ipairs(found) do
								local cell = macButton(results, {BackgroundTransparency = 0.9, BackgroundColor3 = C.line, LayoutOrder = index, ZIndex = 23})
								macCorner(cell, 8)
								local image = macNew("ImageLabel", {BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1), ZIndex = 24, Parent = cell})
								macCorner(image, 8)
								task.spawn(function()
									local path = downloadPicture(cover.small, MACOS_FOLDER .. "/cover_thumb_" .. freshId(8))
									if path and not open then
										pcall(delfile, path)
									elseif path then
										table.insert(thumbs, path)
										local ok, asset = pcall(macCustomAsset, path)
										image.Image = if ok then asset else ""
									end
								end)
								cell.MouseEnter:Connect(function()
									status.Text = "“" .. cover.title .. "”" .. (if cover.artist ~= "" then (if cover.web then " from " else " by ") .. cover.artist else "")
								end)
								cell.MouseButton1Click:Connect(function()
									task.spawn(pick, cover)
								end)
							end
							return #found
						end
						local defaultQuery = if song then song.title .. (if song.artist and song.artist ~= "" then " " .. song.artist else "")
							else category.title .. (if category.artist and category.artist ~= "" then " " .. category.artist else "")
						findButton.MouseButton1Click:Connect(function()
							if searchBox.Text == "" then
								searchBox.Text = defaultQuery
							end
							setFinding(true)
							if #results:GetChildren() <= 1 then
								task.spawn(search, searchBox.Text)
							end
						end)
						youtubeButton.MouseButton1Click:Connect(function()
							if searchBox.Text == "" then
								searchBox.Text = defaultQuery
							end
							source = "youtube"
							paintSource()
							setFinding(true)
							task.spawn(search, searchBox.Text)
						end)
						searchButton.MouseButton1Click:Connect(function()
							task.spawn(search, searchBox.Text)
						end)
						sourceButton.MouseButton1Click:Connect(function()
							-- (Albums, then Web, then YouTube)
							source = if source == "albums" then "web" elseif source == "web" then "youtube" else "albums"
							paintSource()
							task.spawn(search, searchBox.Text)
						end)
						searchBox.FocusLost:Connect(function(enter)
							if enter then
								task.spawn(search, searchBox.Text)
							end
						end)
						backButton.MouseButton1Click:Connect(function()
							setFinding(false)
						end)

						chooseButton.MouseButton1Click:Connect(function()
							if type(openfiledialog) ~= "function" then
								status.Text = "This executor has no file picker. Put a picture named like the song in its folder instead."
								return
							end
							local okPick, picked = pcall(openfiledialog)
							if not okPick or not picked then
								return
							end
							local name, data = readPicked(picked)
							local extension = name and macExtension(name) or ""
							local other = ({webp = true, gif = true, bmp = true, tif = true, tiff = true, heic = true})[extension]
							if not data or not (MAC_IMAGE_EXTENSIONS[extension] or other) then
								status.Text = "Choose a picture (PNG or JPEG; WebP and GIF too with the PC helper running)."
								return
							end
							-- (a fresh name each time, or Roblox would show the last picture again)
							local temp = MACOS_FOLDER .. "/cover_pick_" .. freshId(8) .. "." .. extension
							if not pcall(writefile, temp, data) then
								status.Text = "That picture couldn't be read."
								return
							end
							if other then
								-- (Roblox only shows PNGs and JPEGs: the PC helper turns it into one)
								status.Text = "Turning it into a JPEG…"
								local converted = shrinkPicture(temp, data, 4096)
								pcall(delfile, temp)
								if not converted then
									status.Text = "That's a ." .. extension .. " picture: Roblox only shows PNGs and JPEGs. Start the PC helper to use it, or pick another."
									return
								end
								temp = converted
							end
							keep(temp)
						end)
						centerButton.MouseButton1Click:Connect(function()
							current.focusX, current.focusY = 0.5, 0.5
							place()
						end)
						-- Cover / Listening Image: the panel again, the other way (Ask, if
						-- it's waiting, hears when that one closes)
						local function switchMode(to)
							if to == mode then
								return
							end
							local reopened = table.clone(options)
							reopened.mode = to
							reopened.find = nil
							options.done = nil
							closeSheet()
							openCover(target, reopened)
						end
						coverTab.MouseButton1Click:Connect(function()
							switchMode("cover")
						end)
						listeningTab.MouseButton1Click:Connect(function()
							switchMode("listening")
						end)
						local saving = false
						local function saveNow()
							if saving then
								return
							elseif not current.picture then
								status.Text = if finding then "Pick one of the pictures first." else "Choose a picture first."
								return
							end
							saving = true
							status.Text = "Saving…"
							task.spawn(function()
								-- A cover is cropped to its square (as a PNG); a listening image,
								-- or a cover Roblox can't crop, is kept as the file it is
								local data, extension = current.picture.data, (current.picture.path:match("%.(%w+)$") or "png"):lower()
								if not listening and current.picture.pixels then
									local okPng, png = pcall(squarePng, current.picture, current.focusX, current.focusY)
									if not okPng then
										saving = false
										status.Text = "Couldn't make the cover: " .. tostring(png)
										return
									end
									data, extension = png, "png"
								end
								extension = if extension == "jpeg" then "jpg" else extension
								local folder = category.path
								local bare = if song then (song.file:gsub("%.%w+$", "")) else nil
								local kind = if listening then "listening" else "cover"
								local name = (if song then bare .. " " .. kind .. "-" else kind .. "-") .. freshId(6) .. "." .. extension
								local okWrite, problem = pcall(function()
									writefile(folder .. "/" .. name, data)
									-- info.json: the song (added if it isn't there) or the category, with this cover
									local infoPath = folder .. "/info.json"
									local infoText = if fileExists(infoPath) then readfile(infoPath)
										else '{\n  "title": ' .. quoted(category.title) .. ',\n  "songs": {}\n}\n'
									local merged = if song then withSong(infoText, song.file, song.title, song.artist or "") or infoText else infoText
									local covered, coverProblem = withCover(merged, if song then song.file else nil, name, if listening then "listening" else nil)
									if not covered then
										error(coverProblem, 0)
									end
									writefile(infoPath, covered)
									-- (and the picture this replaces, if Lyric Studio made it)
									for _, entry in ipairs(macListFolder(folder)) do
										if not entry.folder and entry.name ~= name and (if song then madeCover(entry.name, bare, kind) else madeCategoryCover(entry.name, kind)) then
											pcall(delfile, entry.path)
										end
									end
								end)
								saving = false
								if not okWrite then
									pcall(delfile, folder .. "/" .. name)
									status.Text = "Couldn't save the cover: " .. tostring(problem)
									return
								end
								local from = if current.from then " (“" .. current.from.title .. "”" .. (if current.from.artist ~= "" then " by " .. current.from.artist else "") .. ")" else ""
								local what = if listening then "listening image" else "cover"
								local who = if options.choose then "Ask saved a " else "The user saved a "
								if song then
									song[field] = name
									outcome = who .. what .. " for “" .. song.title .. "”" .. from .. "."
								else
									category[field] = name
									if state.song and state.song.category.path == category.path then
										state.song.category[field] = name
									end
									outcome = who .. what .. " for the category " .. category.title .. from .. "."
								end
								closeSheet()
								paintCover()
								if forCategory then
									fillSongs()
								end
								setStatus((if forCategory then category.title .. "'s " .. what else (what:gsub("^%l", string.upper))) .. " saved. Music shows it now"
									.. (if isOwner then ", and Upload puts it on GitHub." else "."))
							end)
						end
						saveCover.MouseButton1Click:Connect(saveNow)
						if options.choose then
							-- (Ask chose the picture: it goes in as if it had been clicked,
							-- centered, then saved the way Save does)
							task.spawn(function()
								pick(options.choose)
								if open and current.picture and current.from == options.choose then
									saveNow()
								elseif open then
									outcome = "That picture couldn't be downloaded or opened, so nothing was saved."
									closeSheet()
								end
							end)
						elseif options.find then
							searchBox.Text = if tostring(options.find):match("%S") then tostring(options.find) else defaultQuery
							setFinding(true)
							task.spawn(search, searchBox.Text)
						end
						return panel
					end
					coverChip.MouseButton1Click:Connect(function()
						openCover({song = state.song})
					end)
					coverButton.MouseButton1Click:Connect(function()
						openCover({song = state.song})
					end)

					-- ---- Upload (the repo's owner) ----
					-- options: note (said first), done(text) (called once the panel
					-- closes, with what happened)
					local function openUpload(options)
						options = options or {}
						local outcome, lastProblem = nil, nil
						local function finished()
							local done = options.done
							options.done = nil
							if done then
								task.spawn(done, outcome or (if lastProblem then lastProblem .. " Then the user closed the panel." else "The user cancelled the upload."))
							end
						end
						local song = state.song
						if not isOwner or not song then
							outcome = if not song then "No song is open in Lyric Studio." else "Only the repo's owner can upload."
							finished()
							return
						end
						local relative = song.category.path:sub(#MUSIC_FOLDER + 2)
						local folder = "music/" .. (if relative ~= "" then relative .. "/" else "")
						local panel = openSheet("Upload to GitHub", (if options.note then options.note .. " " else "") .. string.format(
							"Puts “%s”, its lyrics and its covers in %s/%s and adds it to that category's info.json. Everyone gets it the next time macOS starts. It needs a GitHub token that can write to the repo (a fine-grained token with Contents: Read and write on %s), kept in coolui_assets.",
							song.title, ASSET_REPO, folder, ASSET_REPO))
						sheet.Destroying:Connect(finished)
						keyRow(panel, githubToken, 3, "Paste your GitHub token (github_pat_…)")
						local status = sheetStatus(panel, 4)
						local go = sheetButtons(panel, 5, "Upload")
						local busy = false
						go.MouseButton1Click:Connect(function()
							local token = githubToken.read()
							if busy then
								return
							elseif not token then
								status.Text = "Paste a GitHub token first."
								return
							elseif relative == "" then
								status.Text = "Songs have to be in a category to go in the repo."
								return
							end
							if state.dirty and not save() then
								status.Text = "Couldn't save the lyrics first."
								return
							end
							busy = true
							setEnabled(go, false)
							task.spawn(function()
								local files = {}
								local function add(path, repoPath)
									local ok, data = pcall(readfile, path)
									if ok and type(data) == "string" then
										table.insert(files, {path = repoPath, data = data})
									end
								end
								add(song.path, folder .. song.file)
								local lyricsPath = lyricsFileFor(song)
								if fileExists(lyricsPath) then
									add(lyricsPath, folder .. lyricsPath:match("([^/]+)$"))
								end
								-- Its cover, when that's a picture in its folder
								local songCover = coverFile(song.image, song.category.path)
								local coverName = if songCover then (song.image:match("^%s*(.-)%s*$"):gsub("\\", "/"):gsub("^%./", "")) else nil
								if coverName then
									add(songCover, folder .. coverName)
								end
								-- And the category's, when Lyric Studio made it
								local categoryCover = coverFile(song.category.image, song.category.path)
								local categoryName = categoryCover and categoryCover:match("([^/]+)$")
								categoryName = if categoryName and madeCategoryCover(categoryName) then categoryName else nil
								if categoryName then
									add(categoryCover, folder .. categoryName)
								end
								-- Its listening image, and the category's if Lyric Studio made it
								local songListening = coverFile(song.listening, song.category.path)
								local listeningName = if songListening then songListening:match("([^/]+)$") else nil
								if listeningName then
									add(songListening, folder .. listeningName)
								end
								local categoryListening = coverFile(song.category.listening, song.category.path)
								local categoryListeningName = categoryListening and categoryListening:match("([^/]+)$")
								categoryListeningName = if categoryListeningName and madeCategoryCover(categoryListeningName, "listening") then categoryListeningName else nil
								if categoryListeningName then
									add(categoryListening, folder .. categoryListeningName)
								end
								-- info.json: the repo's own, with this song added if it isn't there
								local infoText = nil
								local escaped = folder:gsub("[^%w%-%._~/]", function(character)
									return string.format("%%%02X", string.byte(character))
								end)
								local okInfo, remote = pcall(game.HttpGet, game, ("https://raw.githubusercontent.com/%s/%s/%sinfo.json?t=%d"):format(ASSET_REPO, ASSET_BRANCH, escaped, os.time()))
								if okInfo and type(remote) == "string" and remote:match("^%s*{") then
									infoText = remote
								else
									local okLocal, localInfo = pcall(readfile, song.category.path .. "/info.json")
									infoText = if okLocal and type(localInfo) == "string" and localInfo:match("^%s*{") then localInfo
										else '{\n  "title": ' .. quoted(song.category.title) .. ',\n  "songs": {}\n}\n'
								end
								local merged, mergeProblem = withSong(infoText, song.file, song.title, song.artist or "")
								if merged and coverName then
									merged = withCover(merged, song.file, coverName) or merged
								end
								if merged and categoryName then
									merged = withCover(merged, nil, categoryName) or merged
								end
								if merged and listeningName then
									merged = withCover(merged, song.file, listeningName, "listening") or merged
								end
								if merged and categoryListeningName then
									merged = withCover(merged, nil, categoryListeningName, "listening") or merged
								end
								if merged then
									table.insert(files, {path = folder .. "info.json", data = merged})
								end
								-- Covers Lyric Studio made before (for this song, or for the
								-- category when there's a new one) go from the repo
								local bare = song.file:gsub("%.%w+$", "")
								local function replaced(path)
									local name = path:sub(#folder + 1)
									return path:sub(1, #folder) == folder and not name:find("/")
										and (madeCover(name, bare) or (categoryName ~= nil and madeCategoryCover(name))
											or (listeningName ~= nil and madeCover(name, bare, "listening"))
											or (categoryListeningName ~= nil and madeCategoryCover(name, "listening")))
								end
								local commit, problem = upload(token, files, string.format("Add “%s” to %s (Lyric Studio on macOS)", song.title, relative), function(text)
									status.Text = text
								end, replaced)
								busy = false
								setEnabled(go, true)
								if not commit then
									status.Text = "Didn't upload: " .. tostring(problem)
									lastProblem = "The upload didn't work (" .. tostring(problem) .. ")."
								elseif commit == "" then
									status.Text = "GitHub already has all of it."
									outcome = "GitHub already had all of “" .. song.title .. "”, so nothing new was uploaded."
								else
									status.Text = "Uploaded (" .. commit .. "). Everyone gets it at their next start, once GitHub's Music index check has run."
										.. (if mergeProblem then " info.json wasn't changed: " .. mergeProblem .. "." else "")
									outcome = "Uploaded “" .. song.title .. "” to GitHub (commit " .. commit .. ")." .. (if mergeProblem then " Its info.json wasn't changed: " .. mergeProblem .. "." else "")
								end
								-- (done: Ask hears now, while the panel stays to read)
								if commit then
									finished()
								end
							end)
						end)
						return panel
					end
					uploadButton.MouseButton1Click:Connect(function()
						openUpload()
					end)

					-- ---- Open File… ----
					openButton.MouseButton1Click:Connect(function()
						if type(openfiledialog) ~= "function" then
							setStatus("This executor has no file picker. Put songs in coolui_music with Finder instead.")
							return
						end
						local okPick, picked = pcall(openfiledialog)
						if not okPick then
							setStatus("The file picker didn't open: " .. tostring(picked))
							return
						elseif not picked then
							return
						end
						local name, data = readPicked(picked)
						if not name or not data then
							-- (says what the picker gave back, to make reading it work)
							local keys = {}
							if type(picked) == "table" then
								for key in pairs(picked) do
									table.insert(keys, tostring(key))
								end
							end
							setStatus(string.format("That file couldn't be read (the picker gave %s %s%s).", typeof(picked), tostring(picked):sub(1, 60),
								if #keys > 0 then ": " .. table.concat(keys, ", ") else ""))
							return
						end
						local extension = macExtension(name)
						if not MAC_AUDIO_EXTENSIONS[extension] then
							setStatus("Music plays mp3, ogg and wav files, not ." .. extension .. ".")
							return
						end
						local bare = name:gsub("%.%w+$", "")
						local category = if state.song then state.song.category.path:sub(#MUSIC_FOLDER + 2) else ""
						local panel = openSheet("Add a Song", string.format("%s (%.1f MB) goes into Music, in the category you type (lofi, or lofi/chill for one inside it).", name, #data / 1048576))
						local categoryBox = sheetField(panel, "Category", 3)
						categoryBox.Text = if category ~= "" then category else "imported"
						local titleBox = sheetField(panel, "Title", 4)
						titleBox.Text = bare
						local artistBox = sheetField(panel, "Artist", 5)
						local status = sheetStatus(panel, 6)
						local go = sheetButtons(panel, 7, "Add")
						go.MouseButton1Click:Connect(function()
							local parts = {}
							for part in categoryBox.Text:gsub("\\", "/"):gmatch("[^/]+") do
								local clean = safeName(part):lower()
								table.insert(parts, clean)
							end
							if #parts == 0 then
								status.Text = "Type a category."
								return
							end
							local title = titleBox.Text:match("^%s*(.-)%s*$")
							title = if title ~= "" then title else bare
							local artist = artistBox.Text:match("^%s*(.-)%s*$")
							local folder = MUSIC_FOLDER
							local ok, problem = pcall(function()
								if not isfolder(folder) then
									makefolder(folder)
								end
								for _, part in ipairs(parts) do
									folder ..= "/" .. part
									if not isfolder(folder) then
										makefolder(folder)
									end
								end
								local file = safeName(title) .. "." .. extension
								writefile(folder .. "/" .. file, data)
								local infoPath = folder .. "/info.json"
								local infoText = if fileExists(infoPath) then readfile(infoPath)
									else '{\n  "title": ' .. quoted((parts[#parts]:gsub("^%l", string.upper))) .. ',\n  "description": "",\n  "songs": {}\n}\n'
								local merged = withSong(infoText, file, title, artist)
								if merged then
									writefile(infoPath, merged)
								end
								folder ..= "/" .. file
							end)
							if not ok then
								status.Text = "Couldn't add it: " .. tostring(problem)
								return
							end
							closeSheet()
							local song = fillSongs(folder)
							if song then
								openSong(song)
							end
							setStatus("Added to Music. Press Auto-Sync to make its lyrics.")
						end)
					end)

					-- ---- Sound ID…: a Roblox sound as a song ----
					-- Saved as "<title>.sound" (holding rbxassetid://<id>) in the category,
					-- so Music plays it and Lyric Studio syncs it like any song.
					-- A sound's name, artist and genre (Roblox's, then the Creator Store's
					-- own details): {title, artist, genre}, or nil and why
					local function soundInfo(id)
						local ok, info = pcall(function()
							return game:GetService("MarketplaceService"):GetProductInfo(tonumber(id), Enum.InfoType.Asset)
						end)
						if not ok or type(info) ~= "table" then
							return nil, "Roblox doesn't know an asset " .. id .. "."
						elseif info.AssetTypeId ~= 3 then
							return nil, "Asset " .. id .. " isn't a sound."
						end
						local details = storeDetails(id)
						local function text(value)
							return if type(value) == "string" and value:match("%S") then value:match("^%s*(.-)%s*$") else nil
						end
						return {
							title = text(details and details.title) or tostring(info.Name or ""),
							artist = text(details and details.artist) or (type(info.Creator) == "table" and tostring(info.Creator.Name or "") or ""),
							genre = genreCategory(details and details.musicGenre),
						}
					end
					-- Adds the sound to Music in the category (lofi, or lofi/chill) and
					-- opens it. Returns the song, or nil and why.
					local function addSoundSong(id, categoryText, title, artist)
						local parts = {}
						for part in tostring(categoryText or ""):gsub("\\", "/"):gmatch("[^/]+") do
							table.insert(parts, safeName(part):lower())
						end
						if #parts == 0 then
							return nil, "Type a category."
						end
						title = tostring(title or ""):match("^%s*(.-)%s*$")
						title = if title ~= "" then title else "Sound " .. id
						artist = tostring(artist or ""):match("^%s*(.-)%s*$")
						local folder = MUSIC_FOLDER
						local file = safeName(title) .. ".sound"
						local ok, problem = pcall(function()
							if not isfolder(folder) then
								makefolder(folder)
							end
							for _, part in ipairs(parts) do
								folder ..= "/" .. part
								if not isfolder(folder) then
									makefolder(folder)
								end
							end
							if fileExists(folder .. "/" .. file) then
								error("there's already a song called “" .. title .. "” there", 0)
							end
							writefile(folder .. "/" .. file, "rbxassetid://" .. id .. "\n")
							local infoPath = folder .. "/info.json"
							local infoText = if fileExists(infoPath) then readfile(infoPath)
								else '{\n  "title": ' .. quoted((parts[#parts]:gsub("^%l", string.upper))) .. ',\n  "description": "",\n  "songs": {}\n}\n'
							local merged = withSong(infoText, file, title, artist)
							if merged then
								writefile(infoPath, merged)
							end
						end)
						if not ok then
							return nil, "Couldn't add it: " .. tostring(problem)
						end
						local song = fillSongs(folder .. "/" .. file)
						if song then
							openSong(song)
						end
						setStatus("Added to Music. Press Auto-Sync to make its lyrics.")
						return song or {title = title, path = folder .. "/" .. file}
					end
					soundButton.MouseButton1Click:Connect(function()
						local category = if state.song then state.song.category.path:sub(#MUSIC_FOLDER + 2) else ""
						local panel = openSheet("Add a Roblox Sound", "A sound from Roblox plays as a song in Music: paste its id or its link. It's kept as a small .sound file in the category you type (lofi, or lofi/chill for one inside it), and Auto-Sync listens to it like any song.")
						local idBox = sheetField(panel, "Sound ID or link (like rbxassetid://1837849285)", 3)
						local categoryBox = sheetField(panel, "Category", 4)
						categoryBox.Text = if category ~= "" then category else "roblox"
						-- (the sound's genre takes over the category unless it's been changed)
						local defaultCategory = categoryBox.Text
						local titleBox = sheetField(panel, "Title", 5)
						local artistBox = sheetField(panel, "Artist", 6)
						local status = sheetStatus(panel, 7)
						local go = sheetButtons(panel, 8, "Add")
						local looked, found = nil, nil
						-- Its name, artist and genre, from Roblox, fill in what's still empty
						local function lookUp()
							local id = idBox.Text:match("(%d%d%d+)")
							if not id or id == looked then
								return
							end
							looked, found = id, nil
							status.Text = "Looking it up…"
							-- (the Creator Store knows a song's own title, artist and genre)
							local info, problem = soundInfo(id)
							if not idBox.Parent or looked ~= id then
								return
							end
							if not info then
								status.Text = problem
								return
							end
							found = id
							local title, creator, genre = info.title, info.artist, info.genre
							if not titleBox.Text:match("%S") then
								titleBox.Text = title
							end
							if not artistBox.Text:match("%S") and creator ~= "" then
								artistBox.Text = creator
							end
							if genre ~= "" and categoryBox.Text == defaultCategory then
								categoryBox.Text = genre
								defaultCategory = genre
							end
							status.Text = "“" .. (if title ~= "" then title else id) .. "”" .. (if creator ~= "" then " by " .. creator else "")
								.. (if genre ~= "" then " (" .. genre .. ")" else "") .. ". Press Add."
						end
						idBox.FocusLost:Connect(function()
							task.spawn(lookUp)
						end)
						go.MouseButton1Click:Connect(function()
							local id = idBox.Text:match("(%d%d%d+)")
							if not id then
								status.Text = "Paste the sound's id or link first."
								return
							end
							if found ~= id then
								lookUp()
								if found ~= id then
									return
								end
							end
							local song, problem = addSoundSong(id, categoryBox.Text, titleBox.Text, artistBox.Text)
							if not song then
								status.Text = problem
								return
							end
							closeSheet()
						end)
						idBox:CaptureFocus()
					end)

					-- ---- For Ask (Spotlight's Claude) ----
					local studio = {}
					win.lyrics = studio
					local function lyricCount()
						local count = 0
						for _, entry in ipairs(state.doc and state.doc.Lyrics or {}) do
							count += if isLyric(entry) then 1 else 0
						end
						return count
					end
					-- The open song's lines, as "time  text"
					function studio.lines(limit)
						limit = limit or 80
						local out = {}
						for _, entry in ipairs(state.doc and state.doc.Lyrics or {}) do
							if isLyric(entry) then
								if #out >= limit then
									table.insert(out, string.format("… and %d more lines", lyricCount() - limit))
									break
								end
								table.insert(out, timeText(tonumber(entry.TimeStart)) .. "  " .. entry.Line)
							end
						end
						return table.concat(out, "\n")
					end
					-- One line for the desktop's state
					function studio.brief()
						local song = state.song
						if not song then
							return "no song open"
						end
						local count = lyricCount()
						return string.format("“%s” open, %s%s%s", song.title, if count > 0 then count .. " lyric lines" else "no lyrics yet",
							if state.cleaned then ", cleaned up with Claude" elseif count > 0 then ", not cleaned up this session" else "",
							if state.dirty then ", not saved" else "")
					end
					function studio.status()
						local out = {}
						local song = state.song
						if song then
							local count = lyricCount()
							table.insert(out, string.format("Open: “%s”%s, in the category %s (%s)", song.title,
								if song.artist and song.artist ~= "" then " by " .. song.artist else "", song.category.title, song.path))
							table.insert(out, "Song cover: " .. (if song.image ~= nil then "its own" elseif song.category.image ~= nil then "none (it shows the category's)" else "none"))
							table.insert(out, "Listening image (behind the lyrics while it plays): " .. (if song.listening ~= nil then "its own" elseif song.category.listening ~= nil then "none (it shows the category's)" else "none"))
							table.insert(out, "Category cover: " .. (if song.category.image ~= nil then "set" else "none"))
							table.insert(out, "Lyrics: " .. (if count > 0 then count .. " lines" else "none yet (Auto-Sync makes them; it needs the user's Groq key, so they press it themselves)")
								.. (if state.cleaned then ", cleaned up with Claude this session" else "")
								.. (if state.dirty then ", changed but not saved" elseif song.lyrics then ", saved" else ""))
							if count > 0 then
								table.insert(out, "Lines:\n" .. studio.lines(80))
							end
						else
							table.insert(out, "No song is open.")
						end
						table.insert(out, "Upload: " .. (if isOwner then "allowed (the user owns the repo)" else "not available: only the repo's owner can upload"))
						local names = {}
						for _, group in ipairs(songsByCategory()) do
							for _, item in ipairs(group.node.songs) do
								table.insert(names, item.title .. " [" .. group.title .. "]" .. (if item.lyrics then " (has lyrics)" else ""))
							end
						end
						table.insert(out, "Songs: " .. (if #names > 0 then table.concat(names, "; ") else "none"))
						return table.concat(out, "\n")
					end
					-- Opens the song whose name matches best; returns its title, or nil and why
					function studio.open(name)
						local query = tostring(name or ""):lower():match("^%s*(.-)%s*$")
						if query == "" then
							return nil, "Say which song."
						end
						local best, bestScore = nil, 0
						for _, group in ipairs(songsByCategory()) do
							for _, item in ipairs(group.node.songs) do
								local title, file = item.title:lower(), item.file:lower()
								local score = if title == query or file == query or file:gsub("%.%w+$", "") == query then 3
									elseif title:find(query, 1, true) or file:find(query, 1, true) then 2
									elseif query:find(title, 1, true) then 1
									else 0
								if score > bestScore then
									best, bestScore = item, score
								end
							end
						end
						if not best then
							return nil, "There's no song called “" .. tostring(name) .. "” in Music."
						elseif state.song and state.song.path == best.path then
							return state.song.title
						end
						-- (changes to the open song save themselves before the other opens)
						local song = fillSongs(best.path)
						if song then
							openSong(song)
						end
						if state.song and state.song.path == best.path then
							return best.title
						end
						return nil, "“" .. best.title .. "” didn't open."
					end
					function studio.cleanUp(noteText)
						local key = macClaudeKey.read()
						if not key then
							return nil, "There's no Claude key."
						end
						setStatus("Ask is cleaning up the lyrics… (usually under a minute)")
						local summary, problem = runCleanUp(key, noteText)
						if not summary then
							setStatus(problem)
						end
						return summary, problem
					end
					function studio.save()
						if not state.song then
							return nil, "No song is open."
						end
						if save() then
							return "Saved the lyrics of “" .. state.song.title .. "” next to the song. Music shows them now."
						end
						return nil, statusLabel.Text
					end
					-- Shows the covers found online in Cover; done(text) once it closes
					-- What a cover is for: the open song, its category, or a category by name
					local function coverTarget(forCategory, categoryName)
						local target = nil
						if categoryName and tostring(categoryName):match("%S") then
							local wanted = tostring(categoryName):lower():match("^%s*(.-)%s*$")
							for _, group in ipairs(songsByCategory()) do
								local node = group.node
								if node.parent and (node.title:lower() == wanted or node.name:lower() == wanted or group.title:lower() == wanted) then
									target = {category = node}
								end
							end
							if not target then
								return nil, "There's no category called “" .. tostring(categoryName) .. "”."
							end
						elseif forCategory then
							if not state.song or not state.song.category.parent then
								return nil, if state.song then "This song isn't in a category." else "No song is open: say which category."
							end
							target = {category = state.song.category}
						elseif state.song then
							target = {song = state.song}
						else
							return nil, "No song is open."
						end
						return target
					end
					-- Saves a picture Ask chose as the cover or listening image, the way
					-- picking one and pressing Save does (a cover centered): spec.url (a
					-- picture's address) or spec.youtube (a video's link, or words to find
					-- one: its thumbnail). done(text) hears what happened.
					function studio.setCover(spec, done)
						local target, problem = coverTarget(spec.forCategory, spec.category)
						if not target then
							return nil, problem
						end
						local cover = nil
						if spec.youtube and tostring(spec.youtube):match("%S") then
							local found, why = findYouTubeThumbnails(tostring(spec.youtube))
							cover = found and found[1]
							if not cover then
								return nil, why or ("Nothing found on YouTube for “" .. tostring(spec.youtube) .. "”.")
							end
						else
							local url = tostring(spec.url or ""):match("^%s*(.-)%s*$")
							if not url:match("^https?://") then
								return nil, "Give a picture's web address (https://…), or a YouTube video."
							end
							cover = {title = tostring(spec.title or "a picture from the web"), artist = url:match("^https?://([^/]+)") or "", urls = {url}, web = true}
						end
						openCover(target, {choose = cover, done = done, mode = spec.mode, note = "Ask is saving this picture."})
						return cover
					end
					function studio.autoSync(report)
						return runAutoSync(report or function() end)
					end
					function studio.songTitle()
						return state.song and state.song.title
					end
					-- The open song's length in seconds (0 until it's loaded)
					function studio.songLength()
						return if state.song then sound.TimeLength else 0
					end
					function studio.hasGroqKey()
						return groqKey.read() ~= nil
					end
					function studio.addSound(id, categoryText, title, artist)
						id = tostring(id or ""):match("(%d%d%d+)")
						if not id then
							return nil, "Give the sound's id or link."
						end
						local info, problem = soundInfo(id)
						if not info then
							return nil, problem
						end
						local category = if categoryText and tostring(categoryText):match("%S") then categoryText elseif info.genre ~= "" then info.genre else "roblox"
						return addSoundSong(id, category, if title and tostring(title):match("%S") then title else info.title,
							if artist and tostring(artist):match("%S") then artist else info.artist)
					end
					studio.undoCleanUp = undoCleanUp
					studio.openRevert = openRevert
					function studio.findCovers(query, forCategory, categoryName, done, source, mode)
						local target, problem = coverTarget(forCategory, categoryName)
						if not target then
							return nil, problem
						end
						openCover(target, {find = query or "", source = source, done = done, mode = mode,
							note = if source == "web" then "Ask looked on the web: pick a picture and press Save, or close this."
								elseif source == "youtube" then "Ask looked on YouTube: pick a video's thumbnail and press Save, or close this."
								else "Ask found these covers: pick one and press Save, or close this."})
						return true
					end
					-- Shows Upload; it only uploads if the user presses Upload
					function studio.publish(done)
						if not isOwner then
							return nil, "Only the repo's owner can upload."
						elseif not state.song then
							return nil, "No song is open."
						end
						openUpload({note = "Ask wants to upload this song. Press Upload if that's OK.", done = done})
						return true
					end

					function win.handle(request)
						if request and request.path then
							local song = fillSongs(request.path)
							if song then
								openSong(song)
							end
						end
					end
					if args.path then
						win.handle(args)
					end
					rebuildRows()
				end,
			})
		end
	end

	-- ---------- YouTube ----------
	-- Roblox can't play video (it won't load a video file a script saves), and
	-- YouTube won't hand a game its streams, so watching needs the YouTube
	-- PC helper (macos_helper.py in the repo) running on this PC. It searches
	-- and decodes with yt-dlp and ffmpeg; this app paints its pictures into an
	-- EditableImage and plays its sound in short mp3 pieces, keeping the
	-- pictures in time with the sound.
	appBuilders.youtube = function(args)
		openWindow({
			app = "youtube", title = "YouTube", width = 980, height = 620, minWidth = 640, minHeight = 460, dark = true,
			background = Color3.fromRGB(15, 15, 15),
			build = function(win)
				local HELPER = "http://127.0.0.1:8765/"
				local HELPER_FILE = "https://raw.githubusercontent.com/" .. ASSET_REPO .. "/" .. ASSET_BRANCH .. "/macos_helper.py"
				local FOLDER = "coolui_youtube"
				-- (the helper sends no more than the video has: a 25 fps video stays 25)
				local FPS = 30
				-- Picture sizes, by their short side: 576 is 1024 x 576, nearly the
				-- biggest an EditableImage can be. Auto picks the one the picture is
				-- shown at (the helper hands pictures over far faster than they play,
				-- even 1024 x 576 at 30 a second).
				local QUALITIES = {
					{key = "auto", label = "Auto"},
					{key = 576, label = "576p"},
					{key = 432, label = "432p"},
					{key = 360, label = "360p"},
					{key = 270, label = "270p"},
				}
				local helperVersion = 0
				local downloadsFolder = nil
				local RED = Color3.fromRGB(255, 0, 51)
				local GREY = Color3.fromRGB(170, 170, 170)
				local CHIP = Color3.fromRGB(39, 39, 39)
				local HttpService = game:GetService("HttpService")
				local AssetService = game:GetService("AssetService")
				local SoundService = game:GetService("SoundService")
				local content = win.content
				local windowOpen = true

				-- ---- Talking to the helper ----
				local function helper(path)
					local send = (syn and syn.request) or http_request or request or (http and http.request)
					if not send then
						return nil
					end
					local ok, response = pcall(send, {Url = HELPER .. path, Method = "GET"})
					if ok and type(response) == "table" and tonumber(response.StatusCode) and tonumber(response.StatusCode) > 0 then
						return response
					end
					return nil
				end
				local function header(response, name)
					for key, value in pairs(response.Headers or {}) do
						if tostring(key):lower() == name then
							return value
						end
					end
					return nil
				end
				local function decode(response)
					local ok, data = pcall(HttpService.JSONDecode, HttpService, response.Body or "")
					return if ok and type(data) == "table" then data else nil
				end
				pcall(function()
					if not isfolder(FOLDER) then
						makefolder(FOLDER)
					end
					if not isfolder(FOLDER .. "/thumbnails") then
						makefolder(FOLDER .. "/thumbnails")
					end
					-- Sound left over from an earlier run
					for _, entry in ipairs(macListFolder(FOLDER)) do
						if not entry.folder and entry.name:match("%.mp3$") then
							delfile(entry.path)
						end
					end
				end)

				-- A white triangle pointing right (YouTube's play symbol), drawn once
				local function triangleImage()
					local path = MACOS_FOLDER .. "/ytplay_v1.png"
					macMadeImages.remember(path, triangleImage)
					if not isfile(path) then
						local size = 32
						local rows = table.create(size)
						-- the corners: (7, 4), (7, 28) and (27, 16), smoothed by sampling 4x4 per pixel
						local function inside(x, y)
							return x >= 7 and (y - 4) >= (x - 7) * 0.6 and (28 - y) >= (x - 7) * 0.6
						end
						for y = 0, size - 1 do
							local row = table.create(size + 1)
							row[1] = "\0"
							for x = 0, size - 1 do
								local hits = 0
								for sy = 0, 3 do
									for sx = 0, 3 do
										if inside(x + (sx + 0.5) / 4, y + (sy + 0.5) / 4) then
											hits += 1
										end
									end
								end
								row[x + 2] = "\255" .. string.char(math.floor(hits / 16 * 255 + 0.5))
							end
							rows[y + 1] = table.concat(row)
						end
						ensureMacFolder()
						writefile(path, macMakePng(size, size, 4, table.concat(rows)))
					end
					return macCustomAsset(path)
				end
				local triangle = ""
				pcall(function()
					triangle = triangleImage()
				end)

				local function clockText(seconds)
					seconds = math.max(0, math.floor(seconds or 0))
					if seconds >= 3600 then
						return string.format("%d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
					end
					return string.format("%d:%02d", seconds // 60, seconds % 60)
				end
				local function shortNumber(n)
					for _, unit in ipairs({{1e9, "B"}, {1e6, "M"}, {1e3, "K"}}) do
						if n >= unit[1] then
							local value = n / unit[1]
							return (if value < 10 then (string.format("%.1f", value):gsub("%.0$", "")) else tostring(math.floor(value))) .. unit[2]
						end
					end
					return tostring(math.floor(n))
				end

				-- ---- Top: the logo, the search field and the tabs ----
				local logo = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 11), Size = UDim2.fromOffset(124, 30), ZIndex = 3, Parent = content})
				local mark = macNew("Frame", {BackgroundColor3 = RED, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 4), Size = UDim2.fromOffset(31, 22), ZIndex = 3, Parent = logo})
				macCorner(mark, 7)
				macNew("ImageLabel", {
					BackgroundTransparency = 1, Image = triangle, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.55, 0.5),
					Size = UDim2.fromOffset(14, 14), ZIndex = 4, Parent = mark,
				})
				macLabel(logo, "YouTube", 19, Enum.FontWeight.Bold, white, {Position = UDim2.fromOffset(36, 0), Size = UDim2.fromOffset(90, 30), ZIndex = 3})

				local searchBar = macNew("Frame", {
					BackgroundColor3 = Color3.fromRGB(18, 18, 18), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 30, 0, 8), Size = UDim2.new(1, -330, 0, 36), ZIndex = 3, Parent = content,
				})
				macNew("UISizeConstraint", {MaxSize = Vector2.new(560, 36), Parent = searchBar})
				macCorner(searchBar, UDim.new(1, 0))
				macStroke(searchBar, Color3.fromRGB(56, 56, 56), 0, 1)
				local field = macNew("TextBox", {
					BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", PlaceholderText = "Search or paste a YouTube link",
					PlaceholderColor3 = Color3.fromRGB(136, 136, 136), TextColor3 = white, FontFace = macFont(Enum.FontWeight.Regular),
					TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -84, 1, 0),
					ClipsDescendants = true, ZIndex = 4, Parent = searchBar,
				})
				local searchButton = macButton(searchBar, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 60, 1, 0),
					BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(34, 34, 34), ZIndex = 4,
				})
				macCorner(searchButton, UDim.new(1, 0))
				macImage(searchButton, I.search, 18, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.45, 0.5), ZIndex = 5})

				local TABS = {
					{key = "home", label = "Home", width = 64, kind = "video", query = "trending"},
					{key = "shorts", label = "Shorts", width = 72, kind = "shorts", query = "trending"},
					{key = "live", label = "Live", width = 56, kind = "live", query = "live"},
					{key = "downloads", label = "Downloads", width = 96, kind = "downloads"},
				}
				local tabButtons = {}
				local currentTab = TABS[1]
				local x = 18
				for _, tab in ipairs(TABS) do
					local button = macButton(content, {
						Position = UDim2.fromOffset(x, 54), Size = UDim2.fromOffset(tab.width, 30), BackgroundTransparency = 0,
						BackgroundColor3 = CHIP, ZIndex = 3,
					})
					macCorner(button, 8)
					local label = macLabel(button, tab.label, 13, Enum.FontWeight.SemiBold, white, {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4,
					})
					tabButtons[tab.key] = {button = button, label = label}
					x += tab.width + 10
				end
				local function paintTabs()
					for key, tab in pairs(tabButtons) do
						local on = key == currentTab.key
						tab.button.BackgroundColor3 = if on then Color3.fromRGB(241, 241, 241) else CHIP
						tab.label.TextColor3 = if on then Color3.fromRGB(15, 15, 15) else white
					end
				end
				paintTabs()

				-- ---- The grid of videos ----
				local grid = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 96), Size = UDim2.new(1, 0, 1, -96),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6,
					ScrollBarImageColor3 = Color3.fromRGB(120, 120, 120), ScrollBarImageTransparency = 0.3,
					ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 2, Parent = content,
				})
				macNew("UIPadding", {
					PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 18), Parent = grid,
				})
				local gridLayout = macNew("UIGridLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder, CellPadding = UDim2.fromOffset(14, 18), CellSize = UDim2.fromOffset(290, 236), Parent = grid,
				})
				-- A message in the middle of the grid (searching, nothing found, start the helper)
				local notice = macNew("Frame", {
					BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 48),
					Size = UDim2.new(1, -120, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, ZIndex = 3, Parent = content,
				})
				macNew("UISizeConstraint", {MaxSize = Vector2.new(520, math.huge), Parent = notice})
				macNew("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 10), Parent = notice,
				})
				local noticeTitle = macLabel(notice, "", 17, Enum.FontWeight.SemiBold, white, {
					Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1, ZIndex = 3,
				})
				local noticeText = macLabel(notice, "", 13, Enum.FontWeight.Regular, GREY, {
					Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, RichText = true,
					TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2, ZIndex = 3,
				})
				local noticeButtons = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(300, 34), LayoutOrder = 3, ZIndex = 3, Parent = notice})
				macNew("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = noticeButtons,
				})
				local function noticeButton(text, order, primary)
					local button = macButton(noticeButtons, {
						Size = UDim2.fromOffset(136, 34), BackgroundTransparency = 0, BackgroundColor3 = if primary then Color3.fromRGB(241, 241, 241) else CHIP,
						LayoutOrder = order, ZIndex = 4,
					})
					macCorner(button, UDim.new(1, 0))
					macLabel(button, text, 13, Enum.FontWeight.SemiBold, if primary then Color3.fromRGB(15, 15, 15) else white, {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5,
					})
					return button
				end
				local retryButton = noticeButton("Try Again", 1, true)
				local copyButton = noticeButton("Copy Helper Link", 2, false)
				local function showNotice(title, text, withButtons)
					notice.Visible = title ~= nil
					noticeTitle.Text = title or ""
					noticeText.Text = text or ""
					noticeText.Visible = text ~= nil and text ~= ""
					noticeButtons.Visible = withButtons == true
				end
				local function showHelperMissing()
					showNotice("YouTube needs the PC helper",
						"Roblox can't play video by itself, so a small program on your PC does it. Install Python, yt-dlp "
							.. "(<b>pip install -U yt-dlp</b>) and ffmpeg, download <b>macos_helper.py</b> from the macOS in Roblox repo, "
							.. "and run <b>python macos_helper.py</b>. Leave it open while you watch.", true)
				end

				-- Thumbnails: saved in the workspace, so they load straight away next time
				local function loadThumbnail(item, label)
					local path = FOLDER .. "/thumbnails/" .. item.id .. ".jpg"
					task.spawn(function()
						local ok = pcall(function()
							if not isfile(path) then
								local data = game:HttpGet("https://i.ytimg.com/vi/" .. item.id .. (if item.short then "/hqdefault.jpg" else "/mqdefault.jpg"))
								if #data < 600 then
									error("no thumbnail")
								end
								writefile(path, data)
							end
						end)
						if ok and label.Parent then
							label.Image = macCustomAsset(path)
						end
					end)
				end

				local results = {}
				local resultsKind = "video"
				local cards = {}
				local function layoutGrid()
					local width = grid.AbsoluteSize.X / getScale() - 36 - 8
					if width <= 0 then
						return
					end
					if resultsKind == "shorts" then
						local columns = math.max(2, math.floor((width + 12) / 190))
						local cell = (width - (columns - 1) * 12) / columns
						gridLayout.CellPadding = UDim2.fromOffset(12, 18)
						gridLayout.CellSize = UDim2.fromOffset(cell, cell * 16 / 9 + 48)
					else
						local columns = math.max(1, math.floor((width + 14) / 280))
						local cell = (width - (columns - 1) * 14) / columns
						gridLayout.CellPadding = UDim2.fromOffset(14, 18)
						gridLayout.CellSize = UDim2.fromOffset(cell, cell * 9 / 16 + 74)
					end
				end
				table.insert(win.cleanup, grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutGrid))

				local playItem -- (below)
				local function renderResults()
					for _, card in ipairs(cards) do
						card:Destroy()
					end
					table.clear(cards)
					layoutGrid()
					grid.CanvasPosition = Vector2.zero
					for i, item in ipairs(results) do
						local vertical = resultsKind == "shorts"
						local card = macButton(grid, {LayoutOrder = i, ZIndex = 3})
						local thumb = macNew("ImageLabel", {
							BackgroundColor3 = CHIP, BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop,
							Size = UDim2.new(1, 0, 1, if vertical then -48 else -74), ZIndex = 3, Parent = card,
						})
						macCorner(thumb, if vertical then 12 else 10)
						loadThumbnail({id = item.id, short = vertical}, thumb)
						-- Duration, or LIVE, in the corner
						local badgeText = if item.live then "LIVE" elseif item.duration and not vertical then clockText(item.duration) else nil
						if badgeText then
							local badge = macLabel(thumb, badgeText, 11, Enum.FontWeight.SemiBold, white, {
								AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -6, 1, -6), Size = UDim2.fromOffset(0, 18),
								AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = if item.live then 0 else 0.25,
								BackgroundColor3 = if item.live then Color3.fromRGB(204, 0, 0) else Color3.new(0, 0, 0), ZIndex = 4,
							})
							macCorner(badge, 4)
							macNew("UIPadding", {PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = badge})
						end
						-- Saved on this PC (or on its way), in the other corner
						local savedText = if item.state == "downloading" then string.format("Downloading %d%%", math.floor(tonumber(item.percent) or 0))
							elseif item.downloaded or item.state == "done" then "Downloaded" else nil
						if savedText then
							local saved = macLabel(thumb, savedText, 11, Enum.FontWeight.SemiBold, white, {
								Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X,
								BackgroundTransparency = 0.25, BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 4,
							})
							macCorner(saved, 4)
							macNew("UIPadding", {PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = saved})
						end
						macLabel(card, item.title or "", if vertical then 13 else 14, Enum.FontWeight.Medium, white, {
							Position = UDim2.new(0, 0, 1, if vertical then -42 else -66), Size = UDim2.new(1, 0, 0, if vertical then 34 else 38),
							TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3,
						})
						local meta = {}
						if not vertical and item.channel and item.channel ~= "" then
							table.insert(meta, item.channel)
						end
						if item.views then
							table.insert(meta, shortNumber(item.views) .. (if item.live then " watching" else " views"))
						end
						macLabel(card, table.concat(meta, " · "), 12, Enum.FontWeight.Regular, GREY, {
							Position = UDim2.new(0, 0, 1, if vertical then -8 else -24), Size = UDim2.new(1, 0, 0, if vertical then 0 else 16),
							TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3, Visible = not vertical or #meta > 0,
						})
						card.MouseButton1Click:Connect(function()
							playItem(item, i)
						end)
						table.insert(cards, card)
					end
				end

				local searchNumber = 0
				local function search(query, kind)
					searchNumber += 1
					local number = searchNumber
					results = {}
					resultsKind = kind
					renderResults()
					showNotice("Searching…")
					local response = helper(("search?type=%s&limit=30&q=%s"):format(kind, HttpService:UrlEncode(query)))
					if number ~= searchNumber or not windowOpen then
						return nil
					end
					if not response then
						showHelperMissing()
						return nil
					end
					local data = decode(response)
					if response.StatusCode ~= 200 or not data then
						showNotice("Search didn't work", if data and data.error then tostring(data.error) else "The helper couldn't search YouTube.")
						return nil
					end
					results = data.results or {}
					showNotice(if #results == 0 then "No results" else nil)
					renderResults()
					return results
				end

				-- The Downloads tab: videos saved on this PC (and ones on their way),
				-- the newest first; `filter` keeps titles and channels that have it
				local function showDownloads(filter)
					searchNumber += 1
					local number = searchNumber
					results = {}
					resultsKind = "video"
					renderResults()
					if helperVersion < 2 then
						showNotice("Downloads need the new PC helper",
							"Download <b>macos_helper.py</b> (Copy Helper Link), and run it instead of the old YouTube helper.", true)
						return
					end
					showNotice("Loading…")
					local response = helper("downloads")
					local data = response and decode(response)
					if number ~= searchNumber or not windowOpen then
						return
					end
					if not data then
						showHelperMissing()
						return
					end
					local wanted = tostring(filter or ""):lower()
					for _, item in ipairs(data.downloads or {}) do
						local text = ((item.title or "") .. " " .. (item.channel or "")):lower()
						if item.state ~= "failed" and (wanted == "" or text:find(wanted, 1, true)) then
							table.insert(results, item)
						end
					end
					downloadsFolder = data.folder or downloadsFolder
					if #results == 0 then
						showNotice(if wanted ~= "" then "No downloads match" else "No downloads yet",
							"Press <b>Download</b> under a video to save it on your PC" .. (if downloadsFolder then " (in " .. downloadsFolder .. ")" else "")
								.. ". A downloaded video plays from the file, at full quality, without waiting on the internet.")
					else
						showNotice(nil)
					end
					renderResults()
				end

				-- ---- The player ----
				local playerView = macNew("Frame", {
					BackgroundColor3 = Color3.fromRGB(15, 15, 15), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false,
					ZIndex = 6, Active = true, Parent = content,
				})
				local stage = macNew("Frame", {
					BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Position = UDim2.fromOffset(20, 6), Size = UDim2.new(1, -40, 1, -112),
					ClipsDescendants = true, ZIndex = 6, Parent = playerView,
				})
				local stageCorner = macCorner(stage, 14)
				local screen = macNew("ImageLabel", {
					BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = stage,
				})
				-- Clicking the picture plays or pauses it; double-clicking goes full screen
				local screenButton = macButton(stage, {Size = UDim2.fromScale(1, 1), ZIndex = 7})
				-- Full screen: shades at the top and bottom so the title and the
				-- controls over the picture stay readable
				local function shade(top)
					local frame = macNew("Frame", {
						BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, if top then 0 else 1),
						Position = UDim2.fromScale(0, if top then 0 else 1), Size = UDim2.new(1, 0, 0, if top then 110 else 150),
						Visible = false, ZIndex = 7, Parent = stage,
					})
					macNew("UIGradient", {
						Rotation = 90, Parent = frame,
						Transparency = if top
							then NumberSequence.new({NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1)})
							else NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.25)}),
					})
					return frame
				end
				local topShade, bottomShade = shade(true), shade(false)
				local stageStatus = macLabel(stage, "", 16, Enum.FontWeight.Medium, white, {
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -60, 0, 60),
					TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, TextTransparency = 0.15, ZIndex = 8,
				})
				local function roundButton(parent, props)
					props.Size = props.Size or UDim2.fromOffset(36, 36)
					props.BackgroundTransparency = props.BackgroundTransparency or 0.35
					props.BackgroundColor3 = props.BackgroundColor3 or Color3.new(0, 0, 0)
					props.ZIndex = props.ZIndex or 8
					local button = macButton(parent, props)
					macCorner(button, UDim.new(1, 0))
					return button
				end
				local backButton = roundButton(stage, {Position = UDim2.fromOffset(12, 12)})
				macImage(backButton, I.back, 20, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 9})
				-- Shorts: up and down to the previous and next one
				local upButton = roundButton(stage, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, -26), Visible = false})
				macImage(upButton, I.back, 20, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = 90, ZIndex = 9})
				local downButton = roundButton(stage, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 26), Visible = false})
				macImage(downButton, I.back, 20, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = -90, ZIndex = 9})

				-- Controls under the picture: play/pause, time, the progress bar, mute
				local controls = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, 20, 1, -100), Size = UDim2.new(1, -40, 0, 36), ZIndex = 6, Parent = playerView})
				local playButton = roundButton(controls, {BackgroundTransparency = 0, BackgroundColor3 = CHIP, ZIndex = 7})
				local playIcon = macNew("ImageLabel", {
					BackgroundTransparency = 1, Image = triangle, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.54, 0.5),
					Size = UDim2.fromOffset(16, 16), ZIndex = 8, Parent = playButton,
				})
				local pauseIcon = macNew("Frame", {
					BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 14),
					ZIndex = 8, Parent = playButton,
				})
				for _, xBar in ipairs({0, 8}) do
					local bar = macNew("Frame", {BackgroundColor3 = white, BorderSizePixel = 0, Position = UDim2.fromOffset(xBar, 0), Size = UDim2.fromOffset(4, 14), ZIndex = 8, Parent = pauseIcon})
					macCorner(bar, 1)
				end
				local timeLabel = macLabel(controls, "", 13, Enum.FontWeight.Medium, white, {
					Position = UDim2.fromOffset(48, 0), Size = UDim2.fromOffset(120, 36), ZIndex = 7,
				})
				local liveDot = macNew("Frame", {
					BackgroundColor3 = Color3.fromRGB(255, 0, 0), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 50, 0.5, 0),
					Size = UDim2.fromOffset(8, 8), Visible = false, ZIndex = 7, Parent = controls,
				})
				macCorner(liveDot, UDim.new(1, 0))
				local progress = macButton(controls, {
					Position = UDim2.new(0, 176, 0.5, -8), Size = UDim2.new(1, -176 - 364, 0, 16), ZIndex = 7,
				})
				local track = macNew("Frame", {
					BackgroundColor3 = white, BackgroundTransparency = 0.75, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 4), ZIndex = 7, Parent = progress,
				})
				macCorner(track, UDim.new(1, 0))
				local fill = macNew("Frame", {BackgroundColor3 = RED, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 8, Parent = track})
				macCorner(fill, UDim.new(1, 0))
				local knob = macNew("Frame", {
					BackgroundColor3 = RED, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5),
					Size = UDim2.fromOffset(12, 12), ZIndex = 9, Parent = track,
				})
				macCorner(knob, UDim.new(1, 0))
				local muteButton = macButton(controls, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 0), Size = UDim2.fromOffset(86, 36),
					BackgroundTransparency = 0, BackgroundColor3 = CHIP, ZIndex = 7,
				})
				macCorner(muteButton, UDim.new(1, 0))
				local muteLabel = macLabel(muteButton, "Mute", 13, Enum.FontWeight.SemiBold, white, {
					Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 8,
				})
				-- The picture size (a menu above it), and Download: saves the video
				-- on the PC, then plays it from there
				local function controlChip(text, right, width)
					local button = macButton(controls, {
						AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, right, 0, 0), Size = UDim2.fromOffset(width, 36),
						BackgroundTransparency = 0, BackgroundColor3 = CHIP, ZIndex = 7,
					})
					macCorner(button, UDim.new(1, 0))
					local label = macLabel(button, text, 13, Enum.FontWeight.SemiBold, white, {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 8,
					})
					return button, label
				end
				local qualityButton, qualityLabel = controlChip("Auto", -140, 96)
				local downloadButton, downloadLabel = controlChip("Download", -244, 112)
				-- (the menu sits over everything in the player, with a see-through layer
				-- under it that closes it when clicked anywhere else)
				local menuShade = macButton(playerView, {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 11})
				local qualityMenu = macNew("Frame", {
					BackgroundColor3 = Color3.fromRGB(33, 33, 33), BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 1),
					Size = UDim2.fromOffset(150, #QUALITIES * 30 + 10), Visible = false, ZIndex = 12, Parent = playerView,
				})
				macCorner(qualityMenu, 10)
				macStroke(qualityMenu, Color3.fromRGB(70, 70, 70), 0, 1)
				macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = qualityMenu})
				macNew("UIPadding", {PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), Parent = qualityMenu})
				local qualityRows = {}
				for order, quality in ipairs(QUALITIES) do
					local row = macButton(qualityMenu, {Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, BackgroundColor3 = white, LayoutOrder = order, ZIndex = 13})
					local label = macLabel(row, quality.label, 13, Enum.FontWeight.Medium, white, {
						Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -36, 1, 0), ZIndex = 14,
					})
					local tick = macLabel(row, "✓", 13, Enum.FontWeight.Bold, white, {Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(16, 30), ZIndex = 14})
					row.MouseEnter:Connect(function()
						row.BackgroundTransparency = 0.9
					end)
					row.MouseLeave:Connect(function()
						row.BackgroundTransparency = 1
					end)
					qualityRows[order] = {row = row, label = label, tick = tick, quality = quality}
				end
				-- Full screen, at the end of the controls: four corners pointing out
				-- (go full screen) or in (come back)
				local fullscreenButton = roundButton(controls, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), BackgroundTransparency = 0, BackgroundColor3 = CHIP, ZIndex = 7,
				})
				local function cornersIcon(inward)
					local icon = macNew("Frame", {
						BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
						Size = UDim2.fromOffset(14, 14), ZIndex = 8, Parent = fullscreenButton,
					})
					for _, corner in ipairs({{0, 0}, {1, 0}, {0, 1}, {1, 1}}) do
						-- each corner is an L of two bars meeting at `point`, running along `arms`
						local toward = Vector2.new(if corner[1] == 0 then 1 else -1, if corner[2] == 0 then 1 else -1)
						local point = if inward then Vector2.new(if corner[1] == 0 then 5 else 9, if corner[2] == 0 then 5 else 9) else Vector2.new(corner[1] * 14, corner[2] * 14)
						local arms = if inward then -toward else toward
						for _, reach in ipairs({Vector2.new(arms.X * 5, arms.Y * 2), Vector2.new(arms.X * 2, arms.Y * 5)}) do
							local x0, y0 = math.min(point.X, point.X + reach.X), math.min(point.Y, point.Y + reach.Y)
							local bar = macNew("Frame", {
								BackgroundColor3 = white, BorderSizePixel = 0, Position = UDim2.fromOffset(x0, y0),
								Size = UDim2.fromOffset(math.abs(reach.X), math.abs(reach.Y)), ZIndex = 8, Parent = icon,
							})
							macCorner(bar, 1)
						end
					end
					return icon
				end
				local enterIcon, exitIcon = cornersIcon(false), cornersIcon(true)
				exitIcon.Visible = false
				local videoTitle = macLabel(playerView, "", 17, Enum.FontWeight.Bold, white, {
					Position = UDim2.new(0, 22, 1, -56), Size = UDim2.new(1, -44, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6,
				})
				local videoChannel = macLabel(playerView, "", 13, Enum.FontWeight.Regular, GREY, {
					Position = UDim2.new(0, 22, 1, -30), Size = UDim2.new(1, -44, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6,
				})

				-- State of what's playing. Pictures come from the helper in batches
				-- into `queue` ({number, pixels}); the sound's position is the clock
				-- that decides which picture shows.
				local player = {gen = 0, queue = {}, sounds = {}, files = {}, volume = 0.8, muted = false}
				local image, imageSize = nil, nil
				local function setStatus(text)
					stageStatus.Text = text or ""
					stageStatus.Visible = text ~= nil
				end

				local function stopPlayback()
					player.gen += 1
					local info = player.info
					player.info = nil
					if info then
						task.spawn(helper, "stop?session=" .. info.session)
					end
					for _, sound in ipairs(player.sounds) do
						sound:Destroy()
					end
					table.clear(player.sounds)
					for _, path in ipairs(player.files) do
						pcall(delfile, path)
					end
					table.clear(player.files)
					table.clear(player.queue)
					player.current, player.firstIndex, player.audioClock = nil, nil, nil
					player.silentBase, player.silentStarted = nil, nil
					player.picturesDone, player.finished, player.buffering, player.failed = false, false, false, false
					player.lastShown = nil
				end

				-- The playing position in seconds from where this session started
				function player.time()
					if player.audioClock then
						return player.audioClock()
					elseif player.silentBase then
						return player.silentBase + (if player.silentStarted then os.clock() - player.silentStarted else 0)
					end
					return nil
				end

				-- One piece of sound as a Sound, false when there's no more, nil if stopped
				local function loadSegment(gen, info, number)
					while gen == player.gen do
						local response = helper(("audio?session=%s&seg=%d"):format(info.session, number))
						if gen ~= player.gen then
							return nil
						end
						local status = response and tonumber(response.StatusCode) or 0
						if status == 200 then
							local path = ("%s/%s_%d.mp3"):format(FOLDER, info.session, number)
							if not pcall(writefile, path, response.Body) then
								return false
							end
							table.insert(player.files, path)
							local sound = macNew("Sound", {
								Name = "coolui_youtube_sound", SoundId = macCustomAsset(path), Volume = if player.muted then 0 else player.volume,
								Parent = SoundService,
							})
							table.insert(player.sounds, sound)
							return sound
						elseif status ~= 202 then
							return false
						end
						task.wait(0.3)
					end
					return nil
				end

				local function runSound(gen, info)
					while not player.firstIndex and gen == player.gen do
						task.wait()
					end
					if gen ~= player.gen then
						return
					end
					local segment = info.segment or 10
					local offset = player.firstIndex / info.fps
					local number = math.floor(offset / segment)
					offset -= number * segment
					local current = if info.silent then false else loadSegment(gen, info, number)
					if current == nil then
						return
					elseif current == false then
						-- No sound: keep time by the clock instead
						player.silentBase = player.firstIndex / info.fps
						player.silentStarted = if player.paused then nil else os.clock()
						return
					end
					while not current.IsLoaded and gen == player.gen do
						task.wait()
					end
					if gen ~= player.gen then
						return
					end
					current.TimePosition = offset
					player.current, player.base = current, number * segment
					local finishing = false
					player.audioClock = function()
						local sound = player.current
						return player.base + (if finishing then sound.TimeLength else sound.TimePosition)
					end
					if not player.paused then
						current:Play()
					end
					local upcoming = nil
					local function fetch(n)
						task.spawn(function()
							local sound = loadSegment(gen, info, n)
							if gen == player.gen then
								upcoming = sound
							end
						end)
					end
					fetch(number + 1)
					-- Each piece hands over to the next just before it ends
					while gen == player.gen do
						local sound = player.current
						if not finishing and sound.TimeLength > 0 and sound.TimePosition >= sound.TimeLength - 0.035 then
							finishing = true
						end
						if finishing and upcoming == false then
							-- The sound has run out: the pictures carry on by the clock
							player.silentBase, player.silentStarted = player.base + sound.TimeLength, if player.paused then nil else os.clock()
							player.audioClock = nil
							return
						elseif finishing and upcoming then
							local nextSound = upcoming
							upcoming = nil
							while not nextSound.IsLoaded and gen == player.gen do
								task.wait()
							end
							if gen ~= player.gen then
								return
							end
							player.base += sound.TimeLength
							player.current = nextSound
							finishing = false
							if not player.paused and not player.buffering then
								nextSound:Play()
							end
							local i = table.find(player.sounds, sound)
							if i then
								table.remove(player.sounds, i)
							end
							sound:Destroy()
							number += 1
							fetch(number + 1)
						end
						task.wait()
					end
				end

				local function runPictures(gen, info, size)
					local nextFrame = 0
					local misses = 0
					while gen == player.gen do
						if #player.queue >= (player.queueMax or info.fps * 2) then
							task.wait(0.03)
							continue
						end
						local response = helper(("frames?session=%s&from=%d&max=%d&wait=2"):format(info.session, nextFrame, player.batch or 12))
						if gen ~= player.gen then
							break
						end
						if not response or tonumber(response.StatusCode) ~= 200 then
							misses += 1
							if misses >= 6 then
								setStatus("The PC helper stopped answering.")
								break
							end
							task.wait(0.5)
							continue
						end
						misses = 0
						local first = tonumber(header(response, "x-first")) or nextFrame
						local count = tonumber(header(response, "x-count")) or 0
						if count > 0 and #response.Body >= count * size then
							local all = buffer.fromstring(response.Body)
							for i = 0, count - 1 do
								local frame = buffer.create(size)
								buffer.copy(frame, 0, all, i * size, size)
								table.insert(player.queue, {first + i, frame})
							end
							nextFrame = first + count
							if not player.firstIndex then
								player.firstIndex = first
							end
						end
						if tostring(header(response, "x-ended")) == "1" then
							player.picturesDone = true
							break
						end
					end
				end

				local playingItem, playingIndex = nil, nil
				local function paintPlayButton()
					local playing = player.info ~= nil and not player.paused and not player.finished
					playIcon.Visible = not playing
					pauseIcon.Visible = playing
				end

				-- ---- Picture size ----
				local function currentQuality()
					for _, quality in ipairs(QUALITIES) do
						if quality.key == macSettings.youtubeQuality then
							return quality.key
						end
					end
					return "auto"
				end
				-- The picture's width and height for a video. Auto: the smallest size
				-- at least as big as the picture is shown, in real pixels (so full
				-- screen gets 576p, a small window less).
				local function pictureSize(vertical)
					local side = tonumber(currentQuality())
					if not side then
						local box = stage.AbsoluteSize
						local shown = if vertical then math.min(box.X, box.Y * 9 / 16) else math.min(box.Y, box.X * 9 / 16)
						side = 576
						for i = #QUALITIES, 2, -1 do
							if QUALITIES[i].key >= shown * 0.95 then
								side = QUALITIES[i].key
								break
							end
						end
					end
					local long = math.floor(side * 16 / 9 + 0.5)
					if vertical then
						return side, long
					end
					return long, side
				end
				local function paintQuality()
					local chosen = currentQuality()
					local info = player.info
					local side = if info then math.min(info.width, info.height) else nil
					qualityLabel.Text = if chosen ~= "auto" then chosen .. "p" elseif side then "Auto · " .. side .. "p" else "Auto"
					for _, entry in ipairs(qualityRows) do
						entry.tick.Visible = entry.quality.key == chosen
						entry.label.Text = if entry.quality.key == "auto" and side and chosen == "auto" then "Auto (" .. side .. "p)" else entry.quality.label
					end
				end
				paintQuality()

				-- ---- Downloads ----
				-- (what this window knows of each video's download)
				local downloads = {}
				local function isDownloaded(item)
					local known = downloads[item.id]
					return (known ~= nil and known.state == "done") or item.downloaded == true or item.state == "done"
						or (player.info ~= nil and player.info.id == item.id and player.info.downloaded == true)
				end
				local function paintDownload(item)
					downloadButton.Visible = item ~= nil and not item.live and not (player.info and player.info.live)
					if not item then
						return
					end
					local known = downloads[item.id]
					downloadLabel.Text = if isDownloaded(item) then "Downloaded"
						elseif known and known.state == "downloading" then string.format("Saving %d%%", math.floor(tonumber(known.percent) or 0))
						elseif known and known.state == "failed" then "Retry Download"
						else "Download"
				end

				-- ---- Full screen ----
				-- The window covers the screen and the picture fills it, with the
				-- title and controls over it. They get out of the way while the
				-- pointer rests, and come back when it moves (and stay while paused).
				local navWanted = {up = false, down = false}
				local lastActivity = os.clock()
				local overlayShown = true
				local function paintOverlay(force)
					local fullscreen = win.fullscreen == true
					-- (full screen they go the moment the pointer is on something in
					-- front of the video: another window, the Dock, the menu bar)
					local show = not fullscreen or (win.pointerOver() and (not player.info or player.paused or player.finished
						or stageStatus.Visible or os.clock() - lastActivity < 2.5))
					if show == overlayShown and not force then
						return
					end
					overlayShown = show
					controls.Visible = show
					if not show then
						qualityMenu.Visible, menuShade.Visible = false, false
					end
					videoTitle.Visible = show
					videoChannel.Visible = show
					backButton.Visible = show
					topShade.Visible = fullscreen and show
					bottomShade.Visible = fullscreen and show
					upButton.Visible = show and navWanted.up
					downButton.Visible = show and navWanted.down
				end
				local function layoutPlayer()
					local fullscreen = win.fullscreen == true
					stage.Position = if fullscreen then UDim2.new() else UDim2.fromOffset(20, 6)
					stage.Size = if fullscreen then UDim2.fromScale(1, 1) else UDim2.new(1, -40, 1, -112)
					stageCorner.CornerRadius = UDim.new(0, if fullscreen then 0 else 14)
					controls.Position = if fullscreen then UDim2.new(0, 28, 1, -64) else UDim2.new(0, 20, 1, -100)
					controls.Size = if fullscreen then UDim2.new(1, -56, 0, 36) else UDim2.new(1, -40, 0, 36)
					-- (full screen, the back button and title start right of Roblox's own buttons)
					local inset = game:GetService("GuiService").TopbarInset
					local left = if fullscreen and inset.Min.X > 0 then inset.Min.X / getScale() + 6 else 12
					backButton.Position = UDim2.fromOffset(left, 12)
					videoTitle.Position = if fullscreen then UDim2.fromOffset(left + 50, 13) else UDim2.new(0, 22, 1, -56)
					videoTitle.Size = if fullscreen then UDim2.new(1, -(left + 50) - 40, 0, 24) else UDim2.new(1, -44, 0, 24)
					videoChannel.Position = if fullscreen then UDim2.fromOffset(left + 50, 36) else UDim2.new(0, 22, 1, -30)
					videoChannel.Size = if fullscreen then UDim2.new(1, -(left + 50) - 40, 0, 18) else UDim2.new(1, -44, 0, 18)
					playerView.BackgroundColor3 = if fullscreen then Color3.new(0, 0, 0) else Color3.fromRGB(15, 15, 15)
					enterIcon.Visible = not fullscreen
					exitIcon.Visible = fullscreen
					lastActivity = os.clock()
					paintOverlay(true)
				end
				win.onFullscreen = layoutPlayer
				-- (only while a video is open)
				function win.canFullscreen()
					return playerView.Visible
				end
				local function setFullscreen(on)
					if on and not playerView.Visible then
						return
					end
					win.setFullscreen(on)
				end
				table.insert(win.cleanup, RunService.RenderStepped:Connect(function()
					paintOverlay()
				end))
				-- (moving counts only on the video itself)
				table.insert(win.cleanup, UserInputService.InputChanged:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseMovement and win.pointerOver() then
						lastActivity = os.clock()
					end
				end))
				-- F goes in and out of full screen while this window is in front and
				-- nothing is being typed. (Not Roblox's "processed" flag: with the
				-- pointer over a button, like the whole video, every key counts as
				-- processed.)
				table.insert(win.cleanup, UserInputService.InputBegan:Connect(function(input)
					if input.UserInputType ~= Enum.UserInputType.Keyboard then
						if win.pointerOver() then
							lastActivity = os.clock()
						end
						return
					end
					if input.KeyCode ~= Enum.KeyCode.F or not win.active or UserInputService:GetFocusedTextBox() then
						return
					end
					-- (nor while typing in Roblox's chat, or with Roblox's menu open)
					local busy = false
					pcall(function()
						busy = game:GetService("TextChatService").ChatInputBarConfiguration.IsFocused
							or game:GetService("GuiService").MenuIsOpen
					end)
					if busy then
						return
					end
					setFullscreen(not win.fullscreen)
				end))

				-- Plays `item` from `startAt` seconds
				local function startPlayback(item, startAt)
					stopPlayback()
					local gen = player.gen
					player.paused = false
					local vertical = item.short == true
					playerView.Visible = true
					navWanted.up = vertical and playingIndex ~= nil and playingIndex > 1
					navWanted.down = vertical and playingIndex ~= nil and playingIndex < #results
					paintOverlay(true)
					videoTitle.Text = item.title or ""
					videoChannel.Text = item.channel or ""
					setStatus("Loading…")
					paintPlayButton()
					timeLabel.Text = ""
					liveDot.Visible = false
					progress.Visible = false
					fill.Size = UDim2.fromScale(0, 1)
					knob.Position = UDim2.fromScale(0, 0.5)
					local w, h = pictureSize(vertical)
					paintDownload(item)
					local response = helper(("play?id=%s&w=%d&h=%d&fps=%d&start=%d"):format(item.id, w, h, FPS, math.floor(startAt or 0)))
					if gen ~= player.gen or not windowOpen then
						local data = response and decode(response)
						if data and data.session then
							task.spawn(helper, "stop?session=" .. data.session)
						end
						return
					end
					if not response then
						setStatus("Start the PC helper (macos_helper.py) to watch.")
						return
					end
					local info = decode(response)
					if tonumber(response.StatusCode) ~= 200 or not info or not info.session then
						setStatus("This video can't be played." .. (if info and info.error then "\n" .. tostring(info.error) else ""))
						return
					end
					player.info = info
					-- (big pictures take a lot of memory: about 2.4 MB each at 576p, so
					-- fewer wait in line, and fewer come in each batch)
					local frameBytes = info.width * info.height * 4
					player.queueMax = math.clamp(math.floor(64e6 / frameBytes), 8, info.fps * 2)
					player.batch = math.clamp(math.floor(12e6 / frameBytes), 3, 12)
					paintPlayButton()
					paintQuality()
					paintDownload(item)
					videoTitle.Text = if info.title ~= "" then info.title else videoTitle.Text
					videoChannel.Text = (if info.channel ~= "" then info.channel else videoChannel.Text) .. (if info.live then "  ·  Live now" else "")
					timeLabel.Position = UDim2.fromOffset(if info.live then 64 else 48, 0)
					liveDot.Visible = info.live == true
					progress.Visible = not info.live
					-- A fresh picture to paint into
					local size = Vector2.new(info.width, info.height)
					if image then
						image:Destroy()
					end
					image = AssetService:CreateEditableImage({Size = size})
					imageSize = size
					screen.ImageContent = Content.fromObject(image)
					task.spawn(runPictures, gen, info, info.width * info.height * 4)
					task.spawn(runSound, gen, info)
					-- Nothing to show after a long wait: say so rather than load forever
					task.delay(45, function()
						if gen == player.gen and not player.lastShown then
							setStatus("This video is taking too long to load.")
						end
					end)
				end

				function playItem(item, index)
					playingItem, playingIndex = item, index
					if item.short == nil then
						item.short = resultsKind == "shorts"
					end
					task.spawn(startPlayback, item, 0)
				end

				local function setPaused(paused)
					local info = player.info
					if not info then
						return
					end
					if info.live then
						-- Pausing live stops it; playing again picks it up live
						if paused then
							stopPlayback()
							player.paused = true
							setStatus(nil)
						end
						paintPlayButton()
						return
					end
					player.paused = paused
					if player.current then
						if paused then
							player.current:Pause()
						elseif not player.buffering then
							player.current:Resume()
						end
					end
					if player.silentBase then
						if paused and player.silentStarted then
							player.silentBase += os.clock() - player.silentStarted
							player.silentStarted = nil
						elseif not paused then
							player.silentStarted = os.clock()
						end
					end
					paintPlayButton()
				end

				local function togglePlay()
					if not playingItem then
						return
					end
					if player.finished or (not player.info and player.paused) then
						task.spawn(startPlayback, playingItem, 0)
					elseif player.info then
						setPaused(not player.paused)
					end
				end
				playButton.MouseButton1Click:Connect(togglePlay)
				fullscreenButton.MouseButton1Click:Connect(function()
					setFullscreen(not win.fullscreen)
				end)
				-- One click on the picture plays or pauses; a second one straight
				-- after makes it a double-click, which goes in or out of full screen
				local pendingClick = nil
				screenButton.MouseButton1Click:Connect(function()
					if pendingClick then
						pendingClick = nil
						setFullscreen(not win.fullscreen)
						return
					end
					local click = {}
					pendingClick = click
					task.delay(0.3, function()
						if pendingClick == click then
							pendingClick = nil
							togglePlay()
						end
					end)
				end)
				progress.MouseButton1Down:Connect(function(mouseX)
					local info = player.info
					if not info or info.live or not info.duration or info.duration <= 0 then
						return
					end
					local fraction = math.clamp((mouseX - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
					task.spawn(startPlayback, playingItem, fraction * info.duration)
				end)
				muteButton.MouseButton1Click:Connect(function()
					player.muted = not player.muted
					muteLabel.Text = if player.muted then "Unmute" else "Mute"
					for _, sound in ipairs(player.sounds) do
						sound.Volume = if player.muted then 0 else player.volume
					end
				end)
				backButton.MouseButton1Click:Connect(function()
					stopPlayback()
					playingItem, playingIndex = nil, nil
					playerView.Visible = false
					setFullscreen(false)
				end)
				local function step(delta)
					local index = (playingIndex or 0) + delta
					local item = results[index]
					if item then
						playItem(item, index)
					end
				end
				upButton.MouseButton1Click:Connect(function()
					step(-1)
				end)
				downButton.MouseButton1Click:Connect(function()
					step(1)
				end)

				-- Where the video is now, in seconds from its start
				local function position()
					local info = player.info
					if not info or info.live then
						return 0
					end
					return (info.start or 0) + (player.time() or 0)
				end

				-- The picture size menu: a new size starts the video again where it is
				local function closeQualityMenu()
					qualityMenu.Visible, menuShade.Visible = false, false
				end
				qualityButton.MouseButton1Click:Connect(function()
					if qualityMenu.Visible then
						closeQualityMenu()
						return
					end
					paintQuality()
					local corner = (qualityButton.AbsolutePosition + Vector2.new(qualityButton.AbsoluteSize.X, 0) - playerView.AbsolutePosition) / getScale()
					qualityMenu.Position = UDim2.fromOffset(corner.X, corner.Y - 8)
					qualityMenu.Visible, menuShade.Visible = true, true
				end)
				menuShade.MouseButton1Click:Connect(closeQualityMenu)
				for _, entry in ipairs(qualityRows) do
					entry.row.MouseButton1Click:Connect(function()
						closeQualityMenu()
						macSettings.youtubeQuality = entry.quality.key
						saveMacSettings()
						paintQuality()
						local info = player.info
						if info and playingItem then
							local w, h = pictureSize(playingItem.short == true)
							if w ~= info.width or h ~= info.height then
								task.spawn(startPlayback, playingItem, position())
							end
						end
					end)
				end

				-- Download: the helper saves the video on this PC (yt-dlp, or the public
				-- servers when YouTube refuses it). Once it's there, a video still
				-- playing carries on from the file, at its full quality.
				local function followDownload(item)
					while windowOpen do
						task.wait(0.5)
						local response = helper("downloads")
						local data = response and decode(response)
						local mine = nil
						for _, entry in ipairs(data and data.downloads or {}) do
							if entry.id == item.id then
								mine = entry
							end
						end
						if mine then
							downloads[item.id] = {state = mine.state, percent = mine.percent, error = mine.error}
						end
						if playingItem == item then
							paintDownload(item)
						end
						if not mine or mine.state ~= "downloading" then
							break
						end
					end
					local known = downloads[item.id]
					if not windowOpen or not known then
						return
					end
					if known.state == "done" then
						item.downloaded = true
						local info = player.info
						if playingItem == item and info and not info.downloaded and not info.live and not player.paused and not player.finished then
							startPlayback(item, position())
						end
						if currentTab.kind == "downloads" and not playerView.Visible then
							showDownloads(field.Text)
						end
					elseif known.state == "failed" and playingItem == item then
						local text = "Couldn't download it: " .. tostring(known.error or "the helper didn't say why.")
						setStatus(text)
						task.delay(8, function()
							if stageStatus.Text == text then
								setStatus(nil)
							end
						end)
					end
				end
				downloadButton.MouseButton1Click:Connect(function()
					local item = playingItem
					if not item or item.live then
						return
					end
					local known = downloads[item.id]
					if known and known.state == "downloading" then
						return
					end
					if isDownloaded(item) then
						local text = "Saved on your PC" .. (if downloadsFolder then ", in " .. downloadsFolder else "") .. "."
						setStatus(text)
						task.delay(4, function()
							if stageStatus.Text == text then
								setStatus(nil)
							end
						end)
						return
					end
					if helperVersion < 2 then
						setStatus("Downloading needs the new PC helper: download macos_helper.py and run it instead of the old YouTube helper.")
						return
					end
					downloads[item.id] = {state = "downloading", percent = 0}
					paintDownload(item)
					task.spawn(function()
						local response = helper("download?id=" .. item.id)
						local data = response and decode(response)
						if not data or tonumber(response.StatusCode) ~= 200 then
							downloads[item.id] = {state = "failed", error = if data and data.error then data.error else "the helper didn't answer."}
						elseif data.state == "done" then
							downloads[item.id] = {state = "done"}
						end
						followDownload(item)
					end)
				end)

				-- Every frame: the picture for the sound's position, and the controls
				table.insert(win.cleanup, RunService.RenderStepped:Connect(function()
					local info = player.info
					if not info or not image then
						return
					end
					-- The helper finished without a single picture
					if player.picturesDone and not player.firstIndex and not player.failed then
						player.failed = true
						setStatus("This video can't be played here.")
					end
					local now = player.time()
					if now then
						local target = math.floor(now * info.fps)
						local show = nil
						while player.queue[1] and player.queue[1][1] <= target do
							show = table.remove(player.queue, 1)
						end
						if show then
							image:WritePixelsBuffer(Vector2.zero, imageSize, show[2])
							player.lastShown = show[1]
							if stageStatus.Visible and not player.buffering then
								setStatus(nil)
							end
						end
						-- A video waits for its pictures if they fall behind
						if not info.live and not player.paused and player.current then
							local starved = #player.queue == 0 and not player.picturesDone
								and (player.lastShown == nil or target - player.lastShown > info.fps * 0.4)
							if starved and not player.buffering then
								player.buffering = true
								player.current:Pause()
								setStatus("Buffering…")
							elseif player.buffering and (#player.queue >= math.min(info.fps, (player.queueMax or info.fps) - 1) or player.picturesDone) then
								player.buffering = false
								player.current:Resume()
								setStatus(nil)
							end
						end
						-- The end: Shorts start again, videos wait for Play
						if player.picturesDone and #player.queue == 0 and not player.finished then
							player.finished = true
							if playingItem and playingItem.short then
								task.spawn(startPlayback, playingItem, 0)
							else
								for _, sound in ipairs(player.sounds) do
									sound:Stop()
								end
								paintPlayButton()
							end
						end
						local position = (info.start or 0) + now
						if info.live then
							timeLabel.Text = "LIVE"
						elseif info.duration then
							timeLabel.Text = clockText(position) .. " / " .. clockText(info.duration)
							local fraction = math.clamp(position / info.duration, 0, 1)
							fill.Size = UDim2.fromScale(fraction, 1)
							knob.Position = UDim2.fromScale(fraction, 0.5)
						else
							timeLabel.Text = clockText(position)
						end
					end
				end))

				table.insert(win.cleanup, function()
					windowOpen = false
					stopPlayback()
					if image then
						image:Destroy()
						image = nil
					end
				end)

				-- ---- Searching, tabs, links ----
				local function videoFromLink(text)
					local id = text:match("youtu%.be/([%w_%-]+)") or text:match("[?&]v=([%w_%-]+)") or text:match("/shorts/([%w_%-]+)")
						or text:match("/live/([%w_%-]+)") or text:match("/embed/([%w_%-]+)")
					if id and #id >= 11 then
						return {id = id:sub(1, 11), short = text:find("/shorts/", 1, true) ~= nil, title = "", channel = ""}
					end
					return nil
				end
				-- Searches (or opens a link); `autoplay` plays the top result
				local function handle(request)
					request = request or {}
					local text = tostring(request.query or ""):match("^%s*(.-)%s*$")
					if request.kind then
						for _, tab in ipairs(TABS) do
							if tab.kind == request.kind then
								currentTab = tab
							end
						end
						paintTabs()
					end
					local link = videoFromLink(text)
					if link then
						results = {link}
						resultsKind = if link.short then "shorts" else "video"
						renderResults()
						showNotice(nil)
						playItem(link, 1)
						return
					end
					if text ~= "" then
						field.Text = text
					end
					if currentTab.kind == "downloads" then
						task.spawn(showDownloads, text)
						return
					end
					task.spawn(function()
						local found = search(if text ~= "" then text else currentTab.query, currentTab.kind)
						if found and found[1] and request.autoplay then
							playItem(found[1], 1)
						end
					end)
				end
				function win.handle(request)
					if playerView.Visible then
						stopPlayback()
						playerView.Visible = false
						setFullscreen(false)
					end
					handle(request)
				end

				field.FocusLost:Connect(function(enterPressed)
					if enterPressed and field.Text:match("%S") then
						handle({query = field.Text})
					end
				end)
				searchButton.MouseButton1Click:Connect(function()
					if field.Text:match("%S") then
						handle({query = field.Text})
					end
				end)
				for _, tab in ipairs(TABS) do
					tabButtons[tab.key].button.MouseButton1Click:Connect(function()
						currentTab = tab
						paintTabs()
						-- (Downloads shows them all; searching there narrows them down)
						if tab.kind == "downloads" then
							task.spawn(showDownloads, "")
						else
							handle({query = field.Text})
						end
					end)
				end
				retryButton.MouseButton1Click:Connect(function()
					handle({query = field.Text})
				end)
				copyButton.MouseButton1Click:Connect(function()
					pcall(setclipboard, HELPER_FILE)
					noticeTitle.Text = "Link copied"
				end)

				-- Open: check the helper is there, then the request or Home
				task.spawn(function()
					local response = helper("ping")
					if not windowOpen then
						return
					end
					if not response or tonumber(response.StatusCode) ~= 200 then
						showHelperMissing()
						return
					end
					local data = decode(response)
					helperVersion = tonumber(data and data.version) or 1
					downloadsFolder = data and data.downloads
					handle(args)
				end)
			end,
		})
	end

	-- ---------- Safari ----------
	-- A real web browser. The PC helper (macos_helper.py) runs Edge or Chrome
	-- hidden and sends its page as pictures, which are painted into an
	-- EditableImage like YouTube's; clicks, scrolling and typing on the
	-- picture go back to it. One page at a time, in one window.
	local SAFARI_FAVORITES = {
		{"Google", "https://www.google.com", Color3.fromRGB(66, 133, 244)},
		{"YouTube", "https://www.youtube.com", Color3.fromRGB(255, 0, 51)},
		{"Wikipedia", "https://www.wikipedia.org", Color3.fromRGB(90, 90, 96)},
		{"Roblox", "https://www.roblox.com", Color3.fromRGB(30, 30, 34)},
		{"GitHub", "https://github.com", Color3.fromRGB(36, 41, 47)},
		{"DuckDuckGo", "https://duckduckgo.com", Color3.fromRGB(222, 88, 51)},
		{"Reddit", "https://www.reddit.com", Color3.fromRGB(255, 69, 0)},
		{"Apple", "https://www.apple.com", Color3.fromRGB(142, 142, 147)},
	}
	appBuilders.safari = function(args)
		openWindow({
			app = "safari", title = "", menuName = "Safari", width = 1040, height = 660, minWidth = 560, minHeight = 360,
			background = C.window,
			build = function(win)
				local HttpService = game:GetService("HttpService")
				local AssetService = game:GetService("AssetService")
				local content = win.content
				local open = true
				local started = false -- the helper's browser is showing this window's page
				local state = {url = "", title = "", loading = false, back = false, forward = false}
				local image, imageSize = nil, Vector2.zero
				local view = Vector2.new(1024, 576) -- the page's size in its own pixels
				local seq = -1 -- the newest picture painted
				local going = false -- a page asked for and not reported yet

				local function header(response, name)
					for key, value in pairs(response.Headers or {}) do
						if tostring(key):lower() == name then
							return value
						end
					end
					return nil
				end

				-- ---- Toolbar, in the title bar ----
				local function toolButton(icon, x)
					local button = macButton(win.body, {
						Position = UDim2.fromOffset(x, 12), Size = UDim2.fromOffset(30, 28), BackgroundColor3 = C.line, ZIndex = 5,
					})
					macCorner(button, 8)
					local glyph = macImage(button, icon, 18, C.ink, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 6})
					button.MouseEnter:Connect(function()
						button.BackgroundTransparency = 0.94
					end)
					button.MouseLeave:Connect(function()
						button.BackgroundTransparency = 1
					end)
					return button, glyph
				end
				local backButton, backIcon = toolButton(I.back, 92)
				local forwardButton, forwardIcon = toolButton(I.forward, 124)
				local field = macNew("Frame", {
					BackgroundColor3 = C.line, BackgroundTransparency = 0.93, BorderSizePixel = 0, Position = UDim2.fromOffset(168, 10),
					Size = UDim2.new(1, -186, 0, 32), ZIndex = 5, ClipsDescendants = true, Parent = win.body,
				})
				macCorner(field, UDim.new(1, 0))
				local fieldIcon = macImage(field, I.search, 15, C.inkSoft, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), ZIndex = 6})
				local address = macNew("TextBox", {
					BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", PlaceholderText = "Search or enter website name",
					PlaceholderColor3 = C.inkSoft, TextColor3 = C.ink, FontFace = macFont(Enum.FontWeight.Medium), TextSize = 14,
					TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd,
					Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -74, 1, 0), ZIndex = 6, Parent = field,
				})
				local reloadButton = macButton(field, {
					AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -5, 0.5, 0), Size = UDim2.fromOffset(28, 26),
					BackgroundColor3 = C.line, ZIndex = 6,
				})
				macCorner(reloadButton, UDim.new(1, 0))
				local reloadIcon = macImage(reloadButton, I.reload, 15, C.inkSoft, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 7})
				-- (loading: a blue line along the bottom of the address field)
				local progress = macNew("Frame", {
					BackgroundColor3 = C.accent, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
					Size = UDim2.new(0, 0, 0, 2), Visible = false, ZIndex = 7, Parent = field,
				})

				-- ---- The page ----
				local screen = macNew("ImageButton", {
					AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
					ScaleType = Enum.ScaleType.Stretch, Image = "", ZIndex = 2, Parent = content,
				})
				-- Typing goes into this hidden box while the page has the keyboard
				-- (so the keys don't also move your character), and on to the page
				local typer = macNew("TextBox", {
					BackgroundTransparency = 1, TextTransparency = 1, Text = "", ClearTextOnFocus = false, TextEditable = true,
					Size = UDim2.fromOffset(1, 1), ZIndex = 1, Parent = content,
				})

				-- Start page: favorites
				local startPage = macNew("Frame", {
					BackgroundColor3 = C.window, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 4, Parent = content,
				})
				macLabel(startPage, "Favorites", 22, Enum.FontWeight.Bold, C.ink, {
					AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56), Size = UDim2.fromOffset(520, 30), ZIndex = 5,
				})
				local tiles = macNew("Frame", {
					BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 100),
					Size = UDim2.fromOffset(520, 240), ZIndex = 5, Parent = startPage,
				})
				macNew("UIGridLayout", {CellSize = UDim2.fromOffset(110, 106), CellPadding = UDim2.fromOffset(26, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tiles})
				local startStatus = macLabel(startPage, "", 13, Enum.FontWeight.Regular, C.inkSoft, {
					AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 350), Size = UDim2.fromOffset(520, 20),
					TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5,
				})

				-- When the helper isn't there (or is too old)
				local notice = macNew("Frame", {BackgroundColor3 = C.window, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 8, Parent = content})
				macImage(notice, I.compass, 46, C.inkSoft, {AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.42, -44), ZIndex = 9})
				local noticeTitle = macLabel(notice, "", 20, Enum.FontWeight.Bold, C.ink, {
					AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.42, 0), Size = UDim2.fromOffset(520, 28),
					TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 9,
				})
				local noticeText = macLabel(notice, "", 14, Enum.FontWeight.Regular, C.inkSoft, {
					AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.42, 8), Size = UDim2.fromOffset(500, 84),
					TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, RichText = true, ZIndex = 9,
				})
				local noticeButtons = macNew("Frame", {
					BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.42, 100), Size = UDim2.fromOffset(300, 30),
					ZIndex = 9, Parent = notice,
				})
				macNew("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = noticeButtons,
				})
				local function noticeButton(text, order, primary)
					local button = macButton(noticeButtons, {
						Size = UDim2.fromOffset(140, 30), BackgroundColor3 = if primary then C.accent else C.line,
						BackgroundTransparency = if primary then 0 else 0.9, LayoutOrder = order, ZIndex = 10,
					})
					macCorner(button, UDim.new(1, 0))
					macLabel(button, text, 13, Enum.FontWeight.Medium, if primary then Color3.new(1, 1, 1) else C.ink, {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 11,
					})
					return button
				end
				local copyButton = noticeButton("Copy Helper Link", 1, false)
				local retryButton = noticeButton("Try Again", 2, true)
				local function showNotice(title, text)
					noticeTitle.Text, noticeText.Text = title, text
					notice.Visible = true
				end

				-- ---- Showing where the page is ----
				local function shortUrl(url)
					local host = url:match("^%a[%w+.-]*://([^/?#]+)")
					return if host then host:gsub("^www%.", "") else url
				end
				local loadingTween = nil
				local function paint()
					backIcon.ImageTransparency = if state.back then 0 else 0.65
					forwardIcon.ImageTransparency = if state.forward then 0 else 0.65
					if not address:IsFocused() then
						address.Text = if going then address.Text else shortUrl(state.url)
					end
					fieldIcon.Image = if state.url:match("^https://") then "rbxassetid://10723434711" else I.search -- Lucide "lock"
					win.title = if state.title ~= "" then state.title else "Safari"
					reloadIcon.Image = if state.loading then I.close else I.reload
					startPage.Visible = started and state.url == "" and not going
					local loading = state.loading or going
					if loading and not progress.Visible then
						progress.Visible = true
						progress.Size = UDim2.new(0, 0, 0, 2)
						loadingTween = tween(progress, 4, {Size = UDim2.new(0.85, 0, 0, 2)}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
					elseif not loading and progress.Visible then
						if loadingTween then
							loadingTween:Cancel()
						end
						progress.Visible = false
					end
				end

				-- ---- Talking to the helper ----
				-- The page's own pixels: the picture's size on screen, at most 1024 a side
				local function pictureSize()
					local size = screen.AbsoluteSize
					local w, h = math.max(200, size.X), math.max(150, size.Y)
					local k = math.min(1, 1024 / w, 1024 / h)
					return math.floor(w * k), math.floor(h * k)
				end
				local function openBrowser()
					local w, h = pictureSize()
					local data, response = macHelper.json(string.format("browser/open?w=%d&h=%d", w, h))
					if not data then
						local problem = nil
						pcall(function()
							problem = HttpService:JSONDecode(response.Body).error
						end)
						return false, problem or "The PC helper didn't answer."
					end
					view = Vector2.new(tonumber(data.width) or w, tonumber(data.height) or h)
					return true
				end
				local function go(text)
					text = tostring(text or ""):match("^%s*(.-)%s*$")
					if text == "" or not started then
						return
					end
					going = true
					address.Text = text
					paint()
					local response = macHelper.request("browser/go?url=" .. HttpService:UrlEncode(text))
					if response and tonumber(response.StatusCode) == 400 then
						local problem = "Safari can't open that."
						pcall(function()
							problem = HttpService:JSONDecode(response.Body).error
						end)
						going = false
						address.Text = ""
						address.PlaceholderText = problem
						task.delay(4, function()
							address.PlaceholderText = "Search or enter website name"
						end)
					end
					task.delay(1.5, function()
						going = false
					end)
				end
				local function command(path)
					task.spawn(macHelper.request, "browser/" .. path)
				end

				-- Input goes out one request at a time, in order; mouse moves are
				-- squashed into the newest one
				local queue, pendingMove, sending = {}, nil, false
				local function flush()
					if sending then
						return
					end
					sending = true
					task.spawn(function()
						while open and (#queue > 0 or pendingMove) do
							local query
							if #queue > 0 then
								query = table.remove(queue, 1)
							else
								query, pendingMove = pendingMove, nil
							end
							macHelper.request("browser/input?" .. query)
						end
						sending = false
					end)
				end
				local function send(query)
					if not started then
						return
					end
					if pendingMove then
						table.insert(queue, pendingMove)
						pendingMove = nil
					end
					table.insert(queue, query)
					flush()
				end
				local function sendMove(query)
					if started then
						pendingMove = query
						flush()
					end
				end

				-- Where the pointer is on the page, in the page's pixels
				local function pagePoint()
					local mouse = UserInputService:GetMouseLocation()
					local at, size = screenPos(screen), screen.AbsoluteSize
					local size2 = if imageSize.X > 0 then imageSize else view
					return math.floor(math.clamp((mouse.X - at.X) / math.max(size.X, 1), 0, 1) * size2.X),
						math.floor(math.clamp((mouse.Y - at.Y) / math.max(size.Y, 1), 0, 1) * size2.Y)
				end
				local function modifiers()
					local mods = 0
					if UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) or UserInputService:IsKeyDown(Enum.KeyCode.RightAlt) then
						mods += 1
					end
					if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
						mods += 2
					end
					if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift) then
						mods += 8
					end
					return mods
				end

				local pressed = nil -- {button, clicks} while a mouse button is down on the page
				local lastPress = {time = 0, x = 0, y = 0, count = 0}
				local function press(button, code)
					if not started or notice.Visible or startPage.Visible then
						return
					end
					typer:CaptureFocus()
					local x, y = pagePoint()
					local now = os.clock()
					local count = 1
					if button == "left" and now - lastPress.time < 0.45 and math.abs(x - lastPress.x) < 6 and math.abs(y - lastPress.y) < 6 then
						count = math.min(lastPress.count + 1, 3)
					end
					lastPress = {time = now, x = x, y = y, count = count}
					pressed = {button = button, clicks = count, code = code}
					send(string.format("kind=mouse&type=mousePressed&x=%d&y=%d&button=%s&buttons=%d&clicks=%d&mods=%d", x, y, button, code, count, modifiers()))
				end
				screen.MouseButton1Down:Connect(function()
					press("left", 1)
				end)
				screen.MouseButton2Down:Connect(function()
					if not macAntiAfk.justClicked() then
						press("right", 2)
					end
				end)
				local function release(input)
					if not pressed then
						return
					end
					local kind = if pressed.button == "left" then Enum.UserInputType.MouseButton1 else Enum.UserInputType.MouseButton2
					if input.UserInputType == kind then
						local x, y = pagePoint()
						send(string.format("kind=mouse&type=mouseReleased&x=%d&y=%d&button=%s&buttons=0&clicks=%d&mods=%d", x, y, pressed.button, pressed.clicks, modifiers()))
						pressed = nil
					end
				end
				table.insert(win.cleanup, UserInputService.InputEnded:Connect(release))
				local lastMove = 0
				table.insert(win.cleanup, UserInputService.InputChanged:Connect(function(input)
					if input.UserInputType ~= Enum.UserInputType.MouseMovement or not started or win.minimized then
						return
					end
					-- (over the page, or dragging from it)
					local mouse = UserInputService:GetMouseLocation()
					if not pressed and not (pointIn(screen, mouse) and frontWindow == win) then
						return
					end
					local now = os.clock()
					if now - lastMove < 1 / 40 then
						return
					end
					lastMove = now
					local x, y = pagePoint()
					sendMove(string.format("kind=mouse&type=mouseMoved&x=%d&y=%d&button=%s&buttons=%d&mods=%d", x, y,
						if pressed then pressed.button else "none", if pressed then pressed.code else 0, modifiers()))
				end))
				screen.InputChanged:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseWheel and started then
						local x, y = pagePoint()
						send(string.format("kind=mouse&type=mouseWheel&x=%d&y=%d&dx=0&dy=%d&mods=%d", x, y, -input.Position.Z * 120, modifiers()))
					end
				end)

				-- Typing: what lands in the hidden box goes to the page as text
				typer:GetPropertyChangedSignal("Text"):Connect(function()
					local text = typer.Text
					if text == "" then
						return
					end
					typer.Text = ""
					text = text:gsub("[\r\n]", "")
					local tabs = 0
					text = text:gsub("\t", function()
						tabs += 1
						return ""
					end)
					if text ~= "" then
						send("kind=text&text=" .. HttpService:UrlEncode(text))
					end
					for _ = 1, tabs do
						send("kind=key&key=Tab")
					end
				end)
				typer.FocusLost:Connect(function(enter)
					if enter and open then
						send("kind=key&key=Enter&mods=" .. modifiers())
						task.defer(function()
							if open then
								typer:CaptureFocus()
							end
						end)
					end
				end)
				local KEYS = {
					[Enum.KeyCode.Backspace] = "Backspace", [Enum.KeyCode.Delete] = "Delete", [Enum.KeyCode.Tab] = "Tab",
					[Enum.KeyCode.Left] = "ArrowLeft", [Enum.KeyCode.Right] = "ArrowRight", [Enum.KeyCode.Up] = "ArrowUp",
					[Enum.KeyCode.Down] = "ArrowDown", [Enum.KeyCode.Home] = "Home", [Enum.KeyCode.End] = "End",
					[Enum.KeyCode.PageUp] = "PageUp", [Enum.KeyCode.PageDown] = "PageDown",
				}
				local CONTROL_KEYS = {[Enum.KeyCode.A] = "a", [Enum.KeyCode.C] = "c", [Enum.KeyCode.X] = "x", [Enum.KeyCode.Z] = "z", [Enum.KeyCode.Y] = "y"}
				table.insert(win.cleanup, UserInputService.InputBegan:Connect(function(input)
					if not typer:IsFocused() then
						return
					end
					local mods = modifiers()
					if KEYS[input.KeyCode] then
						send("kind=key&key=" .. KEYS[input.KeyCode] .. "&mods=" .. mods)
					elseif CONTROL_KEYS[input.KeyCode] and bit32.band(mods, 2) ~= 0 then
						send("kind=key&key=" .. CONTROL_KEYS[input.KeyCode] .. "&mods=" .. mods)
					end
				end))

				-- ---- Toolbar buttons ----
				backButton.MouseButton1Click:Connect(function()
					if state.back then
						command("back")
					end
				end)
				forwardButton.MouseButton1Click:Connect(function()
					if state.forward then
						command("forward")
					end
				end)
				reloadButton.MouseButton1Click:Connect(function()
					if started and state.url ~= "" then
						command(if state.loading then "stop" else "reload")
					end
				end)
				address.Focused:Connect(function()
					address.Text = state.url
					address.TextXAlignment = Enum.TextXAlignment.Left
					address.SelectionStart = 1
					address.CursorPosition = #address.Text + 1
				end)
				address.FocusLost:Connect(function(enter)
					address.TextXAlignment = Enum.TextXAlignment.Center
					if enter and address.Text:match("%S") then
						task.spawn(go, address.Text)
					else
						paint()
					end
				end)
				for i, favorite in ipairs(SAFARI_FAVORITES) do
					local tile = macButton(tiles, {LayoutOrder = i, ZIndex = 6})
					local square = macNew("Frame", {
						BackgroundColor3 = favorite[3], BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
						Size = UDim2.fromOffset(64, 64), ZIndex = 6, Parent = tile,
					})
					macCorner(square, 16)
					macLabel(square, favorite[1]:sub(1, 1), 30, Enum.FontWeight.Bold, Color3.new(1, 1, 1), {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7,
					})
					macLabel(tile, favorite[1], 13, Enum.FontWeight.Medium, C.ink, {
						Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6,
					})
					tile.MouseButton1Click:Connect(function()
						task.spawn(go, favorite[2])
					end)
				end

				-- ---- Pictures and state, while the window is open ----
				local function runPictures()
					local misses = 0
					while open and started do
						local response = macHelper.request("browser/frame?after=" .. seq .. "&wait=0.5")
						if not open or not started then
							break
						end
						local code = response and tonumber(response.StatusCode)
						if code == 200 then
							misses = 0
							local w, h = tonumber(header(response, "x-width")), tonumber(header(response, "x-height"))
							local body = response.Body
							if w and h and type(body) == "string" and #body == w * h * 4 then
								if not image or imageSize.X ~= w or imageSize.Y ~= h then
									if image then
										image:Destroy()
									end
									local ok, made = pcall(function()
										return AssetService:CreateEditableImage({Size = Vector2.new(w, h)})
									end)
									image = if ok then made else nil
									imageSize = if ok then Vector2.new(w, h) else Vector2.zero
									if image then
										screen.ImageContent = Content.fromObject(image)
									end
								end
								if image then
									image:WritePixelsBuffer(Vector2.zero, imageSize, buffer.fromstring(body))
								end
								seq = tonumber(header(response, "x-seq")) or seq
							end
						elseif code == 204 then
							misses = 0
							-- (a helper started again counts from 0)
							local newest = tonumber(header(response, "x-seq"))
							if newest and newest < seq then
								seq = -1
							end
						else
							misses += 1
							if misses >= 6 then
								started = false
								showNotice("Safari lost the PC helper", "It stopped answering. Start <b>macos_helper.py</b> again, then press Try Again.")
								break
							end
							task.wait(0.5)
						end
					end
				end
				local function runState()
					while open and started do
						local data = macHelper.json("browser/state")
						if not open or not started then
							break
						end
						if data then
							state.url = tostring(data.url or "")
							state.title = tostring(data.title or "")
							state.loading = data.loading == true
							state.back, state.forward = data.back == true, data.forward == true
							if state.url ~= "" then
								going = false
							end
							paint()
						end
						task.wait(0.35)
					end
				end

				local function start()
					notice.Visible = false
					startPage.Visible = true
					startStatus.Text = "Starting Safari…"
					local ping = macHelper.json("ping")
					if not open then
						return
					end
					if not ping then
						showNotice("Safari needs the PC helper", "Roblox can't show web pages by itself, so a small program on your PC runs a real browser for it. "
							.. "Install Python, download <b>macos_helper.py</b> from the macOS in Roblox repo and run <b>python macos_helper.py</b>. "
							.. "It uses Microsoft Edge or Google Chrome.")
						return
					elseif (tonumber(ping.version) or 1) < 3 then
						showNotice("Update the PC helper", "This helper is the old YouTube helper. Download <b>macos_helper.py</b> from the macOS in Roblox repo and run it instead.")
						return
					elseif ping.browser == false then
						showNotice("Safari needs a browser", "The PC helper uses Microsoft Edge or Google Chrome to show pages, and found neither on this PC.")
						return
					end
					local ok, problem = openBrowser()
					if not open then
						return
					end
					if not ok then
						showNotice("Safari couldn't start", tostring(problem))
						return
					end
					started = true
					startStatus.Text = ""
					seq = -1
					task.spawn(runPictures)
					task.spawn(runState)
					if args.url then
						go(args.url)
						args.url = nil
					end
				end

				-- A new size for the page when the window changes size (after a moment)
				local resizeId = 0
				screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
					resizeId += 1
					local id = resizeId
					task.delay(0.4, function()
						if id == resizeId and open and started then
							local w, h = pictureSize()
							if w ~= view.X or h ~= view.Y then
								openBrowser()
							end
						end
					end)
				end)
				copyButton.MouseButton1Click:Connect(function()
					pcall(setclipboard, MAC_HELPER_FILE)
					noticeTitle.Text = "Link copied"
				end)
				retryButton.MouseButton1Click:Connect(function()
					task.spawn(start)
				end)
				-- Opened again with a page (Ask, or a link from another app)
				function win.handle(request)
					if request.url then
						if started then
							task.spawn(go, request.url)
						else
							args.url = request.url
						end
					end
				end
				function win.canFullscreen()
					return true
				end
				table.insert(win.cleanup, function()
					open = false
					started = false
					if image then
						image:Destroy()
						image = nil
					end
					-- (the helper closes its browser, so it isn't left drawing pages)
					task.spawn(macHelper.request, "browser/close")
				end)
				paint()
				task.spawn(start)
			end,
		})
	end

	-- ---------- Desktop icons ----------
	-- What's in the workspace's Desktop folder, down the right side of the
	-- screen like a Mac's. Double-click opens; drag an icon to move it (where
	-- each one goes is remembered), onto a folder to put it inside, or onto the
	-- Trash in the Dock. Right-click for New Folder, New Text File and the rest.
	do
		local ICON_W, ICON_H = 92, 100
		local iconLayer = macNew("Frame", {Name = "DesktopIcons", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = root})
		desktopFiles.layer = iconLayer
		-- (its empty part takes right-clicks, and clicks that deselect)
		local backdrop = macButton(iconLayer, {Size = UDim2.fromScale(1, 1), ZIndex = 1})
		local icons = {} -- path -> {entry, button, label, highlight}
		local selected = nil
		local renameWhenListed = nil
		local drag = nil -- {icon, start (mouse), origin (points), moved, target}
		pcall(function()
			if not isfolder(MAC_DESKTOP_FOLDER) then
				makefolder(MAC_DESKTOP_FOLDER)
			end
		end)
		local function positions()
			if type(macSettings.desktopIcons) ~= "table" then
				macSettings.desktopIcons = {}
			end
			return macSettings.desktopIcons
		end
		-- Where the index-th icon goes by itself (0 = top right, then down)
		local function spot(index)
			local top = D.menuHeight + 12
			local rows = math.max(1, math.floor((dockTop() - top - 8) / ICON_H))
			return Vector2.new(screenW - 14 - (index // rows + 1) * ICON_W, top + (index % rows) * ICON_H)
		end

		local function paint(icon, on)
			icon.highlight.BackgroundTransparency = if on then 0.72 else 1
			icon.label.BackgroundTransparency = if on then 0 else 1
		end
		local function select(icon)
			if selected and selected ~= icon and selected.button.Parent then
				paint(selected, false)
			end
			selected = icon
			if icon then
				paint(icon, true)
			end
		end

		-- A folder (blue, with a tab) or a page (with its kind on it), drawn
		-- with frames; a picture shows itself
		local function drawIcon(holder, entry)
			local ext = macExtension(entry.name)
			if entry.folder then
				local back = macNew("Frame", {BackgroundColor3 = Color3.fromRGB(70, 150, 230), BorderSizePixel = 0, Position = UDim2.fromOffset(5, 8), Size = UDim2.fromOffset(22, 12), ZIndex = 3, Parent = holder})
				macCorner(back, 3)
				local body = macNew("Frame", {BackgroundColor3 = Color3.fromRGB(84, 164, 240), BorderSizePixel = 0, Position = UDim2.fromOffset(3, 13), Size = UDim2.fromOffset(54, 38), ZIndex = 3, Parent = holder})
				macCorner(body, 5)
				local front = macNew("Frame", {BackgroundColor3 = Color3.fromRGB(120, 196, 255), BorderSizePixel = 0, Position = UDim2.fromOffset(3, 19), Size = UDim2.fromOffset(54, 32), ZIndex = 4, Parent = holder})
				macCorner(front, 5)
				macNew("UIGradient", {
					Rotation = 90, Parent = front,
					Color = ColorSequence.new(Color3.fromRGB(150, 212, 255), Color3.fromRGB(96, 178, 248)),
				})
				return
			end
			if MAC_IMAGE_EXTENSIONS[ext] then
				local ok, asset = pcall(macCustomAsset, entry.path)
				if ok then
					local picture = macNew("ImageLabel", {
						BackgroundTransparency = 1, Image = asset, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(56, 52), ZIndex = 3, Parent = holder,
					})
					return picture
				end
			end
			local page = macNew("Frame", {
				BackgroundColor3 = Color3.fromRGB(252, 252, 253), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(42, 52), ZIndex = 3, Parent = holder,
			})
			macCorner(page, 4)
			macStroke(page, Color3.new(0, 0, 0), 0.82, 1)
			if MAC_TEXT_EXTENSIONS[ext] then
				for i = 0, 4 do
					macNew("Frame", {
						BackgroundColor3 = Color3.fromRGB(196, 196, 202), BorderSizePixel = 0, Position = UDim2.fromOffset(7, 8 + i * 5),
						Size = UDim2.fromOffset(if i == 4 then 16 else 28, 2), ZIndex = 4, Parent = page,
					})
				end
			else
				local _, glyph = macFileKind(entry.name, false)
				macImage(page, glyph, 20, if MAC_AUDIO_EXTENSIONS[ext] then Color3.fromRGB(250, 45, 85) else Color3.fromRGB(120, 120, 128), {
					AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(21, 9), ZIndex = 4,
				})
			end
			if ext ~= "" then
				macLabel(page, ext:upper():sub(1, 4), 9, Enum.FontWeight.Bold, Color3.fromRGB(120, 120, 128), {
					AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4), Size = UDim2.fromOffset(40, 11),
					TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4,
				})
			end
		end

		local refresh
		local function iconMenu(icon)
			select(icon)
			local entry = icon.entry
			showContextMenu({
				{"Open", function()
					openItem(entry.path, entry.folder)
				end},
				"-",
				{"Rename", function()
					if icon.label.Parent then
						beginRename(icon.label, entry.path, function(renamed)
							if renamed then
								local all = positions()
								all[macFiles.name(renamed)] = all[entry.name]
								all[entry.name] = nil
								saveMacSettings()
								refresh()
							end
						end)
					end
				end},
				{"Duplicate", function()
					local copy, problem = macFiles.duplicate(entry.path)
					if not copy then
						notify({app = "finder", title = "Couldn't duplicate “" .. entry.name .. "”", text = problem})
					end
				end},
				{"Copy Path", function()
					pcall(setclipboard, entry.path)
				end},
				"-",
				{"Move to Trash", function()
					trashItem(entry.path)
				end},
			})
		end
		local function makeNew(kind)
			local ok, path = pcall(if kind == "folder" then macFiles.newFolder else macFiles.newTextFile, MAC_DESKTOP_FOLDER)
			if not ok then
				notify({app = "finder", title = "Couldn't make it on the desktop", text = tostring(path)})
				return
			end
			-- (where the pointer was, when made from the desktop's menu)
			if desktopFiles.placeNext then
				positions()[macFiles.name(path)] = {desktopFiles.placeNext.X, desktopFiles.placeNext.Y}
				desktopFiles.placeNext = nil
				saveMacSettings()
			end
			renameWhenListed = path
			refresh()
		end
		desktopFiles.makeNew = makeNew
		desktopFiles.selected = function()
			return selected and selected.button.Parent and selected.entry or nil
		end
		desktopFiles.rename = function()
			if selected and selected.label.Parent then
				local entry = selected.entry
				beginRename(selected.label, entry.path, function(renamed)
					if renamed then
						local all = positions()
						all[macFiles.name(renamed)] = all[entry.name]
						all[entry.name] = nil
						saveMacSettings()
						refresh()
					end
				end)
			end
		end

		-- Roblox can pass a click on a window's content (Masters', say) down to
		-- buttons underneath, so the desktop only takes clicks no window covers
		local function underWindow()
			local mouse = UserInputService:GetMouseLocation()
			for _, win in ipairs(windows) do
				if not win.closed and not win.minimized and win.frame.Visible and win.frame.Parent and pointIn(win.frame, mouse) then
					return true
				end
			end
			return false
		end
		backdrop.MouseButton1Click:Connect(function()
			if not underWindow() then
				select(nil)
			end
		end)
		backdrop.MouseButton2Click:Connect(function()
			if underWindow() then
				return
			end
			select(nil)
			-- (new things go where you right-clicked; outside the window the
			-- pointer reads as -1, -1, and they take the next free spot instead)
			local mouse = UserInputService:GetMouseLocation()
			local at = if mouse.X >= 0 and mouse.Y >= 0
				then Vector2.new(math.clamp(mouse.X / s - ICON_W / 2, 0, screenW - ICON_W), math.clamp(mouse.Y / s - 30, D.menuHeight, dockTop() - ICON_H))
				else nil
			showContextMenu({
				{"New Folder", function()
					desktopFiles.placeNext = at
					makeNew("folder")
				end},
				{"New Text File", function()
					desktopFiles.placeNext = at
					makeNew("text")
				end},
				"-",
				{"Open Desktop in Finder", function()
					openApp("finder", {path = MAC_DESKTOP_FOLDER, newWindow = true})
				end},
				{"Clean Up", function()
					macSettings.desktopIcons = {}
					saveMacSettings()
					refresh()
				end},
				"-",
				{"Edit Widgets…", function()
					if desktopWidgets.edit then
						desktopWidgets.edit()
					end
				end},
				{"Change Wallpaper…", function()
					openApp("settings", {pane = "Wallpaper"})
				end},
			})
		end)

		-- What an icon being dragged is over: a folder icon or the Trash
		local function dropTarget(point)
			local trash = dockItems.trash
			if trash and trash.button.Parent and pointIn(trash.button, point) then
				return "trash"
			end
			for _, icon in pairs(icons) do
				if icon ~= drag.icon and icon.entry.folder and pointIn(icon.button, point) then
					return icon
				end
			end
			return nil
		end
		connect(UserInputService.InputChanged, function(input)
			if not drag or input.UserInputType ~= Enum.UserInputType.MouseMovement then
				return
			end
			local mouse = UserInputService:GetMouseLocation()
			local delta = (mouse - drag.start) / s
			if not drag.moved and delta.Magnitude < 4 then
				return
			end
			drag.moved = true
			drag.icon.button.Position = UDim2.fromOffset(drag.origin.X + delta.X, drag.origin.Y + delta.Y)
			drag.icon.button.ZIndex = 5
			local target = dropTarget(mouse)
			if target ~= drag.target then
				if type(drag.target) == "table" and drag.target.button.Parent then
					paint(drag.target, false)
				end
				drag.target = target
				if type(target) == "table" then
					target.highlight.BackgroundTransparency = 0.6
				end
			end
		end)
		connect(UserInputService.InputEnded, function(input)
			if not drag or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			local current = drag
			drag = nil
			if not current.moved then
				return
			end
			local icon, target = current.icon, current.target
			icon.button.ZIndex = 2
			if target == "trash" then
				if not trashItem(icon.entry.path) then
					refresh()
				end
			elseif type(target) == "table" then
				paint(target, false)
				local moved, problem = macFiles.move(icon.entry.path, macFiles.join(target.entry.path, icon.entry.name))
				if not moved then
					notify({app = "finder", title = "Couldn't move “" .. icon.entry.name .. "”", text = problem})
					refresh()
				end
			else
				local p = icon.button.Position
				positions()[icon.entry.name] = {
					math.clamp(p.X.Offset, 0, math.max(0, screenW - ICON_W)), math.clamp(p.Y.Offset, D.menuHeight, math.max(D.menuHeight, dockTop() - ICON_H)),
				}
				saveMacSettings()
				refresh()
			end
		end)

		local lastFingerprint = nil
		function refresh()
			if not alive then
				return
			end
			local keep = selected and selected.entry.path
			selected = nil
			for _, icon in pairs(icons) do
				icon.button:Destroy()
			end
			table.clear(icons)
			local ok, entries = pcall(macFiles.list, MAC_DESKTOP_FOLDER)
			entries = if ok then entries else {}
			local names = {}
			local saved = positions()
			local index = 0
			for _, entry in ipairs(entries) do
				table.insert(names, entry.name)
				local place = saved[entry.name]
				local at
				if type(place) == "table" and tonumber(place[1]) and tonumber(place[2]) then
					at = Vector2.new(math.clamp(tonumber(place[1]), 0, math.max(0, screenW - ICON_W)), math.clamp(tonumber(place[2]), D.menuHeight, math.max(D.menuHeight, dockTop() - ICON_H)))
				else
					at = spot(index)
					index += 1
				end
				local button = macButton(iconLayer, {Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(ICON_W, ICON_H), ZIndex = 2})
				local highlight = macNew("Frame", {
					BackgroundColor3 = Color3.fromRGB(20, 20, 24), BackgroundTransparency = 1, BorderSizePixel = 0,
					AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(66, 60), ZIndex = 2, Parent = button,
				})
				macCorner(highlight, 8)
				local holder = macNew("Frame", {
					BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(60, 56),
					ZIndex = 3, Parent = button,
				})
				drawIcon(holder, entry)
				local label = macLabel(button, entry.name, 12, Enum.FontWeight.Medium, Color3.new(1, 1, 1), {
					AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 64), Size = UDim2.fromOffset(ICON_W - 4, 32),
					TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
					TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = C.accent, BackgroundTransparency = 1,
					TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.65, ZIndex = 3,
				})
				macCorner(label, 4)
				local icon = {entry = entry, button = button, label = label, highlight = highlight}
				icons[entry.path] = icon
				local lastClick = 0
				button.MouseButton1Down:Connect(function()
					if underWindow() then
						return
					end
					local now = os.clock()
					if selected == icon and now - lastClick < 0.4 then
						drag = nil
						openItem(entry.path, entry.folder)
						return
					end
					lastClick = now
					select(icon)
					drag = {icon = icon, start = UserInputService:GetMouseLocation(), origin = at, moved = false}
				end)
				button.MouseButton2Click:Connect(function()
					if not underWindow() then
						iconMenu(icon)
					end
				end)
				if keep == entry.path then
					select(icon)
				end
			end
			lastFingerprint = table.concat(names, "\n")
			if renameWhenListed and icons[renameWhenListed] then
				local icon = icons[renameWhenListed]
				renameWhenListed = nil
				select(icon)
				task.defer(beginRename, icon.label, icon.entry.path, function(renamed)
					if renamed then
						local all = positions()
						all[macFiles.name(renamed)] = all[icon.entry.name]
						all[icon.entry.name] = nil
						saveMacSettings()
						refresh()
					end
				end)
			end
		end
		local stopFiles = macFiles.onChange(function()
			if not drag and not renaming then
				refresh()
			end
		end)
		table.insert(layoutCallbacks, function()
			if not drag and not renaming then
				refresh()
			end
		end)
		-- (and changes made some other way: Terminal, Ask or another script)
		task.spawn(function()
			while alive do
				task.wait(2)
				if alive and not drag and not renaming then
					local ok, entries = pcall(macFiles.list, MAC_DESKTOP_FOLDER)
					local names = {}
					for _, entry in ipairs(ok and entries or {}) do
						table.insert(names, entry.name)
					end
					if table.concat(names, "\n") ~= lastFingerprint then
						refresh()
					end
				end
			end
			stopFiles()
		end)
		refresh()
	end

	-- ---------- Widgets ----------
	-- macOS's desktop widgets, in Liquid Glass: Clock (an analog dial; the
	-- medium one adds the time and date) and Batteries (the PC's battery and
	-- its wireless devices', like Logitech or Bluetooth headphones, from the
	-- PC helper). Drag one to move it; right-click for its size, Remove Widget
	-- and Edit Widgets… (also on the desktop's right-click menu), which opens a
	-- gallery to add more. The glass is like the Dock's (rendered once on the
	-- wallpaper, drawn live over the 3D scene), with its lensing rim at the
	-- borders. Where they are is kept in macSettings.widgets.
	do
		local SIZES = {small = Vector2.new(158, 158), medium = Vector2.new(338, 158)}
		local RADIUS = 24
		local GAP = 16
		local ORANGE = Color3.fromRGB(255, 159, 10)
		local GREEN, RED = Color3.fromRGB(48, 209, 88), Color3.fromRGB(255, 69, 58)
		local DEVICE_ICONS = {
			headphones = "rbxassetid://10723406165", mouse = "rbxassetid://10734898592",
			keyboard = "rbxassetid://10723416765", gamepad = "rbxassetid://10723395215",
			speaker = "rbxassetid://10734965419", mic = "rbxassetid://10734888864",
			laptop = I.laptop, device = "rbxassetid://10709776655", -- (Lucide "bluetooth")
		}
		local CHARGING_ICON = "rbxassetid://10709774068" -- Lucide "battery-charging"
		-- Clear glass on the wallpaper: a lensing rim about as wide as the
		-- Dock's, a light frost, and darkened a little so white text stays readable
		local CLEAR_GLASS = {
			thickness = 0.16, refraction = 2.1, aberration = 0.22,
			frost = 0.05,
			tint = Color3.fromRGB(16, 16, 20), tintAlpha = 0.14,
			fresnelSize = 0.07, fresnelHardness = 0.4, fresnelIntensity = 0.45,
			glareSize = 0.14, glareHardness = 0.4, glareIntensity = 0.85,
			glareConvergence = 0.9, glareOpposite = 0.5, glareAngle = -50,
		}
		-- Over the bright 3D sky: frosted (light, or dark in Dark appearance), like the menus
		local FROSTED_GLASS = table.clone(CLEAR_GLASS)
		FROSTED_GLASS.frost = 0.1
		FROSTED_GLASS.tintAlpha = 0.45
		-- (half a gradient opaque, half see-through: a battery ring's arc)
		local HALF = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.5001, 1), NumberSequenceKeypoint.new(1, 1),
		})

		local layer = macNew("Frame", {Name = "Widgets", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = desktopFiles.layer or root})
		local widgets = {} -- {record, frame, content, ui, ...}
		local gallery = nil -- Edit Widgets' gallery, while it's open
		local drag = nil -- {widget, start (mouse), origin (points), moved}

		local function records()
			if type(macSettings.widgets) ~= "table" then
				-- (to begin with: a Clock and Batteries in the top left)
				macSettings.widgets = {
					{kind = "clock", size = "small", x = 20, y = D.menuHeight + 14},
					{kind = "batteries", size = "small", x = 20 + SIZES.small.X + GAP, y = D.menuHeight + 14},
				}
				saveMacSettings()
			end
			return macSettings.widgets
		end
		local function sizeOf(record)
			return SIZES[record.size] or SIZES.small
		end
		-- The top of the free desktop: under the menu bar, and under Roblox's
		-- own buttons in the top left while they're showing
		local function topLimit()
			local inset = 0
			if not macTopBar.hidden then
				pcall(function()
					inset = game:GetService("GuiService"):GetGuiInset().Y / s
				end)
			end
			return math.max(D.menuHeight, inset)
		end
		-- Inside the desktop, between the menu bar (and Roblox's buttons) and the Dock
		local function clampSpot(x, y, size)
			local top = topLimit() + 6
			return math.clamp(math.round(x), 4, math.max(4, screenW - size.X - 4)),
				math.clamp(math.round(y), top, math.max(top, dockTop() - size.Y - 6))
		end
		-- Roblox can pass a click on a window down to what's under it
		local function underWindow()
			local mouse = UserInputService:GetMouseLocation()
			for _, win in ipairs(windows) do
				if not win.closed and not win.minimized and win.frame.Visible and win.frame.Parent and pointIn(win.frame, mouse) then
					return true
				end
			end
			return false
		end

		-- What the glass is here and now: "clear" (rendered on the wallpaper),
		-- "frosted" (live over the 3D scene) or "plain" (a dark frosted fill,
		-- over a wallpaper picture of your own)
		local function glassStyle()
			if session.mode == "wallpaper" and not assets.wallpaper and assets.glow ~= nil then
				return "clear"
			elseif session.mode == "scene" and macSky ~= nil then
				return "frosted"
			end
			return "plain"
		end
		-- Text and icon colors: white on clear glass (dark where what's behind
		-- is bright) and on the dark fill, dark on light frosted glass. (Shades
		-- off the palette's, so switching appearance leaves them alone.)
		local function inkFor(style, bright)
			local dark = if style == "frosted" then appearance ~= "dark" elseif style == "clear" then bright else false
			if dark then
				return {ink = Color3.fromRGB(28, 28, 30), soft = Color3.fromRGB(84, 84, 90), track = 0.84}
			end
			return {ink = Color3.new(1, 1, 1), soft = Color3.fromRGB(226, 226, 232), track = 0.78}
		end

		-- ---- Clock ----
		-- An analog dial like macOS's Clock widget: numbers, minute ticks, the
		-- day, hour and minute hands and an orange second hand that sweeps.
		-- Returns tick(now) to move the hands.
		local function dial(parent, diameter, x, y)
			local r = diameter / 2
			local face = macNew("Frame", {
				BackgroundColor3 = C.surface, BorderSizePixel = 0, Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(diameter, diameter), ZIndex = 5, Parent = parent,
			})
			macCorner(face, UDim.new(0.5, 0))
			for i = 0, 59 do
				if i % 5 ~= 0 then
					local a, d = math.rad(i * 6), r - 6
					macNew("Frame", {
						BackgroundColor3 = C.inkSoft, BackgroundTransparency = 0.3, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromOffset(r + math.sin(a) * d, r - math.cos(a) * d), Size = UDim2.fromOffset(1, 4),
						Rotation = i * 6, ZIndex = 6, Parent = face,
					})
				end
			end
			for hour = 1, 12 do
				local a, d = math.rad(hour * 30), r - 16
				macLabel(face, tostring(hour), math.round(diameter * 0.125), Enum.FontWeight.SemiBold, C.ink, {
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(r + math.sin(a) * d, r - math.cos(a) * d),
					Size = UDim2.fromOffset(26, 20), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6,
				})
			end
			local day = macLabel(face, "", math.round(diameter * 0.085), Enum.FontWeight.Bold, C.inkSoft, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(r, r - diameter * 0.2), Size = UDim2.fromOffset(60, 14),
				TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6,
			})
			-- A hand turns about the dial's middle: it's the top half of a holder
			-- twice its length (plus a tail past the middle), and the holder turns
			local function hand(length, width, color, tail, z)
				local holder = macNew("Frame", {
					BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(r, r),
					Size = UDim2.fromOffset(width, 2 * length), ZIndex = z, Parent = face,
				})
				local bar = macNew("Frame", {
					BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, length + tail), ZIndex = z, Parent = holder,
				})
				macCorner(bar, UDim.new(0.5, 0))
				return holder
			end
			local hourHand = hand(r * 0.5, 5, C.ink, 3, 7)
			local minuteHand = hand(r * 0.76, 3.5, C.ink, 3, 8)
			local secondHand = hand(r * 0.84, 1.5, ORANGE, r * 0.2, 9)
			local cap = macNew("Frame", {
				BackgroundColor3 = C.ink, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(r, r),
				Size = UDim2.fromOffset(9, 9), ZIndex = 10, Parent = face,
			})
			macCorner(cap, UDim.new(0.5, 0))
			local pin = macNew("Frame", {
				BackgroundColor3 = ORANGE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(5, 5), ZIndex = 11, Parent = cap,
			})
			macCorner(pin, UDim.new(0.5, 0))
			local lastDay = nil
			return function(now)
				local t = now:ToLocalTime()
				local seconds = t.Second + t.Millisecond / 1000
				local minutes = t.Minute + seconds / 60
				secondHand.Rotation = seconds * 6
				minuteHand.Rotation = minutes * 6
				hourHand.Rotation = (t.Hour % 12 + minutes / 60) * 30
				if t.Day ~= lastDay then
					lastDay = t.Day
					day.Text = now:FormatLocalTime("ddd", "en-us"):upper()
				end
			end
		end

		local CONTENT = {}
		CONTENT.clock = function(content, record, colors)
			local size = sizeOf(record)
			local diameter = size.Y - 28
			local turn = dial(content, diameter, 14, 14)
			local texts = nil
			if record.size == "medium" then
				-- and beside it, the day, the time and the date
				local left = 14 + diameter + 22
				local width = size.X - left - 14
				texts = {
					macLabel(content, "", 15, Enum.FontWeight.SemiBold, colors.ink, {Position = UDim2.fromOffset(left, 28), Size = UDim2.fromOffset(width, 20), ZIndex = 5}),
					macLabel(content, "", 42, Enum.FontWeight.Bold, colors.ink, {Position = UDim2.fromOffset(left, 50), Size = UDim2.fromOffset(width, 50), RichText = true, ZIndex = 5}),
					macLabel(content, "", 15, Enum.FontWeight.Medium, colors.soft, {Position = UDim2.fromOffset(left, 104), Size = UDim2.fromOffset(width, 20), ZIndex = 5}),
				}
			end
			local lastSecond = nil
			return {tick = function()
				local now = DateTime.now()
				turn(now)
				if texts and now.UnixTimestamp ~= lastSecond then
					lastSecond = now.UnixTimestamp
					texts[1].Text = now:FormatLocalTime("dddd", "en-us")
					texts[2].Text = now:FormatLocalTime("h:mm", "en-us") .. '<font size="17"> ' .. now:FormatLocalTime("A", "en-us") .. "</font>"
					texts[3].Text = now:FormatLocalTime("MMMM D", "en-us")
				end
			end}
		end

		-- ---- Batteries ----
		-- The PC's battery (if it has one) and every wireless device the PC
		-- helper finds with a battery: nil and why when there's nothing to show
		local function deviceList()
			local status = macHelper.status
			if not status then
				return nil, "helper"
			end
			local list = {}
			if type(status.battery) == "table" and tonumber(status.battery.percent) then
				table.insert(list, {name = "This PC", kind = "laptop", percent = tonumber(status.battery.percent), charging = status.battery.charging == true})
			end
			if type(status.devices) ~= "table" then
				return list, "old" -- (a helper from before devices)
			end
			for _, device in ipairs(status.devices) do
				if type(device) == "table" and tonumber(device.percent) then
					table.insert(list, {
						name = tostring(device.name or "Device"), kind = if DEVICE_ICONS[device.kind] then device.kind else "device",
						percent = math.clamp(tonumber(device.percent), 0, 100), charging = device.charging == true, hours = tonumber(device.hours_left),
					})
				end
			end
			return list, nil
		end
		-- A battery ring: a faint track, and an arc from 12 o'clock clockwise.
		-- The arc is two halves, each a circle's outline clipped to one side of
		-- the ring with a half-see-through gradient turned to where it ends.
		-- Returns the ring and set(fraction, color).
		local function ring(parent, diameter, thickness, colors, position)
			local holder = macNew("Frame", {BackgroundTransparency = 1, Position = position, Size = UDim2.fromOffset(diameter, diameter), ZIndex = 5, Parent = parent})
			local inner = diameter - 2 * thickness
			local function circle(into, x, color, transparency)
				local shape = macNew("Frame", {
					BackgroundTransparency = 1, Position = UDim2.fromOffset(x, thickness), Size = UDim2.fromOffset(inner, inner), ZIndex = 5, Parent = into,
				})
				macCorner(shape, UDim.new(0.5, 0))
				return macNew("UIStroke", {Color = color, Transparency = transparency, Thickness = thickness, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = shape})
			end
			circle(holder, thickness, colors.ink, colors.track)
			local halves = {}
			for i = 1, 2 do
				local clip = macNew("Frame", {
					BackgroundTransparency = 1, ClipsDescendants = true, Position = UDim2.fromOffset(if i == 1 then diameter / 2 else 0, 0),
					Size = UDim2.fromOffset(diameter / 2, diameter), ZIndex = 5, Parent = holder,
				})
				local stroke = circle(clip, if i == 1 then thickness - diameter / 2 else thickness, GREEN, 0)
				halves[i] = {stroke = stroke, gradient = macNew("UIGradient", {Transparency = HALF, Parent = stroke})}
			end
			return holder, function(fraction, color)
				local angle = math.clamp(fraction, 0, 1) * 360
				halves[1].gradient.Rotation = math.clamp(angle, 0, 180)
				halves[2].gradient.Rotation = math.clamp(angle, 180, 360)
				for i, half in ipairs(halves) do
					half.stroke.Color = color
					half.stroke.Enabled = angle > (i - 1) * 180
				end
			end
		end
		CONTENT.batteries = function(content, record, colors)
			local size = sizeOf(record)
			local medium = record.size == "medium"
			local function slot(device, diameter, thickness, iconSize, x, y)
				local holder, set = ring(content, diameter, thickness, colors, UDim2.fromOffset(x, y))
				if not device then
					set(0, GREEN)
					return
				end
				set(device.percent / 100, if device.percent <= 20 and not device.charging then RED else GREEN)
				macImage(holder, DEVICE_ICONS[device.kind], iconSize, colors.ink, {
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 6,
				})
				if device.charging then
					-- (a green badge with a bolt at the top of the ring)
					local badge = macNew("Frame", {
						BackgroundColor3 = GREEN, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, thickness / 2),
						Size = UDim2.fromOffset(16, 16), ZIndex = 7, Parent = holder,
					})
					macCorner(badge, UDim.new(0.5, 0))
					macImage(badge, CHARGING_ICON, 11, Color3.new(1, 1, 1), {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 8})
				end
			end
			local function paint()
				content:ClearAllChildren()
				local list, problem = deviceList()
				if not list or #list == 0 then
					macImage(content, I.battery, 30, colors.ink, {
						AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, size.Y / 2 - 22), ImageTransparency = 0.25, ZIndex = 5,
					})
					macLabel(content, if problem == "helper" then "Run the PC helper to see your devices"
						elseif problem == "old" then "Update the PC helper to see your devices"
						else "No wireless devices with a battery", 12, Enum.FontWeight.Medium, colors.soft, {
						AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, size.Y / 2), Size = UDim2.new(1, -32, 0, 34),
						TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 5,
					})
					return
				end
				if not medium and #list == 1 then
					-- One device: a big ring, its name and its charge
					local device = list[1]
					slot(device, 86, 8, 34, (size.X - 86) / 2, 14)
					macLabel(content, device.name, 12, Enum.FontWeight.Medium, colors.soft, {
						Position = UDim2.fromOffset(12, 104), Size = UDim2.fromOffset(size.X - 24, 15),
						TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5,
					})
					macLabel(content, math.round(device.percent) .. "%" .. (if device.hours and not device.charging then '<font size="13"> · ' .. math.round(device.hours) .. " h</font>" else ""), 22, Enum.FontWeight.Bold, colors.ink, {
						Position = UDim2.fromOffset(12, 119), Size = UDim2.fromOffset(size.X - 24, 26), RichText = true,
						TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5,
					})
				elseif not medium then
					-- Up to four rings, two by two
					for i = 1, 4 do
						local col, row = (i - 1) % 2, (i - 1) // 2
						slot(list[i], 56, 6, 22, 14 + col * 65 + 4.5, 14 + row * 65 + 4.5)
					end
				else
					-- Up to four in a row, each with its charge and name
					local cell = (size.X - 28) / 4
					for i = 1, 4 do
						local device = list[i]
						local x = 14 + (i - 1) * cell
						slot(device, 62, 7, 24, x + (cell - 62) / 2, 18)
						if device then
							macLabel(content, math.round(device.percent) .. "%", 18, Enum.FontWeight.SemiBold, colors.ink, {
								Position = UDim2.fromOffset(x, 88), Size = UDim2.fromOffset(cell, 22), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5,
							})
							macLabel(content, device.name, 12, Enum.FontWeight.Medium, colors.soft, {
								Position = UDim2.fromOffset(x + 2, 111), Size = UDim2.fromOffset(cell - 4, 32), TextWrapped = true,
								TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5,
							})
						end
					end
				end
			end
			paint()
			return {refresh = paint}
		end

		-- ---- The glass ----
		local function dropGlass(widget)
			if widget.live then
				desktopWidgets.glasses[widget.live] = nil
				widget.live.destroy()
				widget.live = nil
			end
		end
		-- Sets a widget's glass and contents up for the background, place and
		-- appearance now (on the next frame, once it's laid out)
		local function restyle(widget)
			widget.generation = (widget.generation or 0) + 1
			local generation = widget.generation
			task.spawn(function()
				RunService.RenderStepped:Wait()
				if widget.generation ~= generation or not widget.frame.Parent or not alive or screenW <= 0 then
					return
				end
				local record = widget.record
				local size = sizeOf(record)
				local x, y = clampSpot(record.x, record.y, size)
				widget.frame.Position = UDim2.fromOffset(x, y)
				widget.frame.Size = UDim2.fromOffset(size.X, size.Y)
				local style = glassStyle()
				local opts = table.clone(if style == "frosted" then FROSTED_GLASS else CLEAR_GLASS)
				opts.cornerRadius = RADIUS * s
				if style == "frosted" then
					opts.tint = if appearance == "dark" then Color3.fromRGB(30, 30, 34) else Color3.fromRGB(246, 246, 248)
				end
				dropGlass(widget)
				local bright = false
				local ok, problem = true, nil
				if style == "clear" then
					ok, problem = pcall(function()
						local screen = gui.AbsoluteSize
						local x0, y0 = math.round(x * s), math.round(y * s)
						local w, h = math.max(2, math.round(size.X * s)), math.max(2, math.round(size.Y * s))
						local path = string.format("%s/glass_v%d_widget_%dx%d_%dx%d_%d_%d.png", MACOS_FOLDER, MAC_GLASS_VERSION, screen.X, screen.Y, w, h, x0, y0)
						if not isfile(path) then
							ensureMacFolder()
							writefile(path, renderMacGlassPng(x0, y0, w, h, macSamplerFor(screen.X, screen.Y), opts))
						end
						-- (the one for where it was is no use now)
						if widget.bakedFile and widget.bakedFile ~= path then
							pcall(delfile, widget.bakedFile)
						end
						widget.bakedFile = path
						widget.baked.Image = macCustomAsset(path)
						bright = backdropBrightness(x0, y0, w, h) > 0.6
					end)
				elseif style == "frosted" then
					ok, problem = pcall(function()
						widget.rim.Image = bakeMacGlassRim("widget", size.X * s, size.Y * s, opts)
						local live = createMacLiveGlass(widget.livePane, opts)
						live.enabled = true
						widget.live = live
						desktopWidgets.glasses[live] = true
					end)
					-- The live glass draws the bare sky, but near the top the sky is
					-- darkened by the shade under the menu bar: copy that part of it
					local keypoints = {}
					for i = 0, 10 do
						table.insert(keypoints, NumberSequenceKeypoint.new(i / 10, shadeAt(y + size.Y * i / 10)))
					end
					widget.shadeCopy.BackgroundColor3 = shade.BackgroundColor3
					widget.shadeGradient.Transparency = NumberSequence.new(keypoints)
				end
				if not ok then
					warn("[coolui] widget glass failed: " .. tostring(problem))
					style = "plain"
				end
				widget.style = style
				widget.baked.ImageTransparency = if style == "clear" then 0 else 1
				widget.livePane.ImageTransparency = if style == "frosted" then 0 else 1
				widget.rim.ImageTransparency = if style == "frosted" then 0 else 1
				widget.tint.BackgroundColor3 = opts.tint
				widget.tint.BackgroundTransparency = if style == "frosted" then 1 - opts.tintAlpha else 1
				widget.shadeCopy.BackgroundTransparency = if style == "frosted" then 0 else 1
				widget.frame.BackgroundTransparency = if style == "plain" then 0.3 else 1
				widget.outline.Transparency = if style == "plain" then 0.82 else 1
				widget.content:ClearAllChildren()
				local built, ui = pcall(CONTENT[record.kind], widget.content, record, inkFor(style, bright))
				widget.ui = if built then ui else nil
				if not built then
					warn("[coolui] widget failed: " .. tostring(ui))
				end
			end)
		end
		local function restyleAll()
			for _, widget in ipairs(widgets) do
				restyle(widget)
			end
		end

		-- ---- On the desktop ----
		local openGallery, removeWidget
		local function addBadge(widget)
			if widget.badge then
				return
			end
			local badge = macButton(widget.frame, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(24, 24),
				BackgroundColor3 = C.menu, BackgroundTransparency = 0, ZIndex = 9,
			})
			macCorner(badge, UDim.new(0.5, 0))
			macStroke(badge, C.line, 0.78, 1)
			macImage(badge, I.minus, 14, C.ink, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 10})
			badge.MouseButton1Click:Connect(function()
				removeWidget(widget)
			end)
			widget.badge = badge
		end
		local function build(record)
			local size = sizeOf(record)
			local frame = macButton(layer, {
				Name = "Widget", Position = UDim2.fromOffset(record.x, record.y), Size = UDim2.fromOffset(size.X, size.Y),
				BackgroundColor3 = Color3.fromRGB(24, 24, 28), BackgroundTransparency = 1, ZIndex = 3,
			})
			macCorner(frame, RADIUS)
			local widget = {record = record, frame = frame}
			widget.outline = macStroke(frame, Color3.new(1, 1, 1), 1, 1)
			widget.baked = macNew("ImageLabel", {Name = "Glass", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 1, Parent = frame})
			widget.livePane = macNew("ImageLabel", {Name = "LiveGlass", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 1, Parent = frame})
			macCorner(widget.livePane, RADIUS)
			widget.shadeCopy = macNew("Frame", {BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = frame})
			macCorner(widget.shadeCopy, RADIUS)
			widget.shadeGradient = macNew("UIGradient", {Rotation = 90, Parent = widget.shadeCopy})
			widget.tint = macNew("Frame", {BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = frame})
			macCorner(widget.tint, RADIUS)
			widget.rim = macNew("ImageLabel", {Name = "Rim", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 3, Parent = frame})
			widget.content = macNew("Frame", {Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = frame})
			frame.MouseButton1Down:Connect(function()
				if not underWindow() then
					drag = {widget = widget, start = UserInputService:GetMouseLocation(), origin = Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset), moved = false}
				end
			end)
			frame.MouseButton2Click:Connect(function()
				if underWindow() then
					return
				end
				local function resizeTo(name)
					record.size = name
					saveMacSettings()
					restyle(widget)
				end
				showContextMenu({
					{"Small", if record.size ~= "small" then function()
						resizeTo("small")
					end else nil},
					{"Medium", if record.size ~= "medium" then function()
						resizeTo("medium")
					end else nil},
					"-",
					{"Edit Widgets…", function()
						openGallery()
					end},
					"-",
					{"Remove Widget", function()
						removeWidget(widget)
					end},
				})
			end)
			table.insert(widgets, widget)
			return widget
		end
		function removeWidget(widget)
			local list = records()
			local at = table.find(list, widget.record)
			if at then
				table.remove(list, at)
			end
			saveMacSettings()
			at = table.find(widgets, widget)
			if at then
				table.remove(widgets, at)
			end
			widget.generation = (widget.generation or 0) + 1
			dropGlass(widget)
			if widget.bakedFile then
				pcall(delfile, widget.bakedFile)
			end
			local scale = macNew("UIScale", {Parent = widget.frame})
			tween(scale, 0.18, {Scale = 0.6}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(0.18, function()
				widget.frame:Destroy()
			end)
		end
		-- The first free spot for a new widget, packed from the top left
		local function freeSpot(size)
			local xs, ys = {20}, {topLimit() + 14}
			for _, other in ipairs(widgets) do
				local o = sizeOf(other.record)
				table.insert(xs, other.record.x + o.X + GAP)
				table.insert(ys, other.record.y + o.Y + GAP)
			end
			table.sort(xs)
			table.sort(ys)
			for _, y in ipairs(ys) do
				for _, x in ipairs(xs) do
					local fits = x + size.X <= screenW - 110 and y + size.Y <= dockTop() - 6
					for _, other in ipairs(widgets) do
						local o = sizeOf(other.record)
						if fits and x < other.record.x + o.X + GAP and other.record.x < x + size.X + GAP
							and y < other.record.y + o.Y + GAP and other.record.y < y + size.Y + GAP then
							fits = false
						end
					end
					if fits then
						return x, y
					end
				end
			end
			return clampSpot(20, topLimit() + 14, size)
		end
		local function addWidget(kind, sizeName)
			local x, y = freeSpot(SIZES[sizeName])
			local record = {kind = kind, size = sizeName, x = x, y = y}
			table.insert(records(), record)
			saveMacSettings()
			local widget = build(record)
			restyle(widget)
			if gallery then
				addBadge(widget)
			end
			local scale = macNew("UIScale", {Scale = 0.8, Parent = widget.frame})
			tween(scale, 0.35, {Scale = 1}, Enum.EasingStyle.Back)
			task.delay(0.4, function()
				scale:Destroy()
				-- (live glass is measured from its size on screen, so again at full size)
				if widget.style == "frosted" then
					restyle(widget)
				end
			end)
		end

		-- Dragging (a click without moving opens what it's about)
		connect(UserInputService.InputChanged, function(input)
			if not drag or input.UserInputType ~= Enum.UserInputType.MouseMovement then
				return
			end
			local delta = (UserInputService:GetMouseLocation() - drag.start) / s
			if not drag.moved and delta.Magnitude < 4 then
				return
			end
			drag.moved = true
			local x, y = clampSpot(drag.origin.X + delta.X, drag.origin.Y + delta.Y, sizeOf(drag.widget.record))
			drag.widget.frame.Position = UDim2.fromOffset(x, y)
			drag.widget.frame.ZIndex = 5
		end)
		connect(UserInputService.InputEnded, function(input)
			if not drag or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			local current = drag
			drag = nil
			local widget = current.widget
			widget.frame.ZIndex = 3
			if not current.moved then
				if widget.record.kind == "batteries" and not gallery then
					openApp("settings", {pane = "Battery"})
				end
				return
			end
			local p = widget.frame.Position
			widget.record.x, widget.record.y = p.X.Offset, p.Y.Offset
			saveMacSettings()
			restyle(widget)
		end)

		-- ---- Edit Widgets: the gallery ----
		local function closeGallery()
			if not gallery then
				return
			end
			local open = gallery
			gallery = nil
			for _, widget in ipairs(widgets) do
				if widget.badge then
					widget.badge:Destroy()
					widget.badge = nil
				end
			end
			tween(open.panel, 0.25, {Position = UDim2.new(0.5, 0, 0, D.height + open.panel.Size.Y.Offset)}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(0.25, function()
				open.panel:Destroy()
			end)
		end
		function openGallery()
			if gallery or not alive then
				return
			end
			local SCALE = 0.55
			local cards = {{"clock", "small"}, {"clock", "medium"}, {"batteries", "small"}, {"batteries", "medium"}}
			local width = 40 + 14 * (#cards - 1)
			for _, card in ipairs(cards) do
				width += SIZES[card[2]].X * SCALE
			end
			local cardHeight = SIZES.small.Y * SCALE
			local height = 66 + cardHeight + 34
			local panel = macNew("Frame", {
				AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, D.height + height), Size = UDim2.fromOffset(width, height),
				BackgroundColor3 = C.menu, BackgroundTransparency = 0.03, ZIndex = 20, Parent = overlay,
			})
			macCorner(panel, 20)
			macStroke(panel, C.line, 0.86, 1)
			macLabel(panel, "Widgets", 17, Enum.FontWeight.Bold, C.ink, {Position = UDim2.fromOffset(20, 14), Size = UDim2.fromOffset(200, 22), ZIndex = 21})
			macLabel(panel, "Click one to add it to the desktop. Drag widgets to move them; − removes one.", 12, Enum.FontWeight.Regular, C.inkSoft, {
				Position = UDim2.fromOffset(20, 38), Size = UDim2.new(1, -130, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 21,
			})
			local done = macButton(panel, {
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 18), Size = UDim2.fromOffset(72, 28),
				BackgroundColor3 = C.accent, BackgroundTransparency = 0, ZIndex = 21,
			})
			macCorner(done, 8)
			macLabel(done, "Done", 13, Enum.FontWeight.SemiBold, white, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22})
			done.MouseButton1Click:Connect(closeGallery)
			gallery = {panel = panel, previews = {}}
			local x = 20
			for _, card in ipairs(cards) do
				local kind, sizeName = card[1], card[2]
				local size = SIZES[sizeName]
				local button = macButton(panel, {
					Position = UDim2.fromOffset(x, 66), Size = UDim2.fromOffset(size.X * SCALE, size.Y * SCALE),
					BackgroundColor3 = Color3.fromRGB(36, 36, 42), BackgroundTransparency = 0, ZIndex = 21,
				})
				macCorner(button, RADIUS * SCALE)
				local inner = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(size.X, size.Y), ZIndex = 21, Parent = button})
				macNew("UIScale", {Scale = SCALE, Parent = inner})
				-- (its own frame: Batteries clears what it's drawn in to repaint)
				local preview = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 21, Parent = inner})
				local ok, ui = pcall(CONTENT[kind], preview, {kind = kind, size = sizeName}, inkFor("plain", false))
				if ok then
					table.insert(gallery.previews, ui)
				end
				macLabel(panel, (if kind == "clock" then "Clock" else "Batteries") .. " · " .. (if sizeName == "small" then "Small" else "Medium"), 12, Enum.FontWeight.Medium, C.ink, {
					Position = UDim2.fromOffset(x, 66 + size.Y * SCALE + 7), Size = UDim2.fromOffset(size.X * SCALE, 16),
					TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21,
				})
				button.MouseEnter:Connect(function()
					button.BackgroundColor3 = Color3.fromRGB(54, 54, 62)
				end)
				button.MouseLeave:Connect(function()
					button.BackgroundColor3 = Color3.fromRGB(36, 36, 42)
				end)
				button.MouseButton1Click:Connect(function()
					addWidget(kind, sizeName)
				end)
				x += size.X * SCALE + 14
			end
			for _, widget in ipairs(widgets) do
				addBadge(widget)
			end
			tween(panel, 0.4, {Position = UDim2.new(0.5, 0, 0, dockTop() - 12)})
		end
		connect(UserInputService.InputBegan, function(input)
			if gallery and input.KeyCode == Enum.KeyCode.Escape then
				closeGallery()
			end
		end)

		-- The clocks' hands move every frame; Batteries follows the PC helper
		connect(RunService.RenderStepped, function()
			if not root.Visible then
				return
			end
			for _, widget in ipairs(widgets) do
				if widget.ui and widget.ui.tick then
					widget.ui.tick()
				end
			end
			if gallery then
				for _, ui in ipairs(gallery.previews) do
					if ui.tick then
						ui.tick()
					end
				end
			end
		end)
		local stopDevices = macHelper.onChange(function()
			for _, widget in ipairs(widgets) do
				if widget.ui and widget.ui.refresh then
					widget.ui.refresh()
				end
			end
			if gallery then
				for _, ui in ipairs(gallery.previews) do
					if ui.refresh then
						ui.refresh()
					end
				end
			end
		end)
		local stopBackdrop = session.onBackground(restyleAll)
		table.insert(layoutCallbacks, restyleAll)
		desktopWidgets.edit = openGallery
		desktopWidgets.closeGallery = closeGallery
		desktopWidgets.isEditing = function()
			return gallery ~= nil
		end
		desktopWidgets.add = addWidget
		desktopWidgets.remove = removeWidget
		desktopWidgets.list = function()
			return widgets
		end
		desktopWidgets.restyle = restyleAll
		function desktopWidgets.destroy()
			stopDevices()
			stopBackdrop()
			for _, widget in ipairs(widgets) do
				dropGlass(widget)
			end
		end
		for _, record in ipairs(records()) do
			if type(record) == "table" and CONTENT[record.kind] and tonumber(record.x) and tonumber(record.y) then
				build(record)
			end
		end
	end

	-- ---------- Notifications ----------
	-- A banner in the top right, like macOS's: an app's icon, a title and a
	-- line of text. It slides in, stays 5 seconds, and clicking it runs
	-- `spec.onClick`. Banners stack downward.
	local banners = {}
	function notify(spec)
		if not alive then
			return
		end
		-- (spec.sound: another sound than the boop, or false for none)
		if spec.sound ~= false then
			macSounds.play(spec.sound or macSounds.notify, 0.6)
		end
		local app = nil
		for _, candidate in ipairs(MAC_APPS) do
			if candidate.id == spec.app then
				app = candidate
			end
		end
		local holder = macButton(overlay, {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 380, 0, 0), Size = UDim2.fromOffset(344, 66),
			BackgroundTransparency = 0.04, BackgroundColor3 = C.menu, ZIndex = 24,
		})
		macCorner(holder, 18)
		macStroke(holder, C.line, 0.88, 1)
		if app then
			macAppTile(holder, app, 38).Position = UDim2.fromOffset(12, 14)
		end
		macLabel(holder, spec.title or "", 13, Enum.FontWeight.SemiBold, C.ink, {
			Position = UDim2.fromOffset(60, 13), Size = UDim2.new(1, -72, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 25,
		})
		macLabel(holder, spec.text or "", 13, Enum.FontWeight.Regular, C.ink, {
			Position = UDim2.fromOffset(60, 33), Size = UDim2.new(1, -72, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd,
			TextTransparency = 0.15, ZIndex = 25,
		})
		local entry = {holder = holder}
		table.insert(banners, entry)
		local function place(animate)
			for i, banner in ipairs(banners) do
				local target = UDim2.new(1, -12, 0, D.menuHeight + 10 + (i - 1) * 74)
				if animate or banner ~= entry then
					tween(banner.holder, 0.35, {Position = target})
				end
			end
		end
		holder.Position = UDim2.new(1, 380, 0, D.menuHeight + 10 + (#banners - 1) * 74)
		place(true)
		local function dismiss()
			local i = table.find(banners, entry)
			if not i then
				return
			end
			table.remove(banners, i)
			local out = tween(holder, 0.3, {Position = UDim2.new(1, 380, 0, holder.Position.Y.Offset)}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			out.Completed:Once(function()
				holder:Destroy()
			end)
			place(false)
		end
		holder.MouseButton1Click:Connect(function()
			dismiss()
			if spec.onClick then
				task.spawn(spec.onClick)
			end
		end)
		task.delay(spec.duration or 5, dismiss)
	end

	-- After a start or Restart that brought new music from GitHub: a banner
	-- that opens Music
	function desktop.announceMusic(text)
		notify({app = "music", title = "Music", text = text, duration = 7, onClick = function()
			openApp("music")
		end})
	end

	-- ---------- Timer ----------
	-- A countdown timer, with a ring that empties as it runs, and a
	-- stopwatch, like the Clock app's. When the timer's done it chimes and a
	-- banner says so (even with the window minimized).
	appBuilders.timer = function(args)
		openWindow({
			app = "timer", title = "Timer", width = 400, height = 520, minWidth = 360, minHeight = 480, dark = true, fixedSize = true,
			background = Color3.fromRGB(28, 28, 30),
			build = function(win)
				local content = win.content
				local ORANGE = Color3.fromRGB(255, 159, 10)
				local GREEN = Color3.fromRGB(48, 209, 88)
				local RED = Color3.fromRGB(255, 69, 58)
				local GREY = Color3.fromRGB(152, 152, 158)
				local TRACK = Color3.fromRGB(58, 58, 62)
				local mono = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Light)

				-- Timer | Stopwatch
				local switcher = macNew("Frame", {
					BackgroundColor3 = Color3.fromRGB(46, 46, 50), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(220, 30), Parent = content,
				})
				macCorner(switcher, 9)
				local pages, switchButtons = {}, {}
				local function showPage(name)
					for key, page in pairs(pages) do
						page.Visible = key == name
						switchButtons[key].BackgroundTransparency = if key == name then 0 else 1
					end
					win.setTitle(if name == "timer" then "Timer" else "Stopwatch")
				end
				for i, name in ipairs({"timer", "stopwatch"}) do
					local button = macButton(switcher, {
						Position = UDim2.new((i - 1) / 2, 2, 0, 2), Size = UDim2.new(0.5, -4, 1, -4),
						BackgroundTransparency = 1, BackgroundColor3 = Color3.fromRGB(100, 100, 106),
					})
					macCorner(button, 7)
					macLabel(button, if name == "timer" then "Timer" else "Stopwatch", 13, Enum.FontWeight.Medium, white, {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
					})
					switchButtons[name] = button
					pages[name] = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 1, -44), Parent = content})
					button.MouseButton1Click:Connect(function()
						showPage(name)
					end)
				end

				-- A round button with its word in the middle (tinted, like the Clock app's)
				local function roundButton(parent, text, color, x)
					local button = macButton(parent, {
						AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x, 1, -64), Size = UDim2.fromOffset(78, 78),
						BackgroundTransparency = 0.72, BackgroundColor3 = color,
					})
					macCorner(button, UDim.new(1, 0))
					local label = macLabel(button, text, 15, Enum.FontWeight.Medium, color, {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
					})
					local api = {button = button}
					function api.set(newText, newColor)
						label.Text = newText
						label.TextColor3 = newColor
						button.BackgroundColor3 = newColor
					end
					return api
				end
				local function clockText(seconds, tenths)
					seconds = math.max(0, seconds)
					local whole = math.floor(seconds)
					local h, m, s = whole // 3600, whole // 60 % 60, whole % 60
					local text = if h > 0 then string.format("%d:%02d:%02d", h, m, s) else string.format("%02d:%02d", m, s)
					if tenths then
						text ..= string.format(".%02d", math.floor((seconds - whole) * 100))
					end
					return text
				end

				-- ---- Timer ----
				local timerPage = pages.timer
				-- Setting it: hours, minutes and seconds you can type into, and presets
				local setter = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 220), Parent = timerPage})
				local fields = {}
				for i, part in ipairs({{"h", "hours", 0}, {"m", "min", 5}, {"s", "sec", 0}}) do
					local x = (i - 2) * 104
					local field = macNew("TextBox", {
						BackgroundColor3 = Color3.fromRGB(44, 44, 48), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0),
						Position = UDim2.new(0.5, x, 0, 20), Size = UDim2.fromOffset(88, 70), ClearTextOnFocus = true,
						Text = string.format("%02d", part[3]), TextColor3 = white, FontFace = mono, TextSize = 40,
						TextXAlignment = Enum.TextXAlignment.Center, Parent = setter,
					})
					macCorner(field, 12)
					macLabel(setter, part[2], 12, Enum.FontWeight.Medium, GREY, {
						AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, x, 0, 96), Size = UDim2.fromOffset(88, 16),
						TextXAlignment = Enum.TextXAlignment.Center,
					})
					field.FocusLost:Connect(function()
						local n = math.clamp(tonumber(field.Text:match("%d+") or "0") or 0, 0, if part[1] == "h" then 23 else 59)
						field.Text = string.format("%02d", n)
					end)
					fields[part[1]] = field
				end
				local presets = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 140), Size = UDim2.new(1, 0, 0, 34), Parent = setter})
				macNew("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = presets,
				})
				for i, minutes in ipairs({1, 3, 5, 10, 15, 30}) do
					local chip = macButton(presets, {
						Size = UDim2.fromOffset(46, 30), BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(44, 44, 48), LayoutOrder = i,
					})
					macCorner(chip, UDim.new(1, 0))
					macLabel(chip, minutes .. "m", 13, Enum.FontWeight.Medium, white, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})
					chip.MouseButton1Click:Connect(function()
						fields.h.Text, fields.m.Text, fields.s.Text = "00", string.format("%02d", minutes), "00"
					end)
				end

				-- Running: a ring of short bars that empties clockwise, and the time left
				local runner = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 280), Visible = false, Parent = timerPage})
				local RING_RADIUS, RING_BARS = 116, 96
				local ring = macNew("Frame", {
					BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 132),
					Size = UDim2.fromOffset(2 * RING_RADIUS, 2 * RING_RADIUS), Parent = runner,
				})
				local bars = {}
				local barLength = 2 * math.pi * RING_RADIUS / RING_BARS * 1.25
				for i = 1, RING_BARS do
					local angle = (i - 0.5) / RING_BARS * math.pi * 2
					local bar = macNew("Frame", {
						BackgroundColor3 = ORANGE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.new(0.5, math.sin(angle) * RING_RADIUS, 0.5, -math.cos(angle) * RING_RADIUS),
						Size = UDim2.fromOffset(barLength, 7), Rotation = math.deg(angle), Parent = ring,
					})
					bars[i] = bar
				end
				local remainingLabel = macLabel(ring, "", 46, Enum.FontWeight.Light, white, {
					FontFace = mono, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(220, 56),
					TextXAlignment = Enum.TextXAlignment.Center,
				})
				local endsLabel = macLabel(ring, "", 13, Enum.FontWeight.Medium, GREY, {
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.fromOffset(200, 18),
					TextXAlignment = Enum.TextXAlignment.Center,
				})

				local cancel = roundButton(timerPage, "Cancel", GREY, -110)
				local startPause = roundButton(timerPage, "Start", GREEN, 110)
				-- total: the length set; endsAt (os.clock) while running; left while paused
				local timer = {state = "idle", total = 0, left = 0, endsAt = 0}
				local function paintTimer()
					local idle = timer.state == "idle"
					setter.Visible = idle
					runner.Visible = not idle
					cancel.button.BackgroundTransparency = if idle then 0.88 else 0.72
					if timer.state == "running" then
						startPause.set("Pause", ORANGE)
					elseif timer.state == "paused" then
						startPause.set("Resume", GREEN)
					else
						startPause.set("Start", GREEN)
					end
				end
				local function timeLeft()
					return if timer.state == "running" then timer.endsAt - os.clock() elseif timer.state == "paused" then timer.left else timer.total
				end
				local function startTimer(seconds)
					if seconds <= 0 then
						return
					end
					timer.total, timer.state, timer.endsAt = seconds, "running", os.clock() + seconds
					endsLabel.Text = "Ends at " .. DateTime.fromUnixTimestamp(os.time() + math.floor(seconds)):FormatLocalTime("h:mm A", "en-us")
					paintTimer()
				end
				local function finished()
					timer.state = "idle"
					paintTimer()
					task.spawn(function()
						for _ = 1, 3 do
							macSounds.play(macSounds.login, 0.8)
							task.wait(1.1)
						end
					end)
					notify({app = "timer", title = "Timer", text = "Your " .. clockText(timer.total) .. " timer is done.", onClick = function()
						if not win.closed then
							if win.minimized then
								win.restore()
							else
								focusWindow(win)
							end
						end
					end})
				end
				startPause.button.MouseButton1Click:Connect(function()
					if timer.state == "idle" then
						local seconds = (tonumber(fields.h.Text) or 0) * 3600 + (tonumber(fields.m.Text) or 0) * 60 + (tonumber(fields.s.Text) or 0)
						startTimer(seconds)
					elseif timer.state == "running" then
						timer.left, timer.state = timer.endsAt - os.clock(), "paused"
						endsLabel.Text = "Paused"
						paintTimer()
					else
						startTimer(timer.left)
						timer.total = math.max(timer.total, timer.left)
					end
				end)
				cancel.button.MouseButton1Click:Connect(function()
					if timer.state ~= "idle" then
						timer.state = "idle"
						paintTimer()
					end
				end)

				-- ---- Stopwatch ----
				local watchPage = pages.stopwatch
				local watchLabel = macLabel(watchPage, "00:00.00", 54, Enum.FontWeight.Light, white, {
					FontFace = mono, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 40), Size = UDim2.fromOffset(340, 70),
					TextXAlignment = Enum.TextXAlignment.Center,
				})
				local laps = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(28, 128), Size = UDim2.new(1, -56, 1, -244),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4,
					ScrollBarImageColor3 = GREY, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = watchPage,
				})
				macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = laps})
				local lapButton = roundButton(watchPage, "Lap", GREY, -110)
				local runButton = roundButton(watchPage, "Start", GREEN, 110)
				local watch = {running = false, base = 0, started = 0, laps = {}, lastLap = 0}
				local function elapsed()
					return watch.base + (if watch.running then os.clock() - watch.started else 0)
				end
				local function paintWatch()
					runButton.set(if watch.running then "Stop" else "Start", if watch.running then RED else GREEN)
					lapButton.set(if watch.running or elapsed() == 0 then "Lap" else "Reset", GREY)
				end
				runButton.button.MouseButton1Click:Connect(function()
					if watch.running then
						watch.base, watch.running = elapsed(), false
					else
						watch.started, watch.running = os.clock(), true
					end
					paintWatch()
				end)
				lapButton.button.MouseButton1Click:Connect(function()
					if watch.running then
						local now = elapsed()
						local number = #watch.laps + 1
						table.insert(watch.laps, now - watch.lastLap)
						local row = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 34), LayoutOrder = -number, Parent = laps})
						macLabel(row, "Lap " .. number, 14, Enum.FontWeight.Regular, white, {Size = UDim2.fromScale(0.5, 1)})
						macLabel(row, clockText(now - watch.lastLap, true), 14, Enum.FontWeight.Regular, white, {
							FontFace = mono, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.5, 1),
							TextXAlignment = Enum.TextXAlignment.Right,
						})
						macNew("Frame", {
							BackgroundColor3 = white, BackgroundTransparency = 0.88, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1),
							Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 1), Parent = row,
						})
						watch.lastLap = now
					else
						watch.base, watch.lastLap = 0, 0
						table.clear(watch.laps)
						for _, child in ipairs(laps:GetChildren()) do
							if child:IsA("Frame") then
								child:Destroy()
							end
						end
					end
					paintWatch()
				end)

				-- Every frame: the ring, the time left, the stopwatch
				table.insert(win.cleanup, RunService.Heartbeat:Connect(function()
					if timer.state ~= "idle" then
						local left = timeLeft()
						if timer.state == "running" and left <= 0 then
							finished()
							return
						end
						remainingLabel.Text = clockText(math.ceil(left))
						local fraction = math.clamp(left / timer.total, 0, 1)
						for i, bar in ipairs(bars) do
							bar.BackgroundColor3 = if (i - 0.5) / RING_BARS <= fraction then ORANGE else TRACK
						end
					end
					if watch.running then
						watchLabel.Text = clockText(elapsed(), true)
					end
				end))

				function win.handle(request)
					if request and tonumber(request.seconds) then
						showPage("timer")
						startTimer(tonumber(request.seconds))
					end
				end
				paintTimer()
				paintWatch()
				showPage("timer")
				win.handle(args)
			end,
		})
	end

	-- ---------- Chat ----------
	-- The game's chat in a window: the server, Roblox's Global chat
	-- (everyone playing this game, in any server), team chat and private
	-- whispers. It all goes through Roblox's own chat (TextChatService, or the
	-- old chat system in games that still use it), so Roblox's filter and
	-- rules apply as usual, and Roblox's chat window is left as the game set
	-- it. "/w name message" (a username or a display name) whispers. Messages
	-- are collected from the moment the desktop starts, so opening Chat shows
	-- what's been said.
	local chatStore = nil
	local openChat -- (the Chat window's "show this channel")
	local function getChatStore()
		if chatStore then
			return chatStore
		end
		local TextChatService = game:GetService("TextChatService")
		local legacy = TextChatService.ChatVersion == Enum.ChatVersion.LegacyChatService
		local store = {channels = {}, order = {}, listeners = {}, legacy = legacy, muted = {}}
		-- Whether the game has switched off typing in its chat (it can still be read)
		function store.typingOff()
			local config = if legacy then nil else TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
			return config ~= nil and not config.Enabled
		end
		chatStore = store
		local function changed(channel, message)
			for _, fn in ipairs(table.clone(store.listeners)) do
				task.spawn(fn, channel, message)
			end
		end
		local function stripTags(text)
			return (tostring(text or ""):gsub("<[^>]->", ""))
		end
		-- One channel's entry: {key, name, kind ("server"/"team"/"whisper"/
		-- "other"), textChannel?, partner?, messages, unread, lastActivity}
		local function channelFor(key, make)
			local channel = store.channels[key]
			if not channel and make then
				channel = make()
				channel.key, channel.messages, channel.unread, channel.lastActivity = key, {}, 0, 0
				store.channels[key] = channel
				table.insert(store.order, channel)
				changed(channel, nil)
			end
			return channel
		end
		local function partnerOf(textChannel)
			for _, source in ipairs(textChannel:GetChildren()) do
				if source:IsA("TextSource") and source.UserId ~= player.UserId then
					return Players:GetPlayerByUserId(source.UserId), source.UserId
				end
			end
			return nil, nil
		end
		local function describe(textChannel)
			local name = textChannel.Name
			if name == "RBXGeneral" then
				return {name = "Server", kind = "server", textChannel = textChannel}
			elseif name:match("^RBXTeam") then
				return {name = "Team", kind = "team", textChannel = textChannel}
			elseif name:match("^RBXWhisper") then
				local partner, userId = partnerOf(textChannel)
				return {name = if partner then partner.DisplayName else "Whisper", kind = "whisper", textChannel = textChannel, partner = partner, partnerId = userId}
			end
			return {name = (name:gsub("^RBX", "")), kind = "other", textChannel = textChannel}
		end
		store.server = nil
		-- A message into a channel (`entry`: {id, text, from (Player or nil),
		-- fromName, mine, system, time, pending})
		function store.add(channel, entry)
			if entry.id then
				for _, existing in ipairs(channel.messages) do
					if existing.id == entry.id then
						existing.text, existing.pending = entry.text, entry.pending
						changed(channel, existing)
						return existing
					end
				end
			end
			table.insert(channel.messages, entry)
			if #channel.messages > 200 then
				table.remove(channel.messages, 1)
			end
			channel.lastActivity = os.clock()
			if not entry.mine and not entry.system and store.viewing ~= channel then
				channel.unread += 1
			end
			changed(channel, entry)
			return entry
		end
		-- System notes go to whichever channel is open (or the server)
		function store.note(text)
			local channel = store.viewing or store.server
			if channel then
				store.add(channel, {text = text, system = true, time = DateTime.now()})
			end
		end

		if legacy then
			-- The old chat: events in ReplicatedStorage
			local events = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
			store.server = channelFor("All", function()
				return {name = "Server", kind = "server"}
			end)
			if events then
				local filtered = events:FindFirstChild("OnMessageDoneFiltering")
				if filtered then
					connect(filtered.OnClientEvent, function(data)
						if type(data) ~= "table" then
							return
						end
						local channelName = tostring(data.OriginalChannel or "All")
						local channel = store.server
						if channelName ~= "All" then
							channel = channelFor(channelName, function()
								local whisper = channelName:match("^To ") ~= nil
								return {name = if whisper then channelName:gsub("^To ", "") else channelName, kind = if whisper then "whisper" else "other"}
							end)
						end
						local from = Players:FindFirstChild(tostring(data.FromSpeaker or ""))
						store.add(channel, {
							text = tostring(data.Message or ""), from = from, fromName = if from then from.DisplayName else tostring(data.FromSpeaker or ""),
							mine = from == player, time = DateTime.now(),
						})
					end)
				end
				local system = events:FindFirstChild("OnNewSystemMessage")
				if system then
					connect(system.OnClientEvent, function(data)
						if type(data) == "table" and data.Message then
							store.note(tostring(data.Message))
						end
					end)
				end
			end
			function store.send(channel, text)
				local request = events and events:FindFirstChild("SayMessageRequest")
				if not request then
					return false, "This game's chat can't be reached."
				end
				request:FireServer(text, if channel.kind == "other" then channel.key else "All")
				return true
			end
		else
			local folder = TextChatService:WaitForChild("TextChannels", 10)
			local function register(textChannel)
				if not textChannel:IsA("TextChannel") or textChannel.Name == "RBXSystem" then
					return
				end
				local channel = channelFor(textChannel, function()
					return describe(textChannel)
				end)
				if textChannel.Name == "RBXGeneral" then
					store.server = channel
				end
				-- A whisper's other person may arrive a moment later
				if channel.kind == "whisper" then
					connect(textChannel.ChildAdded, function()
						local fresh = describe(textChannel)
						channel.name, channel.partner, channel.partnerId = fresh.name, fresh.partner, fresh.partnerId
						changed(channel, nil)
					end)
				end
			end
			store.register = register
			if folder then
				for _, textChannel in ipairs(folder:GetChildren()) do
					register(textChannel)
				end
				connect(folder.ChildAdded, register)
				connect(folder.ChildRemoved, function(textChannel)
					local channel = store.channels[textChannel]
					if channel then
						store.channels[textChannel] = nil
						local i = table.find(store.order, channel)
						if i then
							table.remove(store.order, i)
						end
						changed(channel, nil)
					end
				end)
			end
			connect(TextChatService.MessageReceived, function(message)
				local textChannel = message.TextChannel
				if not textChannel then
					return
				end
				local source = message.TextSource
				if textChannel.Name == "RBXSystem" or not source then
					local text = stripTags(message.Text)
					if text ~= "" then
						store.note(text)
					end
					return
				end
				register(textChannel)
				local channel = store.channels[textChannel]
				if not channel or store.muted[source.UserId] then
					return
				end
				local from = Players:GetPlayerByUserId(source.UserId)
				local entry = store.add(channel, {
					id = message.MessageId, text = message.Text, from = from,
					fromName = if from then from.DisplayName else stripTags(message.PrefixText):gsub(":%s*$", ""),
					mine = source.UserId == player.UserId, time = message.Timestamp or DateTime.now(),
				})
				-- A whisper while Chat isn't in front gets a banner
				if channel.kind == "whisper" and not entry.mine and store.viewing ~= channel then
					notify({app = "chat", title = (if from then from.DisplayName else "Whisper") .. " (whisper)", text = stripTags(message.Text), onClick = function()
						openApp("chat")
						if openChat then
							openChat(channel)
						end
					end})
				end
			end)
			-- Roblox's Global chat, when Roblox has it on for this game and
			-- account. It isn't a TextChannel: it has its own messages and
			-- sending, which is what Roblox's own Global tab uses.
			local function addGlobal()
				if not store.global then
					store.global = channelFor("RBXGlobal", function()
						return {name = "Global", kind = "global"}
					end)
				end
			end
			local hasGlobal = false
			pcall(function()
				hasGlobal = TextChatService:HasAllocatedUniverseChatContext("global")
			end)
			if hasGlobal then
				addGlobal()
			end
			pcall(function()
				connect(TextChatService.UniverseChatChannelAllocated, function(context)
					if context == "global" then
						addGlobal()
					end
				end)
				connect(TextChatService.UniverseChatMessageReceived, function(message)
					addGlobal()
					local userId = message.TextSource and message.TextSource.UserId
					if userId and store.muted[userId] then
						return
					end
					-- (usually someone in another server, so the name comes from the message)
					local from = userId and Players:GetPlayerByUserId(userId)
					store.add(store.global, {
						id = message.MessageId, text = message.Text, from = from,
						fromName = if from then from.DisplayName else (stripTags(message.PrefixText):gsub(":%s*$", "")),
						mine = userId == player.UserId, time = message.Timestamp or DateTime.now(),
					})
				end)
			end)

			function store.send(channel, text)
				local ok, result
				if channel.kind == "global" then
					ok, result = pcall(TextChatService.SendUniverseChatMessageAsync, TextChatService, text, "")
				else
					local textChannel = channel.textChannel
					if not textChannel then
						return false, "That channel has gone."
					end
					ok, result = pcall(textChannel.SendAsync, textChannel, text)
				end
				if not ok then
					return false, tostring(result)
				end
				-- Shown straight away; Roblox's copy replaces it when it arrives. If
				-- it never does (some games turn chat off), it's marked undelivered.
				if typeof(result) == "Instance" and result:IsA("TextChatMessage") and result.MessageId ~= "" then
					local entry = store.add(channel, {id = result.MessageId, text = result.Text, from = player, fromName = player.DisplayName, mine = true, pending = true, time = DateTime.now()})
					task.delay(8, function()
						if entry.pending then
							entry.pending, entry.failed = false, true
							changed(channel, entry)
							if not store.warnedUndelivered then
								store.warnedUndelivered = true
								store.note("Your message wasn't delivered. " .. (if store.typingOff() then "This game has turned off typing in chat." else "The game may be blocking chat right now."))
							end
						end
					end)
				end
				return true
			end
		end

		-- Someone in this server by username or display name ("@" optional):
		-- an exact match first, then the start of a name. nil and a reason if not.
		function store.findPlayer(text)
			local wanted = tostring(text or ""):gsub("^@", ""):lower()
			if wanted == "" then
				return nil, "Who to? Try /w name message."
			end
			for _, candidate in ipairs(Players:GetPlayers()) do
				if candidate.Name:lower() == wanted then
					return candidate
				end
			end
			for _, candidate in ipairs(Players:GetPlayers()) do
				if candidate.DisplayName:lower() == wanted then
					return candidate
				end
			end
			local found = nil
			for _, candidate in ipairs(Players:GetPlayers()) do
				if candidate.Name:lower():sub(1, #wanted) == wanted or candidate.DisplayName:lower():sub(1, #wanted) == wanted then
					if found and found ~= candidate then
						return nil, "More than one person matches “" .. text .. "”. Type more of the name."
					end
					found = candidate
				end
			end
			return found, if found then nil else "No one called “" .. text .. "” is in this server."
		end
		function store.whisperWith(target)
			for _, channel in ipairs(store.order) do
				if channel.kind == "whisper" and (channel.partner == target or channel.partnerId == target.UserId or channel.key == "To " .. target.Name) then
					return channel
				end
			end
			return nil
		end
		-- Opens (or finds) a whisper with `target`; yields. Returns the channel or nil and why.
		function store.startWhisper(target)
			if target == player then
				return nil, "You can't whisper to yourself."
			end
			local existing = store.whisperWith(target)
			if existing then
				return existing
			end
			if legacy then
				-- The old chat whispers by sending "/w name" through the server
				return channelFor("To " .. target.Name, function()
					return {name = target.DisplayName, kind = "whisper", partner = target, partnerId = target.UserId}
				end)
			end
			-- Roblox's own chat opens a whisper by asking the server through this
			-- RemoteFunction, which hands back the private channel. (Sending
			-- "/w name" as a message would just post it for everyone to see.)
			local remote = nil
			pcall(function()
				remote = game:GetService("RobloxReplicatedStorage").ExperienceChat.WhisperChat
			end)
			if not remote or not remote:IsA("RemoteFunction") then
				return nil, "This game's chat doesn't have whispers."
			end
			local ok, textChannel = pcall(remote.InvokeServer, remote, tostring(target.UserId))
			if not ok or typeof(textChannel) ~= "Instance" or not textChannel:IsA("TextChannel") then
				return nil, "Roblox wouldn't open a whisper with " .. target.DisplayName .. ". Their chat settings may not allow it."
			end
			if store.register then
				store.register(textChannel)
			end
			return store.channels[textChannel] or store.whisperWith(target)
		end
		return store
	end
	-- Start listening as soon as the desktop is up
	task.spawn(function()
		pcall(getChatStore)
	end)

	appBuilders.chat = function(args)
		local store = getChatStore()
		openWindow({
			app = "chat", title = "Server", width = 760, height = 520, minWidth = 560, minHeight = 380,
			sidebarWidth = 220, titleLeft = 220 + 32, background = C.window,
			build = function(win)
				local content, sidebar = win.content, win.sidebar
				local viewing = nil
				local rows = {}

				-- ---- The list of channels ----
				local list = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(6, 48), Size = UDim2.new(1, -12, 1, -54),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4,
					ScrollBarImageColor3 = C.line, ScrollBarImageTransparency = 0.6, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = sidebar,
				})
				macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2), Parent = list})
				-- New whisper: a list of the people here
				local newButton = macButton(sidebar, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 12), Size = UDim2.fromOffset(28, 28),
					BackgroundTransparency = 1, BackgroundColor3 = C.line,
				})
				macCorner(newButton, 8)
				macImage(newButton, I.plus, 18, C.ink, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5)})
				newButton.MouseEnter:Connect(function()
					newButton.BackgroundTransparency = 0.92
				end)
				newButton.MouseLeave:Connect(function()
					newButton.BackgroundTransparency = 1
				end)

				local function preview(channel)
					local last = channel.messages[#channel.messages]
					if not last then
						return if channel.kind == "server" then "Everyone in this server" elseif channel.kind == "global" then "Everyone playing this game" elseif channel.kind == "team" then "Your team" else "No messages yet"
					end
					local text = tostring(last.text):gsub("<[^>]->", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
					return (if last.mine then "You: " elseif last.system or (channel.kind ~= "server" and channel.kind ~= "global") then "" else (last.fromName or "") .. ": ") .. text
				end
				local selectChannel
				local function paintList()
					for _, row in pairs(rows) do
						row:Destroy()
					end
					table.clear(rows)
					local sorted = table.clone(store.order)
					local rank = {server = 0, global = 1, team = 2, other = 3, whisper = 4}
					table.sort(sorted, function(a, b)
						if rank[a.kind] ~= rank[b.kind] then
							return rank[a.kind] < rank[b.kind]
						end
						return a.lastActivity > b.lastActivity
					end)
					for i, channel in ipairs(sorted) do
						local on = channel == viewing
						local row = macButton(list, {
							Size = UDim2.new(1, -4, 0, 54), BackgroundTransparency = if on then 0 else 1, BackgroundColor3 = C.accent, LayoutOrder = i,
						})
						macCorner(row, 10)
						local ink = if on then white else C.ink
						if channel.kind == "whisper" and channel.partnerId then
							local avatar = macNew("ImageLabel", {
								BackgroundColor3 = Color3.fromRGB(190, 196, 206), Image = "rbxthumb://type=AvatarHeadShot&id=" .. channel.partnerId .. "&w=48&h=48",
								Position = UDim2.fromOffset(8, 9), Size = UDim2.fromOffset(36, 36), Parent = row,
							})
							macCorner(avatar, UDim.new(1, 0))
						else
							local badge = macNew("Frame", {
								BackgroundColor3 = if channel.kind == "team" then Color3.fromRGB(255, 159, 10) elseif channel.kind == "global" then Color3.fromRGB(10, 132, 255) else Color3.fromRGB(28, 188, 62),
								BorderSizePixel = 0, Position = UDim2.fromOffset(8, 9), Size = UDim2.fromOffset(36, 36), Parent = row,
							})
							macCorner(badge, UDim.new(1, 0))
							macLabel(badge, if channel.kind == "team" then "T" elseif channel.kind == "global" then "G" else "#", 17, Enum.FontWeight.Bold, white, {
								Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
							})
						end
						macLabel(row, channel.name, 14, Enum.FontWeight.SemiBold, ink, {
							Position = UDim2.fromOffset(52, 8), Size = UDim2.new(1, -78, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd,
						})
						macLabel(row, preview(channel), 12, Enum.FontWeight.Regular, ink, {
							Position = UDim2.fromOffset(52, 27), Size = UDim2.new(1, -60, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd,
							TextTransparency = if on then 0.15 else 0.45,
						})
						if channel.unread > 0 and not on then
							local dot = macNew("Frame", {
								BackgroundColor3 = C.accent, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 12),
								Size = UDim2.fromOffset(9, 9), Parent = row,
							})
							macCorner(dot, UDim.new(1, 0))
						end
						row.MouseButton1Click:Connect(function()
							selectChannel(channel)
						end)
						rows[channel] = row
					end
				end

				-- ---- The messages ----
				local scroller = macNew("ScrollingFrame", {
					BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 1, -62),
					CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5,
					ScrollBarImageColor3 = C.line, ScrollBarImageTransparency = 0.6, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = content,
				})
				local messageList = macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = scroller})
				macNew("UIPadding", {
					PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10), Parent = scroller,
				})
				local emptyLabel = macLabel(content, "", 13, Enum.FontWeight.Regular, C.inkSoft, {
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -30), Size = UDim2.new(1, -60, 0, 40),
					TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true,
				})
				local order = 0
				local shown = {} -- message entry -> its label (so a pending one can be updated)
				local function addMessage(channel, entry)
					order += 1
					local previous = channel.messages[table.find(channel.messages, entry) and table.find(channel.messages, entry) - 1 or 0]
					if entry.system then
						local label = macLabel(scroller, entry.text, 12, Enum.FontWeight.Medium, C.inkSoft, {
							Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, RichText = true,
							TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = order,
						})
						shown[entry] = label
						return
					end
					-- A name (and picture) above the first of a run of someone's messages
					local first = not previous or previous.system or previous.mine ~= entry.mine or previous.fromName ~= entry.fromName
					local row = macNew("Frame", {
						BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = scroller,
					})
					macNew("UIListLayout", {
						SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = if entry.mine then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left,
						Padding = UDim.new(0, 2), Parent = row,
					})
					if first and not entry.mine and channel.kind ~= "whisper" then
						macLabel(row, entry.fromName or "", 11, Enum.FontWeight.Medium, C.inkSoft, {
							Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1,
						}).Position = UDim2.fromOffset(12, 0)
					end
					local bubble = macNew("Frame", {
						BackgroundColor3 = if entry.failed then Color3.fromRGB(255, 69, 58) elseif entry.mine then C.accent else C.surface,
						BackgroundTransparency = if entry.pending then 0.35 else 0,
						BorderSizePixel = 0, Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2, Parent = row,
					})
					macCorner(bubble, 16)
					if not entry.mine then
						macStroke(bubble, C.line, 0.9, 1)
					end
					macNew("UIPadding", {
						PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7), Parent = bubble,
					})
					local label = macLabel(bubble, entry.text, 14, Enum.FontWeight.Regular, if entry.mine then white else C.ink, {
						Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, TextWrapped = true, RichText = true,
					})
					macNew("UISizeConstraint", {MaxSize = Vector2.new(360, math.huge), Parent = label})
					-- Under a message Roblox never took: "Not delivered"
					local note = macLabel(row, "Not delivered", 11, Enum.FontWeight.Medium, Color3.fromRGB(255, 69, 58), {
						Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3,
						TextXAlignment = Enum.TextXAlignment.Right, Visible = entry.failed == true,
					})
					shown[entry] = {label = label, bubble = bubble, note = note}
				end
				local function nearBottom()
					return scroller.CanvasPosition.Y >= scroller.AbsoluteCanvasSize.Y - scroller.AbsoluteWindowSize.Y - 60
				end
				local function toBottom()
					task.defer(function()
						scroller.CanvasPosition = Vector2.new(0, math.max(0, scroller.AbsoluteCanvasSize.Y - scroller.AbsoluteWindowSize.Y))
					end)
				end

				-- ---- Typing ----
				local inputBar = macNew("Frame", {
					BackgroundColor3 = C.surface, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -14),
					Size = UDim2.new(1, -28, 0, 36), Parent = content,
				})
				macCorner(inputBar, UDim.new(1, 0))
				macStroke(inputBar, C.line, 0.85, 1)
				local input = macNew("TextBox", {
					BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", PlaceholderText = "Message", PlaceholderColor3 = C.inkSoft,
					TextColor3 = C.ink, FontFace = macFont(Enum.FontWeight.Regular), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -60, 1, 0), ClipsDescendants = true, Parent = inputBar,
				})
				local sendButton = macButton(inputBar, {
					AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(28, 28),
					BackgroundTransparency = 0, BackgroundColor3 = C.accent,
				})
				macCorner(sendButton, UDim.new(1, 0))
				macImage(sendButton, I.back, 16, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = 90})

				function selectChannel(channel)
					viewing = channel
					store.viewing = channel
					channel.unread = 0
					win.setTitle(channel.name)
					win.reopenArgs = nil
					input.PlaceholderText = if store.typingOff() then "This game has turned off typing in chat"
						elseif channel.kind == "whisper" then "Whisper to " .. channel.name
						elseif channel.kind == "global" then "Message everyone playing this game"
						elseif channel.kind == "team" then "Message your team"
						else "Message everyone here  ·  /w name to whisper"
					for _, child in ipairs(scroller:GetChildren()) do
						if child:IsA("GuiObject") then
							child:Destroy()
						end
					end
					table.clear(shown)
					order = 0
					for _, entry in ipairs(channel.messages) do
						addMessage(channel, entry)
					end
					emptyLabel.Text = if #channel.messages == 0 then (if channel.kind == "whisper" then "Only you and " .. channel.name .. " see these messages." elseif channel.kind == "global" then "Global is Roblox's chat with everyone playing this game, in every server. Messages show up here as they're sent." else "Messages in this server show up here as they're sent.") else ""
					paintList()
					toBottom()
				end
				openChat = selectChannel

				local function send()
					local text = input.Text:match("^%s*(.-)%s*$")
					if text == "" or not viewing then
						return
					end
					input.Text = ""
					task.spawn(function()
						local command, rest = text:match("^/(%S+)%s*(.*)$")
						command = command and command:lower()
						if command == "w" or command == "whisper" then
							local name, message = rest:match("^(%S+)%s*(.*)$")
							local target, problem = store.findPlayer(name or "")
							if not target then
								store.note(problem)
								return
							end
							store.note("Starting a whisper with " .. target.DisplayName .. "…")
							local channel, why = store.startWhisper(target)
							if not channel then
								store.note(why)
								return
							end
							if openChat == selectChannel and not win.closed then
								selectChannel(channel)
							end
							if message ~= "" then
								local ok, err = store.send(channel, if store.legacy then "/w " .. target.Name .. " " .. message else message)
								if not ok then
									store.note("Couldn't send: " .. tostring(err))
								end
							end
							return
						end
						-- Roblox's other built-in commands, done here (sent as messages they'd
						-- just be posted). The old chat system handles them itself.
						if command and not store.legacy then
							if command == "e" or command == "emote" then
								local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
								local ok, played = pcall(function()
									return humanoid and humanoid:PlayEmote(rest)
								end)
								if not (ok and played) then
									store.note("You can't use the emote “" .. rest .. "”.")
								end
								return
							elseif command == "t" or command == "team" then
								for _, channel in ipairs(store.order) do
									if channel.kind == "team" then
										selectChannel(channel)
										return
									end
								end
								store.note("This game has no team chat.")
								return
							elseif command == "mute" or command == "m" or command == "unmute" or command == "um" then
								local target, problem = store.findPlayer(rest)
								if not target then
									store.note(problem)
									return
								end
								local mute = command == "mute" or command == "m"
								store.muted[target.UserId] = mute or nil
								store.note((if mute then "Muted " else "Unmuted ") .. target.DisplayName .. ". " .. (if mute then "Their messages won't show here." else ""))
								return
							elseif command == "clear" or command == "cls" then
								table.clear(viewing.messages)
								selectChannel(viewing)
								return
							elseif command == "help" or command == "?" then
								store.note("/w name message: whisper (a username or display name)  ·  /t: team chat  ·  /e name: emote  ·  /mute name, /unmute name  ·  /clear")
								return
							end
						end
						-- Anything else (a game's own commands too, like admin ones) goes to this channel as is
						local ok, err = store.send(viewing, if store.legacy and viewing.kind == "whisper" and viewing.partner then "/w " .. viewing.partner.Name .. " " .. text else text)
						if not ok then
							store.note("Couldn't send: " .. tostring(err))
						end
					end)
				end
				input.FocusLost:Connect(function(enterPressed)
					if enterPressed then
						send()
						task.defer(function()
							if not win.closed then
								input:CaptureFocus()
							end
						end)
					end
				end)
				sendButton.MouseButton1Click:Connect(send)

				-- The people here, to whisper to
				local picker = nil
				newButton.MouseButton1Click:Connect(function()
					if picker then
						picker:Destroy()
						picker = nil
						return
					end
					picker = macNew("Frame", {
						BackgroundColor3 = C.menu, BorderSizePixel = 0, Position = UDim2.fromOffset(sidebar.Size.X.Offset - 40, 44),
						Size = UDim2.fromOffset(240, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 20, Parent = win.body,
					})
					macCorner(picker, 12)
					macStroke(picker, C.line, 0.85, 1)
					macNew("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = picker})
					macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = picker})
					macLabel(picker, "Whisper to…", 12, Enum.FontWeight.SemiBold, C.inkSoft, {Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 0, ZIndex = 21})
					local others = {}
					for _, other in ipairs(Players:GetPlayers()) do
						if other ~= player then
							table.insert(others, other)
						end
					end
					table.sort(others, function(a, b)
						return a.DisplayName:lower() < b.DisplayName:lower()
					end)
					if #others == 0 then
						macLabel(picker, "No one else is here.", 13, Enum.FontWeight.Regular, C.ink, {Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 1, ZIndex = 21})
					end
					for i, other in ipairs(others) do
						local row = macButton(picker, {Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.accent, LayoutOrder = i, ZIndex = 21})
						macCorner(row, 8)
						local avatar = macNew("ImageLabel", {
							BackgroundColor3 = Color3.fromRGB(190, 196, 206), Image = "rbxthumb://type=AvatarHeadShot&id=" .. other.UserId .. "&w=48&h=48",
							Position = UDim2.fromOffset(6, 5), Size = UDim2.fromOffset(28, 28), ZIndex = 22, Parent = row,
						})
						macCorner(avatar, UDim.new(1, 0))
						local name = macLabel(row, other.DisplayName, 13, Enum.FontWeight.Medium, C.ink, {
							Position = UDim2.fromOffset(42, 3), Size = UDim2.new(1, -48, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 22,
						})
						local handle = macLabel(row, "@" .. other.Name, 11, Enum.FontWeight.Regular, C.inkSoft, {
							Position = UDim2.fromOffset(42, 20), Size = UDim2.new(1, -48, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 22,
						})
						row.MouseEnter:Connect(function()
							row.BackgroundTransparency = 0
							name.TextColor3, handle.TextColor3 = white, white
						end)
						row.MouseLeave:Connect(function()
							row.BackgroundTransparency = 1
							name.TextColor3, handle.TextColor3 = C.ink, C.inkSoft
						end)
						row.MouseButton1Click:Connect(function()
							if picker then
								picker:Destroy()
								picker = nil
							end
							input.Text = "/w " .. other.Name .. " "
							input:CaptureFocus()
							input.CursorPosition = #input.Text + 1
						end)
					end
				end)

				-- Keep up with new messages and channels
				local function onChange(channel, entry)
					if win.closed then
						return
					end
					if channel == viewing and entry then
						local existing = shown[entry]
						if existing and type(existing) == "table" and existing.label then
							existing.label.Text = entry.text
							existing.bubble.BackgroundTransparency = if entry.pending then 0.35 else 0
							if entry.failed then
								existing.bubble.BackgroundColor3 = Color3.fromRGB(255, 69, 58)
								existing.note.Visible = true
							end
						elseif not existing then
							local stick = nearBottom()
							emptyLabel.Text = ""
							addMessage(channel, entry)
							if stick or entry.mine then
								toBottom()
							end
						end
					end
					if not viewing and store.server then
						selectChannel(store.server)
					else
						paintList()
					end
				end
				table.insert(store.listeners, onChange)
				table.insert(win.cleanup, function()
					local i = table.find(store.listeners, onChange)
					if i then
						table.remove(store.listeners, i)
					end
					if store.viewing == viewing then
						store.viewing = nil
					end
					if openChat == selectChannel then
						openChat = nil
					end
				end)

				local first = store.server or store.order[1]
				if first then
					selectChannel(first)
				else
					emptyLabel.Text = "This game has no chat."
				end
			end,
		})
	end

	-- About This Mac (also the About pane in System Settings)
	local function buildAbout(parent)
		local viewport = workspace.CurrentCamera.ViewportSize
		macImage(parent, I.laptop, 96, C.glyph, {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0)})
		macLabel(parent, "MacBook Pro", 24, Enum.FontWeight.Bold, C.ink, {
			Position = UDim2.fromOffset(0, 104), Size = UDim2.new(1, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Center,
		})
		macLabel(parent, "Roblox, " .. DateTime.now():FormatLocalTime("YYYY", "en-us"), 13, Enum.FontWeight.Regular, C.inkSoft, {
			Position = UDim2.fromOffset(0, 134), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center,
		})
		local rows = {
			{"Chip", "Roblox " .. (version():match("^%d+%.%d+") or version())},
			{"Memory", string.format("%d MB in use", math.floor(game:GetService("Stats"):GetTotalMemoryUsageMb()))},
			{"Display", string.format("Built-in (%d × %d)", math.floor(viewport.X), math.floor(viewport.Y))},
			{"Serial number", if game.JobId ~= "" then game.JobId:sub(1, 8):upper() else "STUDIO"},
			{"macOS", "Tahoe 26.1"},
		}
		for i, row in ipairs(rows) do
			local y = 170 + (i - 1) * 22
			macLabel(parent, row[1], 13, Enum.FontWeight.Medium, C.ink, {
				Position = UDim2.fromOffset(0, y), Size = UDim2.new(0.5, -6, 0, 18), TextXAlignment = Enum.TextXAlignment.Right,
			})
			macLabel(parent, row[2], 13, Enum.FontWeight.Regular, C.inkSoft, {
				Position = UDim2.new(0.5, 6, 0, y), Size = UDim2.new(0.5, -6, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd,
			})
		end
	end

	appBuilders.about = function()
		openWindow({
			app = "about", title = "", menuName = "About This Mac", width = 320, height = 360, fixedSize = true,
			build = function(win)
				local holder = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(16, -8), Size = UDim2.new(1, -32, 1, 0), Parent = win.content})
				buildAbout(holder)
			end,
		})
	end

	-- Preview: shows an image from the workspace
	appBuilders.preview = function(args)
		local name = args.path:match("([^/]+)$") or args.path
		openWindow({
			app = "preview", title = name, width = 560, height = 440, background = C.preview, minWidth = 300, minHeight = 240,
			build = function(win)
				local ok, id = pcall(macCustomAsset, args.path)
				if ok then
					macNew("ImageLabel", {
						BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit,
						Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 1, -16), Parent = win.content,
					})
				else
					macLabel(win.content, "Can't open this image.", 14, Enum.FontWeight.Medium, C.inkSoft, {
						Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
					})
				end
			end,
		})
	end

	-- System Settings: Wi-Fi, battery, wallpaper and about. args.pane picks
	-- the pane it opens on.
	appBuilders.settings = function(args)
		local sidebarWidth = 210
		local firstPane = args.pane or "Wallpaper"
		openWindow({
			app = "settings", title = firstPane, width = 720, height = 470, minWidth = 720, minHeight = 420,
			sidebarWidth = sidebarWidth, titleLeft = sidebarWidth + 32,
			build = function(win)
				-- Account card
				local avatar = macNew("ImageLabel", {
					BackgroundColor3 = Color3.fromRGB(190, 196, 206), Image = assets.avatar or "",
					Position = UDim2.fromOffset(12, 50), Size = UDim2.fromOffset(38, 38), Parent = win.sidebar,
				})
				macCorner(avatar, UDim.new(1, 0))
				macLabel(win.sidebar, player.DisplayName, 14, Enum.FontWeight.SemiBold, C.ink, {
					Position = UDim2.fromOffset(58, 50), Size = UDim2.new(1, -66, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd,
				})
				macLabel(win.sidebar, "Roblox Account", 12, Enum.FontWeight.Regular, C.inkSoft, {
					Position = UDim2.fromOffset(58, 70), Size = UDim2.new(1, -66, 0, 16),
				})

				local panes = {}
				local paneButtons = {}
				local currentPane = nil
				local function showPane(name)
					if currentPane then
						currentPane:Destroy()
					end
					currentPane = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = win.content})
					win.setTitle(name)
					win.reopenArgs = {pane = name}
					for paneName, button in pairs(paneButtons) do
						local on = paneName == name
						button.BackgroundTransparency = if on then 0 else 1
						button:FindFirstChildOfClass("TextLabel").TextColor3 = if on then white else C.ink
					end
					panes[name](currentPane)
				end
				-- `decorate(tile)` draws an icon that isn't an image
				local function paneButton(name, icon, top, bottom, order, decorate)
					local button = macButton(win.sidebar, {
						Position = UDim2.fromOffset(8, 100 + (order - 1) * 32), Size = UDim2.new(1, -16, 0, 30),
						BackgroundColor3 = C.accent,
					})
					macCorner(button, 8)
					local tile = macAppTile(button, {icon = icon or "", top = top, bottom = bottom}, 22)
					tile.Position = UDim2.fromOffset(6, 4)
					if decorate then
						decorate(tile)
					end
					macLabel(button, name, 14, Enum.FontWeight.Medium, C.ink, {Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -44, 1, 0)})
					button.MouseButton1Click:Connect(function()
						showPane(name)
					end)
					paneButtons[name] = button
				end

				panes.Wallpaper = function(pane)
					macLabel(pane, "Choose the background for your desktop and lock screen.", 14, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 0, 20),
					})
					local rings = {}
					local function card(mode, title, x, buildPreview)
						local holder = macButton(pane, {Position = UDim2.fromOffset(x, 36), Size = UDim2.fromOffset(220, 168)})
						local preview = macNew("CanvasGroup", {BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromOffset(220, 138), Parent = holder})
						macCorner(preview, 12)
						buildPreview(preview)
						local ring = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 138), Parent = holder})
						macCorner(ring, 12)
						rings[mode] = macStroke(ring, C.accent, 1, 3)
						macLabel(holder, title, 14, Enum.FontWeight.Medium, C.ink, {
							Position = UDim2.fromOffset(0, 146), Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center,
						})
						holder.MouseButton1Click:Connect(function()
							if session.mode ~= mode then
								session.setBackground(mode, true)
							end
						end)
					end
					card("wallpaper", "Tahoe", 16, function(preview)
						buildMacWallpaper(preview, assets.glow, assets.wallpaper, getScale)
					end)
					card("scene", "3D Scene", 256, function(preview)
						macNew("ImageLabel", {
							BackgroundTransparency = 1, Image = assets.scenePreview or "", ScaleType = Enum.ScaleType.Crop,
							Size = UDim2.fromScale(1, 1), Parent = preview,
						})
					end)
					local function paint()
						for mode, stroke in pairs(rings) do
							stroke.Transparency = if session.mode == mode then 0 else 1
						end
					end
					paint()
					local stop = session.onBackground(function()
						task.defer(paint)
					end)
					pane.Destroying:Connect(stop)
				end
				panes.About = function(pane)
					local holder = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 1, -8), Parent = pane})
					buildAbout(holder)
				end

				-- A rounded white group of `count` rows, like the real System
				-- Settings; returns the row frames
				local function group(pane, y, count)
					local box = macNew("Frame", {
						BackgroundColor3 = C.surface, BorderSizePixel = 0, Position = UDim2.fromOffset(16, y),
						Size = UDim2.new(1, -32, 0, count * 40), Parent = pane,
					})
					macCorner(box, 10)
					macStroke(box, C.line, 0.92, 1)
					local rows = {}
					for i = 1, count do
						rows[i] = macNew("Frame", {
							BackgroundTransparency = 1, Position = UDim2.fromOffset(0, (i - 1) * 40), Size = UDim2.new(1, 0, 0, 40), Parent = box,
						})
						if i < count then
							macNew("Frame", {
								BackgroundColor3 = C.line, BackgroundTransparency = 0.92, BorderSizePixel = 0,
								AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, 0), Size = UDim2.new(1, -28, 0, 1), Parent = rows[i],
							})
						end
					end
					return rows
				end
				-- A label on the left and a grey value on the right; returns the value
				local function valueRow(row, label, value)
					macLabel(row, label, 14, Enum.FontWeight.Regular, C.ink, {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0.5, -14, 1, 0)})
					return macLabel(row, value, 14, Enum.FontWeight.Regular, C.inkSoft, {
						AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.new(0.5, -14, 1, 0),
						TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
					})
				end
				local function caption(pane, text, y)
					macLabel(pane, text, 13, Enum.FontWeight.SemiBold, C.ink, {Position = UDim2.fromOffset(20, y), Size = UDim2.new(1, -40, 0, 18)})
				end

				panes["Wi-Fi"] = function(pane)
					local top = group(pane, 0, 1)[1]
					macAppTile(top, {icon = MACOS_ICONS.wifi, top = Color3.fromRGB(90, 170, 255), bottom = Color3.fromRGB(0, 110, 245)}, 26).Position = UDim2.fromOffset(10, 7)
					macLabel(top, "Wi-Fi", 14, Enum.FontWeight.Medium, C.ink, {Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -110, 1, 0)})
					local toggle = macToggle(top, macNetwork.wifiOn, macSetWifi)
					toggle.button.AnchorPoint = Vector2.new(1, 0.5)
					toggle.button.Position = UDim2.new(1, -14, 0.5, 0)

					local current = group(pane, 56, 1)[1]
					local glyph = macWifiGlyph(macNew("Frame", {
						BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 11), Size = UDim2.fromOffset(18, 18), Parent = current,
					}), C.ink)
					local name = macLabel(current, "", 14, Enum.FontWeight.Medium, C.ink, {
						Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -170, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
					})
					local dot = macNew("Frame", {
						BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -112, 0.5, 0),
						Size = UDim2.fromOffset(8, 8), Parent = current,
					})
					macCorner(dot, UDim.new(1, 0))
					local status = macLabel(current, "", 14, Enum.FontWeight.Regular, C.inkSoft, {
						AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.fromOffset(94, 40),
					})

					caption(pane, "Details", 114)
					local rows = group(pane, 138, 4)
					local ping = valueRow(rows[1], "Ping", "")
					local signal = valueRow(rows[2], "Signal", "")
					local server = valueRow(rows[3], "Server", if game.JobId ~= "" then game.JobId:sub(1, 8) else "Local")
					local players = valueRow(rows[4], "Players", "")

					local function paint()
						local state = macReadNetwork()
						toggle.set(state.wifiOn)
						toggle.button.Visible = not state.real
						glyph.set(state, true)
						name.Text = macNetworkName(state)
						dot.BackgroundColor3 = if state.connected then Color3.fromRGB(52, 199, 89) else Color3.fromRGB(190, 190, 196)
						status.Text = if state.connected then "Connected" else "Not Connected"
						ping.Text = if state.ping and state.connected then state.ping .. " ms" else "—"
						signal.Text = if not state.connected then "None"
							elseif state.real and not state.wifiOn then "Wired"
							elseif state.real and state.signal then state.signal .. "% (" .. ({[0] = "Poor", "Fair", "Good", "Excellent"})[state.bars] .. ")"
							else ({[0] = "Poor", "Fair", "Good", "Excellent"})[state.bars]
						players.Text = #Players:GetPlayers() .. " of " .. Players.MaxPlayers
					end
					paint()
					pane.Destroying:Connect(macOnNetwork(paint))
					pane.Destroying:Connect(macHelper.onChange(paint))
					task.spawn(function()
						while pane.Parent do
							task.wait(1)
							if pane.Parent then
								paint()
							end
						end
					end)
				end

				panes.Battery = function(pane)
					local rows = group(pane, 0, 3)
					local level = valueRow(rows[1], "Battery Level", "Unknown")
					local source = valueRow(rows[2], "Power Source", "Unknown")
					local left = valueRow(rows[3], "Time Remaining", "Unknown")
					local note = macLabel(pane, "", 13, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(20, 130), Size = UDim2.new(1, -40, 0, 54), TextWrapped = true,
						TextYAlignment = Enum.TextYAlignment.Top,
					})
					local function paint()
						local battery = macHelper.battery()
						level.Text = macBatteryText(battery)
						if type(battery) == "table" then
							local minutes = tonumber(battery.minutes_left)
							source.Text = (if battery.plugged then "Power Adapter" else "Battery") .. (if battery.saver then " (Battery Saver)" else "")
							left.Text = if battery.charging then "Charging" elseif battery.plugged then "Plugged in"
								elseif minutes then string.format("%d:%02d", minutes // 60, minutes % 60) else "Working it out…"
							note.Text = "Your PC's battery, from the PC helper."
						elseif battery == false then
							source.Text, left.Text = "Power Adapter", "—"
							note.Text = "Your PC has no battery (it runs on power from the wall), so the menu bar doesn't show one."
						else
							source.Text, left.Text = "Unknown", "Unknown"
							note.Text = "Roblox doesn't let games read your battery. Run the PC helper (macos_helper.py from the macOS in Roblox repo) to see your PC's."
						end
					end
					paint()
					pane.Destroying:Connect(macHelper.onChange(paint))
				end

				-- Roblox: its buttons in the top-left corner
				panes.Roblox = function(pane)
					local row = group(pane, 0, 1)[1]
					macLabel(row, "Hide Roblox's buttons", 14, Enum.FontWeight.Regular, C.ink, {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -80, 1, 0)})
					local toggle = macToggle(row, macSettings.hideTopBar == true, setRobloxButtonsHidden)
					toggle.button.AnchorPoint = Vector2.new(1, 0.5)
					toggle.button.Position = UDim2.new(1, -14, 0.5, 0)
					macLabel(pane, "Hides Roblox's menu, chat and voice buttons in the top-left corner while macOS is up, so the menu bar starts at the edge. "
						.. "Roblox's keys keep working: Esc still opens Roblox's menu (Leave, Respawn), even if macOS stops responding. "
						.. "The buttons come back when you turn this off, while macOS sleeps and when it shuts down.", 13, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(20, 50), Size = UDim2.new(1, -40, 0, 72), TextWrapped = true,
						TextYAlignment = Enum.TextYAlignment.Top,
					})
				end

				panes.General = function(pane)
					local row = group(pane, 0, 1)[1]
					macLabel(row, "Show startup screen", 14, Enum.FontWeight.Regular, C.ink, {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -80, 1, 0)})
					local toggle = macToggle(row, macSettings.startupScreen == true, function(on)
						macSettings.startupScreen = on
						saveMacSettings()
					end)
					toggle.button.AnchorPoint = Vector2.new(1, 0.5)
					toggle.button.Position = UDim2.new(1, -14, 0.5, 0)
					macLabel(pane, "When you load macOS, show the Apple logo and a progress bar instead of going straight to the lock screen. It always shows on Restart and the first time macOS starts.", 13, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(20, 50), Size = UDim2.new(1, -40, 0, 54), TextWrapped = true,
						TextYAlignment = Enum.TextYAlignment.Top,
					})

					-- Redownload: restarts into the startup screen, which deletes the
					-- assets and gets them again (see rebuildMacAssets)
					local assetsRow = group(pane, 116, 1)[1]
					macLabel(assetsRow, "Assets", 14, Enum.FontWeight.Regular, C.ink, {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -170, 1, 0)})
					local redownload = macButton(assetsRow, {
						AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(122, 26),
						BackgroundTransparency = 0.9, BackgroundColor3 = C.line,
					})
					macCorner(redownload, UDim.new(1, 0))
					macLabel(redownload, "Redownload…", 13, Enum.FontWeight.Medium, C.ink, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})
					redownload.MouseButton1Click:Connect(function()
						task.spawn(confirmRedownload)
					end)
					macLabel(pane, "Deletes the music, sounds, clock font and Liquid Glass images macOS has saved, then restarts and downloads or makes each one again. Try it if something looks broken.", 13, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(20, 166), Size = UDim2.new(1, -40, 0, 54), TextWrapped = true,
						TextYAlignment = Enum.TextYAlignment.Top,
					})
				end

				-- Ask: the Claude API key Spotlight's Ask uses
				panes.Ask = function(pane)
					local red, green = Color3.fromRGB(230, 70, 60), Color3.fromRGB(40, 170, 80)
					local top = group(pane, 0, 1)[1]
					ask.orb(top, 26).Position = UDim2.fromOffset(10, 7)
					macLabel(top, "Claude API key", 14, Enum.FontWeight.Medium, C.ink, {Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -250, 1, 0)})
					local current = macLabel(top, "", 14, Enum.FontWeight.Regular, C.inkSoft, {
						AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -100, 0, 0), Size = UDim2.fromOffset(150, 40),
						TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
					})
					local remove = macButton(top, {
						AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(84, 26),
						BackgroundTransparency = 0.9, BackgroundColor3 = C.line,
					})
					macCorner(remove, UDim.new(1, 0))
					macLabel(remove, "Remove", 13, Enum.FontWeight.Medium, C.ink, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})

					-- The field shows dots, never the key itself
					local fieldRow = group(pane, 52, 1)[1]
					local hint = "Paste your key (sk-ant-…)"
					local field = macNew("TextBox", {
						BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", PlaceholderText = "", TextTransparency = 1,
						TextColor3 = C.ink, FontFace = macFont(Enum.FontWeight.Regular), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
						Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -110, 1, 0), ClipsDescendants = true, Parent = fieldRow,
					})
					local dots = macLabel(fieldRow, hint, 14, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -110, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
					})
					field:GetPropertyChangedSignal("Text"):Connect(function()
						local count = utf8.len(field.Text) or #field.Text
						dots.Text = if count == 0 then hint else string.rep("•", math.min(count, 60))
						dots.TextColor3 = if count == 0 then C.inkSoft else C.ink
					end)
					local save = macButton(fieldRow, {
						AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(84, 26),
						BackgroundTransparency = 0, BackgroundColor3 = C.accent,
					})
					macCorner(save, UDim.new(1, 0))
					macLabel(save, "Save", 13, Enum.FontWeight.Medium, white, {Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center})
					local message = macLabel(pane, "", 13, Enum.FontWeight.Medium, C.inkSoft, {
						Position = UDim2.fromOffset(20, 98), Size = UDim2.new(1, -40, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd,
					})
					local function say(text, color)
						message.Text = text
						message.TextColor3 = color or C.inkSoft
					end
					local function refresh()
						local key = macClaudeKey.read()
						current.Text = if key then macClaudeKey.masked(key) else "Not set"
						current.Position = UDim2.new(1, if key then -100 else -14, 0, 0)
						remove.Visible = key ~= nil
					end
					refresh()
					local checking = false
					local function trySave()
						local key = (field.Text:gsub("%s", ""))
						if key == "" or checking then
							return
						end
						if not key:match("^sk%-ant%-") then
							say("That doesn't look like a Claude API key: they start with sk-ant-.", red)
							return
						end
						-- Anthropic's free model list says whether the key works
						checking = true
						say("Checking the key with Anthropic…")
						task.spawn(function()
							local ok, problem = ask.checkKey(key)
							checking = false
							if ok then
								macClaudeKey.save(key)
								field.Text = ""
								refresh()
								say("Saved. Press Ctrl+Space and type a question to Ask.", green)
							else
								say(problem or "Anthropic didn't accept that key.", red)
							end
						end)
					end
					save.MouseButton1Click:Connect(trySave)
					field.FocusLost:Connect(function(enterPressed)
						if enterPressed then
							trySave()
						end
					end)
					remove.MouseButton1Click:Connect(function()
						macClaudeKey.remove()
						refresh()
						say("Removed. Ask is off until you add a key.")
					end)

					-- (the third is off unless switched on: Ask asks before every
					-- Auto-Sync until then)
					local switches = group(pane, 126, 3)
					for i, spec in ipairs({
						{"Let Claude use this Mac", "askTools", true}, {"Let Claude search the web", "askWeb", true},
						{"Auto-Sync without asking when it's free", "autoSyncSkipFree", false},
					}) do
						macLabel(switches[i], spec[1], 14, Enum.FontWeight.Regular, C.ink, {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -80, 1, 0)})
						local value = if spec[3] then macSettings[spec[2]] ~= false else macSettings[spec[2]] == true
						local toggle = macToggle(switches[i], value, function(on)
							macSettings[spec[2]] = on
							saveMacSettings()
						end)
						toggle.button.AnchorPoint = Vector2.new(1, 0.5)
						toggle.button.Position = UDim2.new(1, -14, 0.5, 0)
					end
					macLabel(pane, "Ask (in Spotlight) sends what you type to Claude Opus 5.5 with your own API key, so it's billed to your Anthropic account (web searches cost about a cent each). Claude can open apps, arrange windows, read and write files in the workspace, play music and change settings; Sleep, Restart and Shut Down still ask you first. The key is saved as plain text in your executor's workspace (coolui_assets/claude_api_key.txt) and is only ever sent to api.anthropic.com. Get one at console.anthropic.com.\n\nAuto-Sync without asking: when Ask Auto-Syncs a song that fits in Groq's free limits (2 hours of audio an hour, 8 a day, going by what Auto-Sync has sent from this PC), it goes ahead without its prompt, so you don't see the limits first. Leave it off if your Groq key is on a paid plan: Groq bills every Auto-Sync there.", 13, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(20, 261), Size = UDim2.new(1, -40, 0, 190), TextWrapped = true,
						TextYAlignment = Enum.TextYAlignment.Top,
					})
				end

				panes.Appearance = function(pane)
					macLabel(pane, "Choose how windows and menus look.", 14, Enum.FontWeight.Regular, C.inkSoft, {
						Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 0, 20),
					})
					-- Mini windows on the desktop. Their colors are a shade off the
					-- palettes', so switching appearance doesn't repaint them.
					local looks = {
						light = {window = Color3.fromRGB(246, 246, 248), sidebar = Color3.fromRGB(231, 232, 236), line = Color3.fromRGB(205, 205, 210)},
						dark = {window = Color3.fromRGB(39, 39, 43), sidebar = Color3.fromRGB(52, 52, 57), line = Color3.fromRGB(78, 78, 84)},
					}
					local rings = {}
					local function card(name, title, x)
						local look = looks[name]
						local holder = macButton(pane, {Position = UDim2.fromOffset(x, 36), Size = UDim2.fromOffset(150, 124)})
						local preview = macNew("Frame", {BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromOffset(150, 96), Parent = holder})
						macCorner(preview, 10)
						macNew("UIGradient", {Rotation = 60, Color = ColorSequence.new(Color3.fromRGB(70, 150, 255), Color3.fromRGB(20, 70, 200)), Parent = preview})
						local mini = macNew("Frame", {BackgroundColor3 = look.window, BorderSizePixel = 0, Position = UDim2.fromOffset(22, 18), Size = UDim2.fromOffset(106, 64), Parent = preview})
						macCorner(mini, 7)
						local side = macNew("Frame", {BackgroundColor3 = look.sidebar, BorderSizePixel = 0, Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(30, 58), Parent = mini})
						macCorner(side, 5)
						for i, color in ipairs({Color3.fromRGB(255, 95, 87), Color3.fromRGB(254, 188, 46), Color3.fromRGB(40, 200, 64)}) do
							local dot = macNew("Frame", {BackgroundColor3 = color, BorderSizePixel = 0, Position = UDim2.fromOffset(4 + (i - 1) * 7, 6), Size = UDim2.fromOffset(5, 5), Parent = side})
							macCorner(dot, UDim.new(1, 0))
						end
						for i = 0, 2 do
							macNew("Frame", {
								BackgroundColor3 = look.line, BorderSizePixel = 0, Position = UDim2.fromOffset(40, 14 + i * 12),
								Size = UDim2.fromOffset(if i == 1 then 44 else 58, 5), Parent = mini,
							})
						end
						local ring = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(150, 96), Parent = holder})
						macCorner(ring, 10)
						rings[name] = macStroke(ring, C.accent, 1, 3)
						macLabel(holder, title, 14, Enum.FontWeight.Medium, C.ink, {
							Position = UDim2.fromOffset(0, 104), Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center,
						})
						holder.MouseButton1Click:Connect(function()
							desktop.setAppearance(name)
							for other, stroke in pairs(rings) do
								stroke.Transparency = if other == name then 0 else 1
							end
						end)
					end
					card("light", "Light", 16)
					card("dark", "Dark", 182)
					for name, stroke in pairs(rings) do
						stroke.Transparency = if name == appearance then 0 else 1
					end
				end

				paneButton("Wi-Fi", MACOS_ICONS.wifi, Color3.fromRGB(90, 170, 255), Color3.fromRGB(0, 110, 245), 1)
				paneButton("Battery", I.battery, Color3.fromRGB(120, 220, 120), Color3.fromRGB(40, 175, 70), 2)
				paneButton("General", I.settings, Color3.fromRGB(176, 178, 186), Color3.fromRGB(112, 114, 124), 3)
				paneButton("Roblox", I.eyeOff, Color3.fromRGB(90, 90, 98), Color3.fromRGB(40, 40, 46), 4)
				-- Appearance's icon: a circle, half white and half black
				paneButton("Appearance", nil, Color3.fromRGB(70, 70, 76), Color3.fromRGB(28, 28, 32), 5, function(tile)
					local circle = macNew("Frame", {
						BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 12), Parent = tile,
					})
					macCorner(circle, UDim.new(1, 0))
					macStroke(circle, Color3.new(1, 1, 1), 0, 1)
					macNew("UIGradient", {
						Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
							ColorSequenceKeypoint.new(0.501, Color3.new(0, 0, 0)), ColorSequenceKeypoint.new(1, Color3.new(0, 0, 0)),
						}),
						Parent = circle,
					})
				end)
				paneButton("Wallpaper", I.image, Color3.fromRGB(90, 200, 250), Color3.fromRGB(0, 122, 255), 6)
				-- Ask's icon: Claude's orb on black
				paneButton("Ask", nil, Color3.fromRGB(44, 44, 52), Color3.fromRGB(14, 14, 18), 7, function(tile)
					local orb = ask.orb(tile, 14)
					orb.AnchorPoint = Vector2.new(0.5, 0.5)
					orb.Position = UDim2.fromScale(0.5, 0.5)
				end)
				paneButton("About", I.info, Color3.fromRGB(176, 178, 186), Color3.fromRGB(112, 114, 124), 8)
				win.showPane = function(name)
					if panes[name] then
						showPane(name)
					end
				end
				showPane(if panes[firstPane] then firstPane else "Wallpaper")
			end,
		})
	end

	-- ---------- Background, live glass, clock ----------
	local stopListening = session.onBackground(function(mode, animate)
		local shadeTarget = if mode == "scene" then 0 else 1
		if not root.Visible then
			shade.BackgroundTransparency = shadeTarget
			applyDockStyle()
			return
		end
		tween(shade, session.fadeTime, {BackgroundTransparency = shadeTarget}, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		applyDockStyle(if animate then session.fadeTime else nil)
	end)

	RunService:BindToRenderStep("coolui_mac_glass", Enum.RenderPriority.Camera.Value + 5, function()
		if liveGlass and root.Visible then
			liveGlass.update(workspace.CurrentCamera)
		end
		if menuGlass and root.Visible then
			menuGlass.update(workspace.CurrentCamera)
		end
		if spotlightGlass and root.Visible then
			spotlightGlass.update(workspace.CurrentCamera)
		end
		if root.Visible then
			for glass in pairs(desktopWidgets.glasses) do
				glass.update(workspace.CurrentCamera)
			end
		end
	end)

	task.spawn(function()
		while alive do
			clockLabel.Text = DateTime.now():FormatLocalTime("ddd MMM D  h:mm A", "en-us")
			refreshStatus()
			task.wait(1)
		end
	end)

	connect(gui:GetPropertyChangedSignal("AbsoluteSize"), relayout)
	refreshMenuBar()
	refreshDock()

	-- ---------- Spotlight ----------
	-- macOS 27's "Search or Ask" bar: a capsule of dark Liquid Glass with a
	-- glowing cursor (the menu bar's magnifier, or Ctrl+Space). It finds apps,
	-- System Settings panes, actions (Lock Screen, Sleep, Restart, Dark Mode…),
	-- files in the workspace, and works out sums. With a Claude API key
	-- (System Settings > Ask) it also Asks: see the Ask section below.
	-- Sized like macOS 27's bar (measured from Apple's own screenshot): about
	-- six times as long as it's tall, a seventh of the way down the screen
	local SPOT_WIDTH, SPOT_HEIGHT, SPOT_TOP = 460, 74, 150
	local SPOT_TEXT_SIZE, SPOT_TEXT_LEFT = 20, 30
	local TextService = game:GetService("TextService")
	local SPOT_ROW, SPOT_MAX_ROWS = 40, 8
	local spotlight = nil -- the open one
	local fileIndex, indexing, indexedAt = nil, false, 0

	-- Files and folders in the workspace, a few levels deep. Built in the
	-- background when Spotlight opens (and again after a while, as files change).
	local function indexFiles()
		if indexing then
			return
		end
		indexing = true
		local found = {}
		local queue = {{"", 0}}
		local folders = 0
		while #queue > 0 and #found < 3000 and alive do
			local folder = table.remove(queue, 1)
			local ok, entries = pcall(macListFolder, folder[1])
			if ok then
				for _, entry in ipairs(entries) do
					table.insert(found, entry)
					if entry.folder and folder[2] < 3 then
						table.insert(queue, {entry.path, folder[2] + 1})
					end
				end
			end
			folders += 1
			if folders % 6 == 0 then
				task.wait()
			end
		end
		fileIndex, indexing, indexedAt = found, false, os.clock()
	end

	-- Opens a found file in the app that shows it (or its folder in Finder)
	local function openFile(entry)
		if entry.folder then
			openApp("finder", {path = entry.path, newWindow = true})
			return
		end
		local ext = macExtension(entry.name)
		if MAC_IMAGE_EXTENSIONS[ext] then
			openApp("preview", {path = entry.path, newWindow = true})
		elseif MAC_AUDIO_EXTENSIONS[ext] then
			openApp("music", {path = entry.path})
		elseif MAC_TEXT_EXTENSIONS[ext] then
			openApp("notes", {path = entry.path, newWindow = true})
		else
			openApp("finder", {path = entry.path:match("^(.*)/[^/]+$") or "", newWindow = true})
		end
	end

	-- Everything Spotlight knows besides files: {title, kind, keywords?,
	-- tile (an app, for its icon) or icon, action}
	local spotlightItems = {}
	do
		local settingsTile, finderTile
		for _, app in ipairs(MAC_APPS) do
			if app.id == "settings" then
				settingsTile = app
			elseif app.id == "finder" then
				finderTile = app
			end
		end
		local appWords = {
			finder = "files folders workspace", notes = "text write", music = "songs mp3 audio",
			terminal = "console shell command luau", settings = "preferences system", youtube = "video videos shorts live stream watch", timer = "clock stopwatch countdown alarm",
			chat = "messages roblox whisper talk",
			lyrics = "lyric studio lyrics sync karaoke words clean up",
		}
		for _, app in ipairs(MAC_APPS) do
			table.insert(spotlightItems, {title = app.name, kind = "Application", keywords = appWords[app.id], tile = app, action = function()
				openApp(app.id)
			end})
		end
		table.insert(spotlightItems, {title = "Trash", kind = "Application", tile = MAC_TRASH, action = function()
			openApp("trash")
		end})
		table.insert(spotlightItems, {title = "About This Mac", kind = "Application", tile = finderTile, action = function()
			openApp("about")
		end})
		local paneWords = {
			["Wi-Fi"] = "wifi internet network ping", Battery = "power", General = "startup screen redownload assets",
			Appearance = "dark mode light mode theme", Wallpaper = "background desktop 3d scene", Ask = "claude ai api key siri",
			About = "version", Roblox = "top bar topbar buttons hide menu chat voice escape",
		}
		for _, pane in ipairs({"Wi-Fi", "Battery", "General", "Roblox", "Appearance", "Wallpaper", "Ask", "About"}) do
			table.insert(spotlightItems, {title = pane, kind = "System Settings", keywords = paneWords[pane], tile = settingsTile, action = function()
				openApp("settings", {pane = pane})
			end})
		end
		local actions = {
			{"Lock Screen", function()
				finish("lock")
			end},
			{"Log Out", function()
				finish("logout")
			end},
			{"Sleep", confirmSleep},
			{"Restart", confirmRestart},
			{"Shut Down", confirmShutDown},
			{"Dark Mode", function()
				desktop.setAppearance("dark")
			end, "appearance theme"},
			{"Light Mode", function()
				desktop.setAppearance("light")
			end, "appearance theme"},
			{"Redownload Assets", confirmRedownload, "download reset images"},
		}
		for _, action in ipairs(actions) do
			table.insert(spotlightItems, {title = action[1], kind = "Action", keywords = action[3], icon = I.apple, action = action[2]})
		end
	end

	-- How well `text` matches (0 = not at all): whole, start, start of a word, anywhere
	local function matchScore(text, query)
		text = text:lower()
		if text == query then
			return 4
		elseif text:sub(1, #query) == query then
			return 3
		elseif text:find("[%s%-_%.]" .. query:gsub("%p", "%%%0")) then
			return 2
		elseif text:find(query, 1, true) then
			return 1
		end
		return 0
	end

	-- A sum like "12 * (3 + 4)": only digits, operators and brackets, so it's
	-- safe to hand to Luau
	local function calculate(query)
		if not query:match("^[%d%s%.%+%-%*/%%%^%(%)]+$") or not query:match("%d") or not query:match("%d%s*[%+%-%*/%%%^]") then
			return nil
		end
		local chunk = loadstring("return " .. query)
		if not chunk then
			return nil
		end
		local ok, value = pcall(chunk)
		if ok and type(value) == "number" and value == value and math.abs(value) ~= math.huge then
			return value
		end
		return nil
	end

	-- `canAsk`: there's a Claude key, so the query can be asked too
	local function search(query, canAsk)
		local original = query:match("^%s*(.-)%s*$")
		query = original:lower()
		if query == "" then
			return {}
		end
		local results = {}
		local value = calculate(query)
		if value then
			local text = if value == math.floor(value) and math.abs(value) < 1e15 then string.format("%d", value) else string.format("%.10g", value)
			table.insert(results, {title = "= " .. text, kind = "Calculator — Enter copies", icon = I.plus, score = 10, action = function()
				pcall(setclipboard, text)
			end})
		end
		for _, item in ipairs(spotlightItems) do
			local score = matchScore(item.title, query)
			if score == 0 and item.keywords and matchScore(item.keywords, query) > 0 then
				score = 0.5
			end
			if score > 0 then
				item.score = score + 1.5 -- apps, settings and actions before files
				table.insert(results, item)
			end
		end
		if fileIndex then
			local files = 0
			for _, entry in ipairs(fileIndex) do
				local score = matchScore(entry.name, query)
				if score > 0 then
					local kind, icon = macFileKind(entry.name, entry.folder)
					local where = entry.path:match("^(.*)/[^/]+$")
					table.insert(results, {
						title = entry.name, kind = if where then kind .. " — " .. where else kind, icon = icon,
						iconColor = if entry.folder then Color3.fromRGB(100, 170, 255) else Color3.fromRGB(205, 205, 212),
						score = score, isFile = true, action = function()
							openFile(entry)
						end,
					})
					files += 1
					if files >= 40 then
						break
					end
				end
			end
		end
		table.sort(results, function(a, b)
			if a.score ~= b.score then
				return a.score > b.score
			end
			return #a.title < #b.title
		end)
		local top, files = {}, 0
		for _, item in ipairs(results) do
			local isFile = item.isFile == true
			if not isFile or files < 5 then
				table.insert(top, item)
				files += if isFile then 1 else 0
			end
			if #top >= SPOT_MAX_ROWS then
				break
			end
		end

		-- Ask Claude: first when nothing matches well or it reads like a
		-- sentence, otherwise last. Without a key, a way to set one up.
		local _, words = original:gsub("%S+", "")
		local askRow = nil
		if canAsk then
			askRow = {title = original, kind = if #ask.transcript > 0 then "Ask a follow-up" else "Ask Claude", orb = true, ask = true}
		elseif words >= 3 or #top == 0 then
			askRow = {title = "Ask Claude", kind = "Set up in System Settings", orb = true, action = function()
				openApp("settings", {pane = "Ask"})
			end}
		end
		if askRow then
			local first = canAsk and (words >= 3 or not top[1] or top[1].score < 3)
			if first then
				table.insert(top, 1, askRow)
			else
				table.insert(top, askRow)
			end
			if #top > SPOT_MAX_ROWS then
				table.remove(top, if first then #top else SPOT_MAX_ROWS)
			end
		end
		return top
	end

	local function closeSpotlight()
		if not spotlight then
			return
		end
		local open = spotlight
		spotlight = nil
		ask.onChange = nil
		searchButton.BackgroundTransparency = 1
		for _, connection in ipairs(open.connections) do
			connection:Disconnect()
		end
		if spotlightGlass then
			spotlightGlass.destroy()
			spotlightGlass = nil
		end
		open.catcher:Destroy()
		local out = tween(open.scale, 0.12, {Scale = 0.97}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		for _, item in ipairs(open.holder:GetDescendants()) do
			if item:IsA("GuiObject") and item.BackgroundTransparency < 1 then
				tween(item, 0.12, {BackgroundTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
			if item:IsA("ImageLabel") then
				tween(item, 0.12, {ImageTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			elseif item:IsA("TextLabel") or item:IsA("TextBox") then
				tween(item, 0.12, {TextTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			elseif item:IsA("UIStroke") then
				tween(item, 0.12, {Transparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
		end
		out.Completed:Once(function()
			open.holder:Destroy()
		end)
	end

	-- `quiet`: just show it (Ask's answer coming in), without taking the keyboard
	local function openSpotlight(quiet)
		if spotlight then
			if not quiet then
				spotlight.box:CaptureFocus()
			end
			return
		end
		closeMenu()
		if not fileIndex or os.clock() - indexedAt > 30 then
			task.spawn(indexFiles)
		end
		-- A conversation left alone for ten minutes starts over
		if not ask.busy and ask.lastActivity and os.clock() - ask.lastActivity > 600 and ask.clear then
			ask.clear()
		end
		searchButton.BackgroundTransparency = 0.72
		local open = {connections = {}, results = {}, selected = 1, hasKey = macClaudeKey.read() ~= nil, glassParts = {}, merged = false}
		spotlight = open

		-- Clicking anywhere else closes it
		open.catcher = macButton(overlay, {Size = UDim2.fromScale(1, 1), ZIndex = 25})
		open.catcher.MouseButton1Down:Connect(closeSpotlight)
		local holder = macNew("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, SPOT_TOP),
			Size = UDim2.fromOffset(SPOT_WIDTH, SPOT_HEIGHT), ZIndex = 26, Parent = overlay,
		})
		open.holder = holder
		open.scale = macNew("UIScale", {Scale = 0.96, Parent = holder})
		tween(open.scale, 0.2, {Scale = 1})

		-- The bar. Like macOS 27's: glass that's nearly black along the top and
		-- clears toward the bottom, where the background shows through, with
		-- light catching its lower edge. (A dark fill where there's no glass.)
		local bar = macNew("Frame", {
			BackgroundColor3 = Color3.fromRGB(20, 20, 24), BackgroundTransparency = 1, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(1, 1),
			ZIndex = 2, Active = true, Parent = holder,
		})
		macCorner(bar, UDim.new(1, 0))
		local edge = macStroke(bar, white, 0, 1)
		macNew("UIGradient", {
			Rotation = 90, Parent = edge,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.86), NumberSequenceKeypoint.new(0.6, 0.8), NumberSequenceKeypoint.new(1, 0.35),
			}),
		})
		local shading = macNew("Frame", {
			BackgroundColor3 = Color3.fromRGB(6, 6, 8), BackgroundTransparency = 0, BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = bar,
		})
		macCorner(shading, UDim.new(1, 0))
		macNew("UIGradient", {
			Rotation = 90, Parent = shading,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.04), NumberSequenceKeypoint.new(0.45, 0.2), NumberSequenceKeypoint.new(1, 0.62),
			}),
		})
		local baked = session.mode == "wallpaper" and not assets.wallpaper and assets.glow ~= nil
		local live = session.mode == "scene" and macSky ~= nil
		if baked or live then
			task.spawn(function()
				local ok, err = pcall(function()
					-- Where the bar settles, in pixels from the top of the screen
					local x = math.round((screenW - SPOT_WIDTH) / 2 * s)
					local y = math.round(SPOT_TOP * s)
					local w, h = math.round(SPOT_WIDTH * s), math.round(SPOT_HEIGHT * s)
					local opts = table.clone(MAC_SPOTLIGHT_GLASS)
					local pane = macNew("ImageLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 1, Parent = bar})
					macCorner(pane, UDim.new(1, 0))
					table.insert(open.glassParts, pane)
					pane.Visible = not open.merged
					local layers = {{pane, "ImageTransparency", 0}}
					if baked then
						local screen = gui.AbsoluteSize
						pane.Image = bakeMacGlass("spotlight5", x, y, w, h, screen.X, screen.Y, opts)
					else
						local tint = macNew("Frame", {BackgroundColor3 = opts.tint, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = bar})
						macCorner(tint, UDim.new(1, 0))
						local rimLight = macNew("ImageLabel", {
							BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageTransparency = 1, ZIndex = 1,
							Image = bakeMacGlassRim("spotlight5", w, h, opts), Parent = bar,
						})
						table.insert(layers, {tint, "BackgroundTransparency", 1 - opts.tintAlpha})
						table.insert(layers, {rimLight, "ImageTransparency", 0})
						for _, part in ipairs({tint, rimLight}) do
							table.insert(open.glassParts, part)
							part.Visible = not open.merged
						end
						task.wait() -- sized by now
						local glass = createMacLiveGlass(pane, opts)
						glass.enabled = true
						glass.update(workspace.CurrentCamera)
						if spotlight == open then
							spotlightGlass = glass
						else
							glass.destroy()
						end
					end
					local images = {}
					for _, layer in ipairs(layers) do
						table.insert(images, layer[1])
					end
					ContentProvider:PreloadAsync(images)
					if spotlight == open then
						for _, layer in ipairs(layers) do
							tween(layer[1], 0.15, {[layer[2]] = layer[3]}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
						end
					end
				end)
				if not ok then
					warn("[coolui] Spotlight glass failed: " .. tostring(err))
					open.barFill = 0.12
					bar.BackgroundTransparency = if open.merged then 1 else 0.12
				end
			end)
		else
			open.barFill = 0.12
			bar.BackgroundTransparency = 0.12
		end
		-- With an answer showing, the bar becomes the answer card's bottom row:
		-- its own glass and shading go, and a hairline divides it off
		local divider = macNew("Frame", {
			BackgroundColor3 = white, BackgroundTransparency = 0.88, BorderSizePixel = 0, Position = UDim2.fromOffset(22, 0),
			Size = UDim2.new(1, -44, 0, 1), Visible = false, ZIndex = 3, Parent = bar,
		})
		local function setMerged(on)
			open.merged = on
			shading.Visible = not on
			edge.Enabled = not on
			divider.Visible = on
			bar.BackgroundTransparency = if on then 1 else open.barFill or 1
			for _, part in ipairs(open.glassParts) do
				part.Visible = not on
			end
			if not on then
				bar.Position = UDim2.fromScale(0.5, 0)
				bar.Size = UDim2.fromScale(1, 1)
			end
		end

		-- Text field, with macOS 27's cursor drawn over Roblox's own: a bright
		-- white line with a soft halo, wherever the cursor is in the text
		local box = macNew("TextBox", {
			BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", PlaceholderText = "Search",
			PlaceholderColor3 = Color3.fromRGB(200, 198, 196), TextColor3 = white, FontFace = macFont(Enum.FontWeight.Regular),
			TextSize = SPOT_TEXT_SIZE, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(SPOT_TEXT_LEFT, 0),
			Size = UDim2.new(1, -2 * SPOT_TEXT_LEFT, 1, 0), ClipsDescendants = true, ZIndex = 5, Parent = bar,
		})
		open.box = box
		local caret = macNew("Frame", {
			BackgroundColor3 = white, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, SPOT_TEXT_LEFT, 0.5, 0), Size = UDim2.fromOffset(2, SPOT_TEXT_SIZE + 6),
			Visible = false, ZIndex = 7, Parent = bar,
		})
		macCorner(caret, UDim.new(1, 0))
		-- Two halos: a tight bright one, and a faint wider one
		local halo = macNew("ImageLabel", {
			BackgroundTransparency = 1, Image = assets.glow or "", ImageColor3 = Color3.fromRGB(255, 252, 245),
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, SPOT_TEXT_SIZE + 20),
			ImageTransparency = 0.25, ZIndex = 6, Parent = caret,
		})
		local outerHalo = macNew("ImageLabel", {
			BackgroundTransparency = 1, Image = assets.glow or "", ImageColor3 = Color3.fromRGB(255, 250, 240),
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, SPOT_TEXT_SIZE + 34),
			ImageTransparency = 0.78, ZIndex = 6, Parent = caret,
		})

		-- Results, in a dark panel under the bar
		local panel = macNew("Frame", {
			BackgroundColor3 = Color3.fromRGB(24, 24, 28), BackgroundTransparency = 0, BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, SPOT_HEIGHT + 10), Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
			Visible = false, ZIndex = 2, Active = true, Parent = holder,
		})
		macCorner(panel, 22)
		macStroke(panel, white, 0.88, 1)
		macNew("UIPadding", {
			PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = panel,
		})
		macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Parent = panel})

		-- Ask. While Claude works, the bar gives way to a small "Working" pill
		-- with a ring of dots, whose words turn into what you asked about once
		-- that's known. Then the answer and the bar become one card: the answer
		-- on top (with close and expand buttons), the bar as its bottom row for
		-- a follow-up, and a ripple of light spreads through it as it arrives.
		local pill = macNew("Frame", {
			BackgroundColor3 = Color3.fromRGB(14, 14, 16), BackgroundTransparency = 0.06, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, (SPOT_HEIGHT - 46) / 2), Size = UDim2.fromOffset(0, 46),
			AutomaticSize = Enum.AutomaticSize.X, Visible = false, ZIndex = 2, Active = true, Parent = holder,
		})
		macCorner(pill, UDim.new(1, 0))
		macStroke(pill, white, 0.9, 1)
		local pillScale = macNew("UIScale", {Parent = pill})
		macNew("UIPadding", {PaddingLeft = UDim.new(0, 13), PaddingRight = UDim.new(0, 10), Parent = pill})
		macNew("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 11), Parent = pill,
		})
		-- The ring: eight dots round a circle; a bright head goes round and the
		-- dots behind it shrink and fade, leaving a gap just ahead of it
		local ring = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(26, 26), LayoutOrder = 1, ZIndex = 3, Parent = pill})
		local dots = {}
		for i = 1, 8 do
			local angle = (i - 1) / 8 * math.pi * 2
			local dot = macNew("Frame", {
				BackgroundColor3 = white, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, math.sin(angle) * 9.5, 0.5, -math.cos(angle) * 9.5), Size = UDim2.fromOffset(4, 4),
				ZIndex = 3, Parent = ring,
			})
			macCorner(dot, UDim.new(1, 0))
			dots[i] = {frame = dot, angle = angle}
		end
		local pillText = macLabel(pill, "Working", 16, Enum.FontWeight.Medium, white, {
			Size = UDim2.fromOffset(0, 46), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2, ZIndex = 3,
		})
		-- Stop: a small square in a circle at the end of the pill
		local stopButton = macButton(pill, {
			Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 0.85, BackgroundColor3 = white, LayoutOrder = 3, ZIndex = 3,
		})
		macCorner(stopButton, UDim.new(1, 0))
		local stopSquare = macNew("Frame", {
			BackgroundColor3 = white, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(9, 9), ZIndex = 4, Parent = stopButton,
		})
		macCorner(stopSquare, 2)
		local shownTopic = "Working"
		local function setPillText(text)
			if text == shownTopic then
				return
			end
			shownTopic = text
			local out = tween(pillText, 0.12, {TextTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			out.Completed:Once(function()
				pillText.Text = shownTopic
				tween(pillText, 0.18, {TextTransparency = 0}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			end)
		end

		local CARD_HEADER, CARD_MAX = 56, 440
		local card = macNew("Frame", {
			BackgroundColor3 = white, BackgroundTransparency = 0.03, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(SPOT_WIDTH, CARD_HEADER + SPOT_HEIGHT),
			Visible = false, ZIndex = 1, Active = true, Parent = holder,
		})
		macCorner(card, 28)
		macStroke(card, white, 0.87, 1)
		-- (white tinted by the gradient: a little lighter along the top)
		macNew("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(42, 42, 48), Color3.fromRGB(19, 19, 23)), Parent = card})
		local function roundButton(anchor, x)
			local button = macButton(card, {
				AnchorPoint = Vector2.new(anchor, 0), Position = UDim2.new(anchor, x, 0, 12), Size = UDim2.fromOffset(32, 32),
				BackgroundTransparency = 0.86, BackgroundColor3 = white, ZIndex = 3,
			})
			macCorner(button, UDim.new(1, 0))
			return button
		end
		local closeButton = roundButton(0, 12)
		macImage(closeButton, I.close, 16, white, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 4})
		-- Expand: two little arrows out to opposite corners, drawn as bars
		local expandButton = roundButton(1, -12)
		local glyph = macNew("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(14, 14), ZIndex = 4, Parent = expandButton,
		})
		for _, bar in ipairs({{7, 7, 16, -45}, {11, 0.8, 6, 0}, {13.2, 3, 6, 90}, {3, 13.2, 6, 0}, {0.8, 11, 6, 90}}) do
			local piece = macNew("Frame", {
				BackgroundColor3 = white, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(bar[1], bar[2]),
				Size = UDim2.fromOffset(bar[3], 1.7), Rotation = bar[4], ZIndex = 4, Parent = glyph,
			})
			macCorner(piece, UDim.new(1, 0))
		end
		local cardTitle = macLabel(card, "", 13, Enum.FontWeight.Medium, white, {
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.new(1, -120, 0, 32),
			TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 0.5, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3,
		})
		local scroller = macNew("ScrollingFrame", {
			BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, CARD_HEADER), Size = UDim2.new(1, 0, 0, 0),
			CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4,
			ScrollBarImageColor3 = white, ScrollBarImageTransparency = 0.65, ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 3, Parent = card,
		})
		local lines = macNew("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10), Parent = scroller})
		macNew("UIPadding", {PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24), PaddingBottom = UDim.new(0, 22), Parent = scroller})
		-- The ripple: a rainbow ring spreading from the top of the card, kept
		-- inside its rounded corners by a CanvasGroup
		local rippleLayer = macNew("CanvasGroup", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 8, Parent = card})
		macCorner(rippleLayer, 28)
		local ripple = macNew("ImageLabel", {
			BackgroundTransparency = 1, Image = ask.rippleImage(), ImageTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(0, 0), ZIndex = 8, Parent = rippleLayer,
		})
		local rippleGradient = macNew("UIGradient", {Color = ask.colors, Parent = ripple})
		for _, part in ipairs({rippleLayer, ripple}) do
			pcall(function()
				part.Interactable = false
			end)
		end

		-- Claude writes Markdown: paragraphs, # headings, - and 1. lists,
		-- **bold**, `code` and [links](…), which show underlined
		local function inline(text)
			text = text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
			text = text:gsub("%[([^%]\n]+)%]%(([^%)\n]+)%)", "<u>%1</u>")
			text = text:gsub("%*%*(.-)%*%*", "<b>%1</b>"):gsub("`([^`\n]+)`", '<font face="RobotoMono">%1</font>')
			return text
		end
		local function parseBlocks(text)
			local out, paragraph, code = {}, {}, nil
			local function flush()
				if #paragraph > 0 then
					table.insert(out, {kind = "p", text = table.concat(paragraph, "\n")})
					table.clear(paragraph)
				end
			end
			for line in (text:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
				if line:match("^%s*```") then
					flush()
					if code then
						table.insert(out, {kind = "code", text = table.concat(code, "\n")})
						code = nil
					else
						code = {}
					end
				elseif code then
					table.insert(code, line)
				else
					local heading = line:match("^%s*#+%s+(.+)$")
					local bullet = line:match("^%s*[%-%*•]%s+(.+)$")
					local number, numbered = line:match("^%s*(%d+)[%.%)]%s+(.+)$")
					if heading then
						flush()
						table.insert(out, {kind = "h", text = heading})
					elseif bullet or numbered then
						flush()
						table.insert(out, {kind = "li", text = bullet or numbered, marker = if numbered then number .. "." else nil})
					elseif line:match("^%s*$") then
						flush()
					else
						table.insert(paragraph, line)
					end
				end
			end
			flush()
			if code and #code > 0 then
				table.insert(out, {kind = "code", text = table.concat(code, "\n")})
			end
			return out
		end

		local order = 0
		local function add(instance)
			order += 1
			instance.LayoutOrder = order
			return instance
		end
		local function textBlock(text, size, weight, props)
			props = props or {}
			props.Size = props.Size or UDim2.fromScale(1, 0)
			props.AutomaticSize = Enum.AutomaticSize.Y
			props.TextWrapped = true
			props.RichText = true
			props.LineHeight = props.LineHeight or 1.15
			props.ZIndex = 4
			local color = props.color or white
			props.color = nil
			return macLabel(scroller, text, size, weight, color, props)
		end
		-- Small grey tags in a row that wraps: what Claude did, or its sources
		local function chips(items)
			local row = add(macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = scroller}))
			local layout = macNew("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = row,
			})
			pcall(function()
				layout.Wraps = true
			end)
			for i, text in ipairs(items) do
				local chip = macNew("Frame", {
					BackgroundColor3 = white, BackgroundTransparency = 0.9, BorderSizePixel = 0, Size = UDim2.fromOffset(0, 24),
					AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = i, ZIndex = 4, Parent = row,
				})
				macCorner(chip, 8)
				macNew("UIPadding", {PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = chip})
				macLabel(chip, text, 11, Enum.FontWeight.Medium, white, {
					Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, TextTransparency = 0.38, ZIndex = 5,
				})
			end
		end
		local function renderAnswer(entry)
			local sourcesShown = false
			local function sources()
				if sourcesShown or not entry.sources or #entry.sources == 0 then
					return
				end
				sourcesShown = true
				local shown = {}
				for i = 1, math.min(3, #entry.sources) do
					shown[i] = entry.sources[i]
				end
				if #entry.sources > 3 then
					table.insert(shown, "+" .. (#entry.sources - 3))
				end
				chips(shown)
			end
			for _, block in ipairs(parseBlocks(entry.text)) do
				if block.kind == "h" then
					-- (a little more room above a heading)
					add(macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 4), Parent = scroller}))
					add(textBlock(inline(block.text), 21, Enum.FontWeight.Bold, {LineHeight = 1.05}))
				elseif block.kind == "li" then
					local row = add(macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = scroller}))
					if block.marker then
						macLabel(row, block.marker, 15, Enum.FontWeight.Medium, white, {Size = UDim2.fromOffset(22, 20), TextTransparency = 0.45, ZIndex = 4})
					else
						local dot = macNew("Frame", {
							BackgroundColor3 = white, BackgroundTransparency = 0.5, BorderSizePixel = 0, Position = UDim2.fromOffset(4, 8),
							Size = UDim2.fromOffset(5, 5), ZIndex = 4, Parent = row,
						})
						macCorner(dot, UDim.new(1, 0))
					end
					local label = textBlock(inline(block.text), 15, Enum.FontWeight.Regular, {Position = UDim2.fromOffset(22, 0), Size = UDim2.new(1, -22, 0, 0)})
					label.Parent = row
				elseif block.kind == "code" then
					local text = block.text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
					add(textBlock('<font face="RobotoMono">' .. text .. "</font>", 13, Enum.FontWeight.Regular, {TextTransparency = 0.15}))
				else
					add(textBlock(inline(block.text), 16, Enum.FontWeight.Regular))
					sources()
				end
			end
			sources()
		end

		local mode = nil -- "search", "busy" or "answer"
		local function fitCard()
			local width = card.Size.X.Offset
			-- (screen pixels per point, pop-in scale included)
			local ratio = scroller.AbsoluteSize.X / width
			if ratio <= 0 then
				return
			end
			local most = if ask.expanded then math.max(CARD_MAX, D.height - SPOT_TOP - SPOT_HEIGHT - CARD_HEADER - 110) else CARD_MAX
			local height = math.min(math.ceil(lines.AbsoluteContentSize.Y / ratio) + 22, most) -- (+ the bottom padding)
			scroller.Size = UDim2.new(1, 0, 0, height)
			card.Size = UDim2.fromOffset(width, CARD_HEADER + height + SPOT_HEIGHT)
			-- The bar sits in the card's bottom row
			if mode == "answer" then
				bar.Position = UDim2.new(0.5, 0, 0, CARD_HEADER + height)
				bar.Size = UDim2.fromOffset(width, SPOT_HEIGHT)
			end
		end
		table.insert(open.connections, lines:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitCard))
		-- The latest exchange: what Claude did (as tags), then its answer
		local function paintCard()
			for _, child in ipairs(scroller:GetChildren()) do
				if child:IsA("GuiObject") then
					child:Destroy()
				end
			end
			order = 0
			local start = 0
			for i, entry in ipairs(ask.transcript) do
				if entry.kind == "question" then
					start = i
				end
			end
			cardTitle.Text = if ask.transcript[start] then ask.transcript[start].text else ""
			local actions = {}
			for i = start + 1, #ask.transcript do
				if ask.transcript[i].kind == "step" then
					table.insert(actions, ask.transcript[i].text)
				end
			end
			if #actions > 0 then
				chips(actions)
			end
			for i = start + 1, #ask.transcript do
				local entry = ask.transcript[i]
				if entry.kind == "answer" then
					renderAnswer(entry)
				elseif entry.kind == "error" then
					add(textBlock(inline(entry.text), 15, Enum.FontWeight.Medium, {color = Color3.fromRGB(255, 130, 120)}))
				end
			end
			card.Size = UDim2.fromOffset(if ask.expanded then 680 else SPOT_WIDTH, card.Size.Y.Offset)
			scroller.CanvasPosition = Vector2.zero
			task.defer(fitCard)
		end

		local function refocus()
			task.defer(function()
				if spotlight == open and mode ~= "busy" then
					box:CaptureFocus()
				end
			end)
		end

		-- The ripple: the ring spreads from the top middle of the card, and
		-- each part of the answer fades in as the ring reaches it
		local RIPPLE_TIME = 1.2
		local function playRipple()
			task.wait() -- (laid out by now)
			if spotlight ~= open or mode ~= "answer" then
				return
			end
			local w, h = card.Size.X.Offset, card.Size.Y.Offset
			local ratio = card.AbsoluteSize.X / w
			local radius = math.sqrt((w / 2) ^ 2 + h ^ 2) * 1.08 -- reaches the far corners
			ripple.Size = UDim2.fromOffset(0, 0)
			ripple.ImageTransparency = 0.2
			rippleGradient.Rotation = math.random(0, 359)
			tween(ripple, RIPPLE_TIME, {Size = UDim2.fromOffset(2 * radius, 2 * radius)}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			task.delay(RIPPLE_TIME * 0.4, function()
				tween(ripple, RIPPLE_TIME * 0.6, {ImageTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end)
			local origin = card.AbsolutePosition + Vector2.new(card.AbsoluteSize.X / 2, 0)
			for _, child in ipairs(scroller:GetChildren()) do
				if child:IsA("GuiObject") then
					local parts = child:GetDescendants()
					table.insert(parts, child)
					local saved = {}
					for _, part in ipairs(parts) do
						if part:IsA("TextLabel") then
							table.insert(saved, {part, "TextTransparency", part.TextTransparency})
							part.TextTransparency = 1
						elseif part:IsA("ImageLabel") then
							table.insert(saved, {part, "ImageTransparency", part.ImageTransparency})
							part.ImageTransparency = 1
						end
						if part:IsA("GuiObject") and part.BackgroundTransparency < 1 then
							table.insert(saved, {part, "BackgroundTransparency", part.BackgroundTransparency})
							part.BackgroundTransparency = 1
						end
					end
					-- When the ring (Quad Out) gets to this part's middle
					local distance = ((child.AbsolutePosition + child.AbsoluteSize / 2 - origin) / ratio).Magnitude
					local delay = RIPPLE_TIME * (1 - math.sqrt(1 - math.min(distance / radius, 1)))
					task.delay(delay, function()
						for _, item in ipairs(saved) do
							tween(item[1], 0.4, {[item[2]] = item[3]}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
						end
					end)
				end
			end
		end

		-- Which shows: the bar (and results while there's text) with no
		-- conversation; the pill while Claude works; then the card with the bar
		-- as its bottom row
		local function refreshPanels()
			local typing = box.Text:match("%S") ~= nil
			local newMode = if ask.busy then "busy"
				elseif #ask.transcript > 0 and not typing then "answer"
				else "search" -- (typing searches, even in a conversation)
			if newMode ~= mode then
				local old = mode
				mode = newMode
				bar.Visible = mode ~= "busy"
				pill.Visible = mode == "busy"
				card.Visible = mode == "answer"
				setMerged(mode == "answer")
				if mode == "busy" then
					box:ReleaseFocus()
					pillScale.Scale = 0.6
					tween(pillScale, 0.35, {Scale = 1}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				elseif mode == "answer" then
					card.Size = UDim2.fromOffset(if ask.expanded then 680 else SPOT_WIDTH, card.Size.Y.Offset)
					card.BackgroundTransparency = 1
					tween(card, 0.3, {BackgroundTransparency = 0.03}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
					fitCard()
					if old == "busy" and not quiet then
						refocus()
					end
				end
			end
			panel.Visible = mode == "search" and typing and #open.results > 0
			setPillText(if ask.topic then ask.topic else "Working")
			box.PlaceholderText = if not open.hasKey then "Search" elseif #ask.transcript > 0 then "Ask a follow-up" else "Search or Ask"
		end
		-- (a fresh Spotlight shows an answer it's already seen without the
		-- ripple; one opened for an answer that just came in ripples)
		local shownVersion = if quiet then -1 else ask.version or 0
		ask.onChange = function()
			if spotlight ~= open then
				return
			end
			local fresh = (ask.version or 0) ~= shownVersion
			if fresh then
				paintCard()
			end
			refreshPanels()
			if fresh and mode == "answer" then
				shownVersion = ask.version or 0
				task.spawn(playRipple)
			end
		end
		stopButton.MouseButton1Down:Connect(function()
			ask.stop()
			refocus()
		end)
		closeButton.MouseButton1Down:Connect(function()
			ask.clear()
			refocus()
		end)
		expandButton.MouseButton1Down:Connect(function()
			ask.expanded = not ask.expanded
			local width = if ask.expanded then 680 else SPOT_WIDTH
			tween(card, 0.25, {Size = UDim2.fromOffset(width, card.Size.Y.Offset)})
			tween(bar, 0.25, {Size = UDim2.fromOffset(width, SPOT_HEIGHT)})
			task.delay(0.27, fitCard)
			refocus()
		end)

		local measured, measuredWidth = nil, 0
		local opened = os.clock()
		table.insert(open.connections, RunService.RenderStepped:Connect(function()
			if pill.Visible then
				-- The ring of dots: about one turn a second
				local head = (os.clock() * 1.15 % 1) * math.pi * 2
				for _, dot in ipairs(dots) do
					local behind = (head - dot.angle) % (math.pi * 2)
					local t = (1 - behind / (math.pi * 2)) ^ 1.6
					dot.frame.BackgroundTransparency = 0.72 - 0.72 * t
					local size = 3 + 2.6 * t
					dot.frame.Size = UDim2.fromOffset(size, size)
				end
			end
			if not box:IsFocused() then
				caret.Visible = false
				return
			end
			-- Width of the text up to the cursor (cached until it changes)
			local cursor = box.CursorPosition
			local before = if cursor > 0 then box.Text:sub(1, cursor - 1) else box.Text
			if before ~= measured then
				measured = before
				measuredWidth = TextService:GetTextSize(before, SPOT_TEXT_SIZE, Enum.Font.Roboto, Vector2.new(10000, 200)).X
			end
			local room = (if bar.Size.X.Offset > 0 then bar.Size.X.Offset else SPOT_WIDTH) - 2 * SPOT_TEXT_LEFT
			caret.Position = UDim2.new(0, SPOT_TEXT_LEFT + math.min(measuredWidth, room) + 0.5, 0.5, 0)
			caret.Visible = true
			-- The halo breathes gently
			local breath = math.sin((os.clock() - opened) * 3)
			halo.ImageTransparency = 0.25 + 0.1 * breath
			outerHalo.ImageTransparency = 0.78 + 0.08 * breath
		end))

		local rows = {}
		local function paintRows()
			for i, row in ipairs(rows) do
				row.BackgroundTransparency = if i == open.selected then 0 else 1
			end
		end
		local function activate(item)
			if item.ask then
				-- Asking keeps Spotlight open: the Working pill takes the bar's place
				box.Text = ""
				ask.submit(item.title)
				return
			end
			closeSpotlight()
			task.spawn(item.action)
		end
		local function showResults()
			for _, row in ipairs(rows) do
				row:Destroy()
			end
			table.clear(rows)
			open.selected = 1
			-- (In a conversation the Ask row reads "Ask a follow-up", and clearing
			-- the field brings the conversation back)
			open.results = search(box.Text, open.hasKey)
			for i, item in ipairs(open.results) do
				local row = macButton(panel, {
					Size = UDim2.new(1, 0, 0, SPOT_ROW), BackgroundColor3 = C.accent, BackgroundTransparency = 1, LayoutOrder = i, ZIndex = 3,
				})
				macCorner(row, 14)
				if item.orb then
					ask.orb(row, 24).Position = UDim2.fromOffset(10, 8)
				elseif item.tile then
					macAppTile(row, item.tile, 26).Position = UDim2.fromOffset(9, 7)
				elseif item.icon then
					macImage(row, item.icon, 20, item.iconColor or white, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0)})
				end
				macLabel(row, item.title, 15, Enum.FontWeight.Medium, white, {
					Position = UDim2.fromOffset(46, 0), Size = UDim2.new(0.62, -46, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
				})
				macLabel(row, item.kind, 12, Enum.FontWeight.Regular, white, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.new(0.38, -14, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Right, TextTransparency = 0.4, TextTruncate = Enum.TextTruncate.AtEnd,
				})
				row.MouseEnter:Connect(function()
					open.selected = i
					paintRows()
				end)
				row.MouseButton1Down:Connect(function()
					activate(item)
				end)
				rows[i] = row
			end
			paintRows()
			refreshPanels()
		end
		table.insert(open.connections, box:GetPropertyChangedSignal("Text"):Connect(showResults))
		-- Enter opens the highlighted result; Escape, or clicking away, closes
		-- (but not while Claude is working, or when the click was on the conversation)
		table.insert(open.connections, box.FocusLost:Connect(function(enterPressed)
			if enterPressed then
				local item = open.results[open.selected]
				if item then
					activate(item)
				else
					task.defer(function()
						if spotlight == open then
							box:CaptureFocus()
						end
					end)
				end
				return
			end
			task.delay(0.15, function()
				if spotlight ~= open or box:IsFocused() or ask.busy then
					return
				end
				local mouse = UserInputService:GetMouseLocation()
				if (card.Visible and pointIn(card, mouse)) or (pill.Visible and pointIn(pill, mouse)) then
					return
				end
				closeSpotlight()
			end)
		end))
		-- Up and Down move through the results
		table.insert(open.connections, UserInputService.InputBegan:Connect(function(input)
			if #open.results == 0 or not panel.Visible then
				return
			end
			if input.KeyCode == Enum.KeyCode.Down then
				open.selected = open.selected % #open.results + 1
				paintRows()
			elseif input.KeyCode == Enum.KeyCode.Up then
				open.selected = (open.selected - 2) % #open.results + 1
				paintRows()
			end
		end))
		paintCard()
		refreshPanels()
		if quiet then
			ask.onChange() -- (ripples the answer that just came in)
		end
		-- (a frame later, so the Space of Ctrl+Space doesn't land in the field)
		task.defer(function()
			if spotlight == open then
				box.Text = ""
				if not quiet then
					box:CaptureFocus()
				end
			end
		end)
	end

	function toggleSpotlight()
		if spotlight then
			closeSpotlight()
		elseif root.Visible then
			openSpotlight()
		end
	end
	connect(UserInputService.InputBegan, function(input)
		if input.KeyCode == Enum.KeyCode.Space and root.Visible
			and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
			toggleSpotlight()
		end
	end)

	-- ---------- Ask (Claude) ----------
	-- Spotlight's Ask sends the question to Claude (Anthropic's Messages API,
	-- with the user's own key from System Settings > Ask) along with tools for
	-- this desktop, so Claude can look at and use it: apps, windows, files,
	-- music and settings. While it works, a rainbow glow runs around the edges
	-- of the screen, like Siri's. (Its own function, to keep its many locals
	-- out of the desktop's.)
	do
		local function setUpAsk()
			local HttpService = game:GetService("HttpService")
			local API = "https://api.anthropic.com/v1/"
			local MAX_STEPS = 25

			-- Apple Intelligence's colors, for the orb and the edge glow
			ask.colors = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(188, 130, 243)), ColorSequenceKeypoint.new(0.2, Color3.fromRGB(245, 185, 234)),
				ColorSequenceKeypoint.new(0.4, Color3.fromRGB(141, 159, 255)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 103, 120)),
				ColorSequenceKeypoint.new(0.8, Color3.fromRGB(255, 186, 113)), ColorSequenceKeypoint.new(1, Color3.fromRGB(198, 134, 255)),
			})
			-- Claude's orb: a ball of those colors with a soft highlight.
			-- Returns it and its gradient (Spotlight spins it while Claude works).
			function ask.orb(parent, size)
				local orb = macNew("Frame", {BackgroundColor3 = white, BorderSizePixel = 0, Size = UDim2.fromOffset(size, size), Parent = parent})
				macCorner(orb, UDim.new(1, 0))
				local gradient = macNew("UIGradient", {Color = ask.colors, Rotation = 35, Parent = orb})
				local shine = macNew("Frame", {
					BackgroundColor3 = white, BackgroundTransparency = 0.5, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.38, 0.32), Size = UDim2.fromScale(0.44, 0.3), Parent = orb,
				})
				macCorner(shine, UDim.new(1, 0))
				return orb, gradient
			end

			-- ---- The rainbow edge glow ----
			-- A soft band of light just inside the screen's edges (brightest in
			-- the corners), as a white image tinted by a turning rainbow gradient
			local function edgeGlowPng()
				local size, half, radius, reach = 128, 64, 40, 60
				local rows = table.create(size)
				for y = 0, size - 1 do
					local row = table.create(size + 1)
					row[1] = "\0"
					for x = 0, size - 1 do
						-- How far inside a rounded square this pixel is
						local qx = math.abs(x + 0.5 - half) - (half - radius)
						local qy = math.abs(y + 0.5 - half) - (half - radius)
						local outside = math.sqrt(math.max(qx, 0) ^ 2 + math.max(qy, 0) ^ 2) + math.min(math.max(qx, qy), 0) - radius
						local t = math.clamp(1 + outside / reach, 0, 1)
						row[x + 2] = "\255" .. string.char(math.floor(t ^ 2.4 * 255 + 0.5))
					end
					rows[y + 1] = table.concat(row)
				end
				return macMakePng(size, size, 4, table.concat(rows)) -- 4 = gray + alpha
			end
			local function getEdgeGlow()
				local path = MACOS_FOLDER .. "/edgeglow_v1.png"
				macMadeImages.remember(path, getEdgeGlow)
				if not isfile(path) then
					ensureMacFolder()
					writefile(path, edgeGlowPng())
				end
				return macCustomAsset(path)
			end
			-- The ripple that spreads through an answer as it arrives: a soft
			-- white ring (tinted by a gradient) with a faint glow inside it
			local function ripplePng()
				local size = 128
				local rows = table.create(size)
				for y = 0, size - 1 do
					local row = table.create(size + 1)
					row[1] = "\0"
					for x = 0, size - 1 do
						local r = math.sqrt((x + 0.5 - size / 2) ^ 2 + (y + 0.5 - size / 2) ^ 2) / (size / 2)
						local ring = math.exp(-((r - 0.86) / 0.07) ^ 2)
						local inside = if r < 0.86 then 0.2 * (r / 0.86) ^ 3 else 0
						local alpha = if r < 1 then math.max(ring, inside) else 0
						row[x + 2] = "\255" .. string.char(math.floor(math.clamp(alpha, 0, 1) * 255 + 0.5))
					end
					rows[y + 1] = table.concat(row)
				end
				return macMakePng(size, size, 4, table.concat(rows)) -- 4 = gray + alpha
			end
			function ask.rippleImage()
				local path = MACOS_FOLDER .. "/ripple_v1.png"
				macMadeImages.remember(path, ask.rippleImage)
				if not isfile(path) then
					ensureMacFolder()
					writefile(path, ripplePng())
				end
				return macCustomAsset(path)
			end

			-- The same colors, deeper, so they hold up over a bright wallpaper
			local vivid = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 92, 255)), ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 120, 205)),
				ColorSequenceKeypoint.new(0.4, Color3.fromRGB(96, 128, 255)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 72, 98)),
				ColorSequenceKeypoint.new(0.8, Color3.fromRGB(255, 166, 64)), ColorSequenceKeypoint.new(1, Color3.fromRGB(178, 98, 255)),
			})
			local glow = nil
			local function buildGlow()
				local holder = macNew("Frame", {Name = "AskGlow", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 45, Parent = gui})
				local image = getEdgeGlow()
				-- {reach (fraction of the screen's height), opacity, spin (degrees a second)}
				local layers = {}
				for _, spec in ipairs({{0.095, 0.6, 30}, {0.036, 1, -44}}) do
					local label = macNew("ImageLabel", {
						BackgroundTransparency = 1, Image = image, ImageTransparency = 1, ScaleType = Enum.ScaleType.Slice,
						SliceCenter = Rect.new(63, 63, 65, 65), Size = UDim2.fromScale(1, 1), ZIndex = 45, Parent = holder,
					})
					local gradient = macNew("UIGradient", {Color = vivid, Parent = label})
					table.insert(layers, {label = label, gradient = gradient, reach = spec[1], opacity = spec[2], spin = spec[3]})
				end
				-- And a crisp line right along the edge
				local line = macNew("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2), ZIndex = 46, Parent = holder})
				local stroke = macStroke(line, white, 1, 2)
				local strokeGradient = macNew("UIGradient", {Color = vivid, Parent = stroke})
				local parts = holder:GetDescendants()
				table.insert(parts, holder)
				for _, item in ipairs(parts) do
					pcall(function()
						item.Interactable = false -- never in the way of a click
					end)
				end
				glow = {holder = holder, layers = layers, stroke = stroke, strokeGradient = strokeGradient, level = 0, target = 0}
			end
			local glowConnection = nil
			-- Fades the glow in or out
			local function setGlow(on)
				if not glow then
					local ok, err = pcall(buildGlow)
					if not ok then
						warn("[coolui] Ask glow failed: " .. tostring(err))
						return
					end
				end
				glow.target = if on then 1 else 0
				glow.holder.Visible = true
				if glowConnection then
					return
				end
				local started = os.clock()
				glowConnection = connect(RunService.RenderStepped, function(dt)
					glow.level += math.clamp(glow.target - glow.level, -dt * 2.2, dt * 2.2)
					local t = os.clock() - started
					local height = gui.AbsoluteSize.Y
					local pulse = 0.5 + 0.5 * math.sin(t * 2.3)
					for _, layer in ipairs(glow.layers) do
						-- (the image's glow is 60 pixels deep)
						layer.label.SliceScale = layer.reach * height * (0.92 + 0.08 * pulse) / 60
						layer.gradient.Rotation = (t * layer.spin) % 360
						layer.label.ImageTransparency = 1 - glow.level * layer.opacity * (0.85 + 0.15 * pulse)
					end
					glow.strokeGradient.Rotation = (t * 60) % 360
					glow.stroke.Transparency = 1 - glow.level * 0.85
					if glow.level <= 0 and glow.target == 0 then
						glow.holder.Visible = false
						glowConnection:Disconnect()
						glowConnection = nil
					end
				end)
			end

			-- ---- A rainbow ring around each window Ask is working in ----
			-- (a soft halo behind the window, a glow just inside its edge and a
			-- crisp line along it, all turning; gone when the turn ends)
			local rings = {}
			local ringConnection = nil
			local function ringFor(win)
				local ring = win.askRing
				if ring and ring.holder.Parent then
					return ring
				end
				local reach = 30
				local halo = macNew("ImageLabel", {
					Name = "AskHalo", BackgroundTransparency = 1, Image = assets.glow or "", ImageTransparency = 1,
					ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(63, 63, 65, 65), SliceScale = reach / 63,
					Position = UDim2.fromOffset(-reach, -reach), Size = UDim2.new(1, reach * 2, 1, reach * 2), ZIndex = 1, Parent = win.frame,
				})
				local holder = macNew("Frame", {Name = "AskRing", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 60, Parent = win.frame})
				local inner = macNew("ImageLabel", {
					BackgroundTransparency = 1, Image = getEdgeGlow(), ImageTransparency = 1, ScaleType = Enum.ScaleType.Slice,
					SliceCenter = Rect.new(63, 63, 65, 65), SliceScale = 18 / 60, Size = UDim2.fromScale(1, 1), ZIndex = 60, Parent = holder,
				})
				local line = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 61, Parent = holder})
				macCorner(line, D.windowRadius)
				local stroke = macStroke(line, Color3.new(1, 1, 1), 1, 2.5)
				local gradients = {}
				for _, parent in ipairs({halo, inner, stroke}) do
					table.insert(gradients, macNew("UIGradient", {Color = vivid, Parent = parent}))
				end
				for _, item in ipairs({halo, holder, inner, line}) do
					pcall(function()
						item.Interactable = false -- never in the way of a click
					end)
				end
				ring = {halo = halo, holder = holder, inner = inner, stroke = stroke, gradients = gradients, level = 0, target = 0}
				win.askRing = ring
				return ring
			end
			-- Lights a window's ring (and brings the window forward)
			function ask.workOn(win)
				if not win or win.closed then
					return
				end
				local ok, ring = pcall(ringFor, win)
				if not ok then
					warn("[coolui] Ask's window ring failed: " .. tostring(ring))
					return
				end
				ring.target = 1
				rings[win] = ring
				if ringConnection then
					return
				end
				local started = os.clock()
				ringConnection = connect(RunService.RenderStepped, function(dt)
					local t = os.clock() - started
					local pulse = 0.5 + 0.5 * math.sin(t * 2.3)
					for lit, each in pairs(rings) do
						each.level += math.clamp(each.target - each.level, -dt * 2.5, dt * 2.5)
						each.halo.ImageTransparency = 1 - each.level * 0.55 * (0.8 + 0.2 * pulse)
						each.inner.ImageTransparency = 1 - each.level * 0.45 * (0.85 + 0.15 * pulse)
						each.stroke.Transparency = 1 - each.level * 0.9
						for i, gradient in ipairs(each.gradients) do
							gradient.Rotation = (t * (if i == 1 then 36 else 64)) % 360
						end
						if (each.level <= 0 and each.target == 0) or lit.closed or not each.holder.Parent then
							each.halo:Destroy()
							each.holder:Destroy()
							lit.askRing = nil
							rings[lit] = nil
						end
					end
					if next(rings) == nil then
						ringConnection:Disconnect()
						ringConnection = nil
					end
				end)
			end
			-- Fades every ring out (the turn is over)
			function ask.doneWorking()
				for _, ring in pairs(rings) do
					ring.target = 0
				end
			end

			-- ---- Talking to Anthropic ----
			-- Text as a JSON string (bytes that aren't UTF-8 become "?")
			local escapes = {['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t"}
			local function jsonString(text)
				text = tostring(text)
				if utf8.len(text) == nil then
					text = text:gsub("[\128-\255]", "?")
				end
				return '"' .. text:gsub('[%c"\\]', function(c)
					return escapes[c] or string.format("\\u%04x", string.byte(c))
				end) .. '"'
			end
			-- Claude's replies go back into the conversation exactly as they came
			-- (thinking blocks must stay untouched), so their JSON is cut out of
			-- the response as text rather than decoded and encoded again
			local function skipString(json, i)
				i += 1
				while true do
					local at = json:find('["\\]', i)
					if not at then
						return #json + 1
					elseif json:sub(at, at) == "\\" then
						i = at + 2
					else
						return at + 1
					end
				end
			end
			local function skipValue(json, i)
				local c = json:sub(i, i)
				if c == '"' then
					return skipString(json, i)
				elseif c == "{" or c == "[" then
					local depth = 0
					while i <= #json do
						local at = json:find('[{}%[%]"]', i)
						if not at then
							return #json + 1
						end
						local ch = json:sub(at, at)
						if ch == '"' then
							i = skipString(json, at)
						else
							depth += if ch == "{" or ch == "[" then 1 else -1
							i = at + 1
							if depth == 0 then
								return i
							end
						end
					end
					return i
				end
				return json:find("[,}%]%s]", i) or #json + 1 -- a number, true, false or null
			end
			-- The raw JSON of one field of the top-level object
			local function rawField(json, key)
				local i = json:find("{", 1, true)
				if not i then
					return nil
				end
				i += 1
				while true do
					i = json:find("%S", i)
					if not i then
						return nil
					end
					local c = json:sub(i, i)
					if c == "," then
						i += 1
					elseif c ~= '"' then
						return nil
					else
						local nameEnd = skipString(json, i)
						local name = json:sub(i + 1, nameEnd - 2)
						local colon = json:find(":", nameEnd, true)
						if not colon then
							return nil
						end
						local start = json:find("%S", colon + 1)
						if not start then
							return nil
						end
						local finish = skipValue(json, start)
						if name == key then
							return json:sub(start, finish - 1)
						end
						i = finish
					end
				end
			end

			-- One request to the API; returns the decoded reply and its raw text,
			-- or nil and what went wrong (never the key)
			local function call(key, path, body)
				local send = (syn and syn.request) or http_request or request or (http and http.request)
				if not send then
					return nil, "This executor can't make web requests, so Ask can't reach Claude."
				end
				local ok, response = pcall(send, {
					Url = API .. path, Method = if body then "POST" else "GET", Body = body,
					Headers = {
						["Content-Type"] = "application/json",
						["x-api-key"] = key,
						["anthropic-version"] = "2026-10-21",
						-- lets Anthropic rerun a declined request on a fallback model
						["anthropic-beta"] = "server-side-fallback-2026-07-01",
					},
				})
				if not ok or type(response) ~= "table" then
					return nil, "Couldn't reach Claude. Check your connection and try again."
				end
				local decodedOk, decoded = pcall(HttpService.JSONDecode, HttpService, response.Body or "")
				if not decodedOk then
					decoded = nil
				end
				local status = tonumber(response.StatusCode) or 0
				if status ~= 200 then
					local detail = if type(decoded) == "table" and type(decoded.error) == "table" then tostring(decoded.error.message or "") else ""
					if status == 401 then
						return nil, "Anthropic didn't accept the API key. Check it in System Settings > Ask.", status
					elseif status == 429 then
						return nil, "Too many requests just now. Try again in a moment."
					elseif status >= 500 then
						return nil, "Claude is busy right now. Try again in a moment."
					end
					return nil, string.format("Claude couldn't answer (%d)%s", status, if detail ~= "" then ": " .. detail else ".")
				end
				if type(decoded) ~= "table" then
					return nil, "Claude's reply couldn't be read."
				end
				return decoded, response.Body
			end

			-- Whether a key works, from Anthropic's model list (free to ask)
			function ask.checkKey(key)
				local reply, problem, status = call(key, "models?limit=1", nil)
				if status == 401 then
					problem = "Anthropic didn't accept that key. Check you copied all of it."
				end
				return reply ~= nil, problem
			end

			-- ---- What Claude can do ----
			local appNames = {trash = "the Trash", about = "About This Mac"}
			for _, app in ipairs(MAC_APPS) do
				appNames[app.id] = app.name
			end
			local TOOLS = [==[[
{"name":"get_desktop_state","description":"What's on the screen now: the open windows (front first, with the ids window_action takes), the focused one, Light or Dark appearance, the background, Wi-Fi and ping, what Music is playing, the time and the screen size.","input_schema":{"type":"object","properties":{}}},
{"name":"open_app","description":"Opens an app, or brings it to the front if it's already open. trash opens the Trash in Finder; about opens About This Mac. safari is a real web browser (it needs the PC helper running on the user's PC); give it a url to open a page or a search.","input_schema":{"type":"object","properties":{"app":{"type":"string","enum":["finder","notes","chat","terminal","music","lyrics","youtube","safari","timer","settings","trash","about"]},"settings_pane":{"type":"string","enum":["Wi-Fi","Battery","General","Appearance","Wallpaper","Roblox","Ask","About"],"description":"For settings: which pane to show."},"url":{"type":"string","description":"For safari: a web address, or words to search for."}},"required":["app"]}},
{"name":"window_action","description":"Focuses, closes, minimizes, restores (un-minimizes) or zooms a window. Window ids come from get_desktop_state.","input_schema":{"type":"object","properties":{"window_id":{"type":"integer"},"action":{"type":"string","enum":["focus","close","minimize","restore","zoom"]}},"required":["window_id","action"]}},
{"name":"list_folder","description":"Lists a folder in the workspace (what Finder shows). Paths are relative to the workspace with forward slashes; an empty path is the workspace itself.","input_schema":{"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}},
{"name":"search_files","description":"Finds files and folders in the workspace (a few levels deep) whose names contain the text.","input_schema":{"type":"object","properties":{"query":{"type":"string"}},"required":["query"]}},
{"name":"read_file","description":"Reads a text file in the workspace (up to 30,000 characters).","input_schema":{"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}},
{"name":"write_file","description":"Writes a text file in the workspace, making it (and its folders) if needed. overwrite replaces what's in the file, so only overwrite an existing file when the user asked for that; append adds to the end.","input_schema":{"type":"object","properties":{"path":{"type":"string"},"content":{"type":"string"},"mode":{"type":"string","enum":["overwrite","append"]}},"required":["path","content","mode"]}},
{"name":"open_file","description":"Opens a file or folder in the app that shows it: text in Notes, images in Preview, audio in Music, folders in Finder.","input_schema":{"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}},
{"name":"music","description":"Controls the Music app, opening it if needed: play (a song or a whole category whose name contains song, or carry on), pause, next, previous, or status. Returns what's playing, the categories and every song.","input_schema":{"type":"object","properties":{"command":{"type":"string","enum":["play","pause","next","previous","status"]},"song":{"type":"string","description":"For play: part of a song's name, or a category's (like lofi) to play all of it."}},"required":["command"]}},
{"name":"change_setting","description":"Changes a setting. appearance: light or dark. background: wallpaper (the Tahoe wallpaper) or scene (the live 3D game world behind the desktop). wifi: on or off (off shows Ethernet). startup_screen: on or off (the Apple logo screen when macOS loads). hide_roblox_buttons: on hides Roblox's own menu, chat and voice buttons in the top-left corner while macOS is up (Esc still opens Roblox's menu), off brings them back. listening_images: on or off (the pictures behind the lyrics in Music and Masters). youtube_quality: auto, 576, 432, 360 or 270 (the YouTube app's picture size, from the next video). music_style: macos (the Music app), masters (the Masters player in the Music window) or masters_lyrics (Music with Masters' lyrics view). free_auto_sync_prompt: on (the default: you ask the user before every Auto-Sync) or off (Auto-Syncs within Groq's free limits go ahead without asking; the user confirms turning it off in a prompt with a 5-second wait). Switch it back on whenever the user wants; only turn it off when they ask.","input_schema":{"type":"object","properties":{"setting":{"type":"string","enum":["appearance","background","wifi","startup_screen","hide_roblox_buttons","listening_images","youtube_quality","music_style","free_auto_sync_prompt"]},"value":{"type":"string","enum":["light","dark","wallpaper","scene","on","off","auto","576","432","360","270","macos","masters","masters_lyrics"]}},"required":["setting","value"]}},
{"name":"widgets","description":"The desktop's widgets: list them, add one (kind clock or batteries, size small or medium; it goes in the first free spot), remove one (index from list), or edit (opens the Edit Widgets gallery for the user).","input_schema":{"type":"object","properties":{"action":{"type":"string","enum":["list","add","remove","edit"]},"kind":{"type":"string","enum":["clock","batteries"]},"size":{"type":"string","enum":["small","medium"]},"index":{"type":"integer"}},"required":["action"]}},
{"name":"file_action","description":"Works with files and folders in the workspace, like Finder: make_folder (path: the new folder), move (path to the folder or path `to`), rename (path, to: the new name), duplicate (path), trash (path: into the Trash, where put_back can bring it back), put_back (path: something in the Trash, as list_folder shows it under coolui_assets/Trash), empty_trash (shows the user the Empty Trash confirmation; they can cancel; it can't be undone). The desktop shows the workspace's Desktop folder.","input_schema":{"type":"object","properties":{"action":{"type":"string","enum":["make_folder","move","rename","duplicate","trash","put_back","empty_trash"]},"path":{"type":"string"},"to":{"type":"string"}},"required":["action"]}},
{"name":"chat","description":"The game's chat, as the Chat app shows it. read: the latest messages in a channel (server, team, global, or a player's name for your whispers with them). send: posts text as the user, only after they allow it in a permission prompt that shows the exact message and where it goes (they can say no); to a player's name it's a private whisper. Roblox's chat filter and rules apply. Only send when the user asked you to.","input_schema":{"type":"object","properties":{"action":{"type":"string","enum":["read","send"]},"channel":{"type":"string","description":"server (default), team, global, or a player's username or display name."},"text":{"type":"string","description":"For send."}},"required":["action"]}},
{"name":"system_action","description":"Locks the screen, or shows the user the confirmation for Sleep, Restart or Shut Down (they can cancel). If it goes ahead, that's the end of your turn.","input_schema":{"type":"object","properties":{"action":{"type":"string","enum":["lock_screen","sleep","restart","shut_down"]}},"required":["action"]}},
{"name":"copy_to_clipboard","description":"Puts text on the user's clipboard.","input_schema":{"type":"object","properties":{"text":{"type":"string"}},"required":["text"]}},
{"name":"start_timer","description":"Starts a countdown in the Timer app. When it's done the user hears a chime and sees a banner.","input_schema":{"type":"object","properties":{"seconds":{"type":"integer","description":"How long, in seconds (1 to 86399)."}},"required":["seconds"]}},
{"name":"youtube","description":"Opens the YouTube app on a search or a YouTube link. With play true it plays the top result (or the link). kind picks videos, Shorts or live streams. Watching needs the PC helper (macos_helper.py) running on the user's PC; if it isn't, the app shows how to start it.","input_schema":{"type":"object","properties":{"query":{"type":"string","description":"What to search for, or a YouTube link."},"kind":{"type":"string","enum":["video","shorts","live"]},"play":{"type":"boolean"}},"required":["query"]}},
{"name":"get_batteries","description":"The charge of the PC's battery and of its wireless devices (headphones, mice, keyboards, controllers over Bluetooth or a USB receiver like Logitech's LIGHTSPEED), as the PC helper reads them, with hours left when the device says. Needs the PC helper running; Logitech devices also need Logitech G HUB running.","input_schema":{"type":"object","properties":{}}},
{"name":"youtube_download","description":"Downloads a YouTube video onto the user's PC through the PC helper, into the YouTube app's Downloads (its library), where it then plays from the PC. query: a YouTube link, or words to search for (the top video is downloaded). It waits up to about 45 seconds; a longer download carries on by itself. open_downloads true shows the YouTube app on its Downloads tab. Needs the PC helper running.","input_schema":{"type":"object","properties":{"query":{"type":"string"},"open_downloads":{"type":"boolean"}},"required":["query"]}},
{"name":"run_terminal","description":"Runs a line in the Terminal app, only after the user allows it in a permission prompt that shows them exactly what will run (they can say no). Terminal's commands are ls, cd, pwd, cat, echo, date, whoami, open and neofetch; anything else runs as Luau in the executor, with the game's API and the executor's functions. Use it only when no other tool can do what the user asked, and keep the code short and readable. Returns what it printed (it waits up to 15 seconds).","input_schema":{"type":"object","properties":{"code":{"type":"string","description":"A Terminal command, or Luau (it can span lines)."},"reason":{"type":"string","description":"Shown in the prompt after \"to\": what running it does for the user, like \"count the parts in the game\"."}},"required":["code","reason"]}},
{"name":"lyric_studio","description":"Works in Lyric Studio (opening it if needed), the app where songs in Music get synced lyrics and covers. status: the open song, its lyric lines with their times, its covers, whether it was cleaned up, and every song. open_song: opens a song (song: part of its name). clean_up: has Claude Sonnet 5.5 fix the open song's lines (one sung phrase a line, misheard words fixed, the timing kept); note says anything else to fix. It costs the user a few cents and also marks instrumental breaks (••• in Music). Lyric Studio saves changes by itself a moment later; the user can press Undo Clean Up, or Revert for the lyrics from when the song was opened. save: saves the open song's lyrics right away (changes also save themselves within a couple of seconds), so Music shows them. find_covers: looks up covers online (query, or else the song's title and artist) and shows them in Lyric Studio for the user to choose from: source albums (the default) searches album covers on iTunes and Deezer, source web searches pictures on the whole web (for songs with no album, like ones from YouTube or Roblox, or when the user asks for a picture of something); target category sets the category's cover instead of the song's (category: its name, else the open song's). source youtube shows YouTube videos' thumbnails (query: a link, or words to search for). It returns once the user saves a cover or closes the panel (or after 3 minutes, leaving the panel open for them). publish: shows the user Lyric Studio's Upload panel for the open song (its audio, lyrics and covers go to the public macOS in Roblox repo on GitHub, for everyone); nothing is uploaded unless the user presses Upload there, and only the repo's owner can. set_cover: saves a picture you chose as the open song's cover (or with image listening its listening image; target category for the category's) without the user having to pick: url (a picture's web address) or youtube (a YouTube link, or words to find a video: its thumbnail). Use it when the user names the picture they want, like a video's thumbnail; use find_covers when they want to choose. auto_sync: Auto-Syncs the open song (Groq's Whisper writes and times its lines, replacing them); the user first allows it in a prompt, since it uses their Groq account. add_sound: adds a Roblox sound to Music as a song (sound_id: its id or link; category defaults to the sound's genre, title and artist to Roblox's) and opens it. undo_clean_up: puts back the lines from before Clean Up. revert: asks the user to confirm going back to the lyrics from when the song was opened.","input_schema":{"type":"object","properties":{"action":{"type":"string","enum":["status","open_song","clean_up","save","find_covers","publish","set_cover","auto_sync","add_sound","undo_clean_up","revert"]},"song":{"type":"string","description":"For open_song."},"note":{"type":"string","description":"For clean_up: what else to fix, like a name the singer says."},"query":{"type":"string","description":"For find_covers: what to search for."},"target":{"type":"string","enum":["song","category"],"description":"For find_covers."},"source":{"type":"string","enum":["albums","web","youtube"],"description":"For find_covers: album covers (the default for covers), any picture on the web (the default for listening images), or YouTube videos' thumbnails."},"url":{"type":"string","description":"For set_cover: a picture's web address."},"youtube":{"type":"string","description":"For set_cover: a YouTube link, or words to find a video; its thumbnail is used."},"sound_id":{"type":"string","description":"For add_sound: the sound's id or link."},"title":{"type":"string","description":"For add_sound (default: Roblox's)."},"artist":{"type":"string","description":"For add_sound (default: Roblox's)."},"image":{"type":"string","enum":["cover","listening"],"description":"For find_covers: the cover (default; the square picture in lists and the player) or the listening image (any shape, shown behind the lyrics while the song plays)."},"category":{"type":"string","description":"For find_covers or set_cover with target category; for add_sound, the category to put it in."}},"required":["action"]}}
]]==]
			-- What the panel says while each tool runs
			local working = {
				get_desktop_state = "Looking at the desktop…", open_app = "Opening an app…", window_action = "Arranging windows…",
				list_folder = "Looking through files…", search_files = "Searching files…", read_file = "Reading a file…",
				write_file = "Writing a file…", open_file = "Opening a file…", music = "Using Music…",
				change_setting = "Changing a setting…", system_action = "Waiting for you…", copy_to_clipboard = "Copying…",
				youtube = "Opening YouTube…", start_timer = "Setting a timer…",
				get_batteries = "Checking batteries…", youtube_download = "Downloading from YouTube…", run_terminal = "Waiting for you…",
				lyric_studio = function(input)
					local action = type(input) == "table" and input.action
					return if action == "clean_up" then "Cleaning up the lyrics…"
						elseif action == "find_covers" or action == "publish" or action == "revert" or action == "auto_sync" then "Waiting for you in Lyric Studio…"
						elseif action == "set_cover" then "Saving the picture…"
						elseif action == "add_sound" then "Adding the sound…"
						else "Using Lyric Studio…"
				end,
				widgets = "Arranging widgets…", file_action = "Working with files…",
				chat = function(input)
					return if type(input) == "table" and input.action == "send" then "Waiting for you…" else "Reading the chat…"
				end,
			}

			local function systemPrompt(useTools, useWeb)
				local now = DateTime.now():FormatLocalTime("dddd, MMMM D, YYYY h:mm A", "en-us")
				return table.concat({
					"You are Claude, built into \"macOS in Roblox\": a recreation of macOS Tahoe that runs as a script inside the Roblox game \""
						.. macGameName() .. "\". The user opened you from Spotlight's Ask. It's " .. now .. ". The user is "
						.. player.DisplayName .. " (@" .. player.Name .. ").",
					"",
					if useTools then "You can see and use this macOS with your tools: open apps (Finder, Notes, Chat, Terminal, Music, Lyric Studio, YouTube, Timer, System Settings), play YouTube videos, Shorts and live streams, download YouTube videos to the user's PC (they show in the YouTube app's Downloads), check the battery of the PC and of its wireless devices (headphones, mice, keyboards), set timers, arrange windows, list, search, read, write and open files in the executor's workspace folder (what Finder shows), play music, work on songs' lyrics and covers in Lyric Studio, change settings (including hiding Roblox's own buttons and Music's style), add and remove widgets, read the game's chat and copy text. When the user asks you to do something on the computer, do it with the tools, then say briefly what you did. For questions you can answer yourself, just answer."
						.. "\n\nTerminal: run_terminal runs a command or Luau in the Terminal app, but each time the user first sees a permission prompt with the exact code and can say no. Use it only when none of your other tools can do what they asked, keep the code short and easy to read, and give a plain reason. If they don't allow it, don't try again in another way unless they ask."
						.. "\n\nLyric Studio: when the user asks you to fix or clean up a song's lyrics (or says the lines look wrong), use lyric_studio: status shows the open song's lines, clean_up fixes them, and the result saves itself (Lyric Studio autosaves; the user can press Undo Clean Up or Revert if they don't like it). Lines that run two sung phrases together, split a phrase in the middle, or have misheard words need a clean up; Auto-Sync's lines (straight from Whisper) always do. For covers, find_covers lets the user pick one (it waits for them); when they name the picture they want (a YouTube video's thumbnail, say), set_cover saves it straight away. Songs that aren't on an album (from YouTube or Roblox, say) need source web. publish uploads to the public GitHub repo for everyone, so only use it when the user asks to publish or upload; they confirm in Lyric Studio's Upload panel. auto_sync makes a song's lyrics after the user allows it in a prompt (it uses their Groq account), add_sound adds a Roblox sound to Music by its id, and undo_clean_up or revert put lyrics back."
						.. "\n\nAlso: widgets adds or removes the desktop's Clock and Batteries widgets; file_action makes folders and moves, renames, duplicates or trashes files (Empty Trash asks the user); chat reads the game's chat, and sends a message only after the user allows it in a prompt that shows the exact text."
						else "The user has turned off your access to the desktop, so you can only answer.",
					"",
					if useWeb then "You can search the web for anything current or that you're unsure of; the card shows the sites you cite." else "You can't search the web.",
					"",
					"Your reply shows in a card under the Spotlight bar. Start with a direct answer in a short paragraph. When a list helps, follow it with a short \"# \" heading and a few \"- \" bullets that each start with a **bold** term. **Bold**, `code` and links work (links show underlined but can't be clicked); tables and images don't. Keep it brief: the card is small.",
					"",
					"Good to know: Notes saves to coolui_assets/Notes.txt. Songs are the audio files in coolui_music, sorted into categories: each folder in it is one (they can nest), with an info.json for its title, image and description. Sleep, Restart and Shut Down always ask the user first. You can't see the 3D game itself, only this desktop.",
				}, "\n")
			end

			-- Windows get small ids for Claude, the first time it sees them
			local nextWindowId = 0
			local function windowId(win)
				if not win.askId then
					nextWindowId += 1
					win.askId = nextWindowId
				end
				return win.askId
			end
			local function musicWindow()
				for i = #windows, 1, -1 do
					local win = windows[i]
					if win.app == "music" and not win.closed and win.control then
						return win
					end
				end
				return nil
			end
			local function lyricsWindow()
				for i = #windows, 1, -1 do
					local win = windows[i]
					if win.app == "lyrics" and not win.closed and win.lyrics then
						return win
					end
				end
				return nil
			end
			local function fileName(path)
				return path:match("([^/]+)$") or path
			end
			-- A workspace path, tidied; nothing outside the workspace, and never the key
			local function cleanPath(path)
				path = tostring(path or ""):gsub("\\", "/"):gsub("^%./", ""):gsub("^/+", ""):gsub("/+$", "")
				for part in path:gmatch("[^/]+") do
					if part == ".." then
						error("Paths can't leave the workspace.", 0)
					end
				end
				if path:lower() == macClaudeKey.file:lower() then
					error("That file holds the user's API key, so it's off limits.", 0)
				end
				-- (and every other key or token macOS keeps: Groq's, GitHub's)
				local lower = path:lower()
				if lower:sub(1, #MACOS_FOLDER + 1) == MACOS_FOLDER:lower() .. "/" and (lower:find("api_key", 1, true) or lower:find("token", 1, true)) then
					error("That file holds one of the user's keys, so it's off limits.", 0)
				end
				return path
			end

			-- The wireless devices the PC helper sees, with their charge, in a line
			local function deviceBatteries()
				local status = macHelper.status
				if not status then
					return "unknown (the PC helper isn't running)"
				elseif type(status.devices) ~= "table" then
					return "unknown (the PC helper is an old version; the new macos_helper.py reads them)"
				elseif #status.devices == 0 then
					return "none with a battery (Logitech devices need Logitech G HUB running)"
				end
				local parts = {}
				for _, device in ipairs(status.devices) do
					local hours = tonumber(device.hours_left)
					table.insert(parts, string.format("%s (%s, %s): %d%%%s%s", tostring(device.name), tostring(device.kind or "device"),
						tostring(device.via or "wireless"), tonumber(device.percent) or 0, if device.charging then ", charging" else "",
						if hours and not device.charging then ", about " .. math.round(hours) .. " h left" else ""))
				end
				return table.concat(parts, "; ")
			end

			-- A permission prompt's icon, like macOS's: the app Ask wants to use,
			-- with Ask's orb on its corner
			local function permissionIcon(appId)
				return function(panel)
					local holder = macNew("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(60, 56), LayoutOrder = 1, Parent = panel})
					for _, app in ipairs(MAC_APPS) do
						if app.id == appId then
							macAppTile(holder, app, 52)
						end
					end
					local orb = ask.orb(holder, 26)
					orb.AnchorPoint = Vector2.new(1, 1)
					orb.Position = UDim2.fromScale(1, 1)
				end
			end
			-- Tells Spotlight's pill something changed (the status, the topic)
			local function changedNow()
				if ask.onChange then
					task.spawn(ask.onChange)
				end
			end

			local function desktopState()
				local out = {}
				local network = macReadNetwork()
				local screen = gui.AbsoluteSize
				table.insert(out, "Time: " .. DateTime.now():FormatLocalTime("dddd, MMMM D, YYYY h:mm A", "en-us"))
				table.insert(out, "Appearance: " .. appearance .. "; background: " .. (if session.mode == "scene" then "the 3D scene" else "the wallpaper"))
				table.insert(out, "Network: " .. (if network.real then "the PC's own (from the PC helper): " else "pretend (the PC helper isn't running): ")
					.. (if not network.connected then "not connected" elseif network.wifiOn then "Wi-Fi \"" .. macNetworkName(network) .. "\"" .. (if network.signal then ", " .. network.signal .. "% signal" else "") else "Ethernet")
					.. "; ping to the game server: " .. (if network.ping then network.ping .. " ms" else "unknown"))
				local battery = macHelper.battery()
				table.insert(out, "Battery: " .. (if battery == nil then "unknown (the PC helper isn't running)" elseif battery == false then "none (the PC has no battery)"
					else battery.percent .. "%" .. (if battery.charging then ", charging" elseif battery.plugged then ", plugged in" else ", on battery")
						.. (if battery.minutes_left then string.format(", %d:%02d left", battery.minutes_left // 60, battery.minutes_left % 60) else "")))
				table.insert(out, "Wireless devices: " .. deviceBatteries())
				table.insert(out, string.format("Screen: %d x %d pixels", screen.X, screen.Y))
				local music = musicWindow()
				local status = if music then music.control("status") else nil
				table.insert(out, "Music: " .. (if status and status.track then (if status.playing then "playing \"" else "paused on \"") .. status.track .. "\"" else "not playing"))
				local studio = lyricsWindow()
				if studio then
					local ok, brief = pcall(studio.lyrics.brief)
					table.insert(out, "Lyric Studio: " .. (if ok then brief else "open"))
				end
				local listed = 0
				for i = #windows, 1, -1 do
					local win = windows[i]
					if not win.closed then
						if listed == 0 then
							table.insert(out, "Windows, front first:")
						end
						listed += 1
						table.insert(out, string.format("- id %d: %s, \"%s\"%s%s", windowId(win), appNames[win.app] or MAC_APP_NAMES[win.app] or win.app,
							win.title or "", if win.minimized then " (minimized)" else "", if win == frontWindow and not win.minimized then " (focused)" else ""))
					end
				end
				if listed == 0 then
					table.insert(out, "Windows: none open")
				end
				return table.concat(out, "\n")
			end

			-- Runs one tool; returns the result for Claude and a line for the panel
			local function runTool(name, input)
				input = if type(input) == "table" then input else {}
				if name == "get_desktop_state" then
					return desktopState(), "Looked at the desktop"
				elseif name == "open_app" then
					local app = tostring(input.app)
					if not appNames[app] then
						error("There's no app called " .. app, 0)
					end
					local pane = if app == "settings" and type(input.settings_pane) == "string" then input.settings_pane else nil
					local url = if app == "safari" and type(input.url) == "string" and input.url:match("%S") then input.url else nil
					openApp(app, if pane then {pane = pane} elseif url then {url = url} else nil)
					local label = if pane then "System Settings > " .. pane elseif url then "Safari on " .. url else appNames[app]
					return "Opened " .. label, "Opened " .. label
				elseif name == "window_action" then
					local id = tonumber(input.window_id)
					local win = nil
					for _, candidate in ipairs(windows) do
						if not candidate.closed and candidate.askId == id then
							win = candidate
						end
					end
					if not win then
						error("No open window has id " .. tostring(input.window_id) .. ". get_desktop_state lists them.", 0)
					end
					local action = input.action
					local verbs = {focus = "Brought forward", close = "Closed", minimize = "Minimized", restore = "Restored", zoom = "Zoomed"}
					if not verbs[action] then
						error("Unknown window action: " .. tostring(action), 0)
					end
					if action == "focus" or action == "restore" then
						if win.minimized then
							win.restore()
						else
							focusWindow(win)
						end
					elseif action == "close" then
						win.close()
					elseif action == "minimize" then
						if not win.minimized then
							win.minimize()
						end
					else
						win.zoom()
					end
					local title = if win.title ~= "" then win.title else appNames[win.app] or win.app
					return verbs[action] .. " \"" .. title .. "\"", verbs[action] .. " " .. title
				elseif name == "list_folder" then
					local path = cleanPath(input.path)
					if path ~= "" and not isfolder(path) then
						error("There's no folder at \"" .. path .. "\"", 0)
					end
					local entries = macListFolder(path)
					local out = {}
					for i, entry in ipairs(entries) do
						if i > 300 then
							table.insert(out, "… and " .. (#entries - 300) .. " more")
							break
						end
						table.insert(out, (if entry.folder then "[folder] " else "") .. entry.path)
					end
					return if #out == 0 then "(empty)" else table.concat(out, "\n"), "Looked in " .. (if path == "" then "the workspace" else fileName(path))
				elseif name == "search_files" then
					local query = tostring(input.query or ""):lower()
					if query == "" then
						error("Give some text to search for", 0)
					end
					if not fileIndex or os.clock() - indexedAt > 30 then
						indexFiles()
					end
					while indexing do
						task.wait()
					end
					local out = {}
					for _, entry in ipairs(fileIndex or {}) do
						if entry.name:lower():find(query, 1, true) then
							table.insert(out, (if entry.folder then "[folder] " else "") .. entry.path)
							if #out >= 40 then
								break
							end
						end
					end
					return if #out == 0 then "Nothing found" else table.concat(out, "\n"), "Searched for “" .. tostring(input.query) .. "”"
				elseif name == "read_file" then
					local path = cleanPath(input.path)
					if not isfile(path) then
						error("There's no file at \"" .. path .. "\"", 0)
					end
					local text = readfile(path)
					local length = utf8.len(text)
					if length == nil then
						error(string.format("\"%s\" isn't a text file (%d bytes)", path, #text), 0)
					end
					if length > 30000 then
						text = text:sub(1, utf8.offset(text, 30001) - 1) .. string.format("\n[…cut off here: the file has %d characters]", length)
					end
					return text, "Read " .. fileName(path)
				elseif name == "write_file" then
					local path = cleanPath(input.path)
					if path == "" or isfolder(path) then
						error("Give the path of a file", 0)
					end
					if path:lower() == MAC_SETTINGS_FILE:lower() then
						error("That's macOS's own settings file; use change_setting instead.", 0)
					end
					local folder = nil
					for part in path:gmatch("([^/]+)/") do
						folder = if folder then folder .. "/" .. part else part
						if not isfolder(folder) then
							makefolder(folder)
						end
					end
					local content = tostring(input.content or "")
					local appending = input.mode == "append" and isfile(path)
					writefile(path, if appending then readfile(path) .. content else content)
					return string.format("Saved %s (%d characters %s)", path, utf8.len(content) or #content, if appending then "added" else "in all"),
						(if appending then "Added to " else "Wrote ") .. fileName(path)
				elseif name == "open_file" then
					local path = cleanPath(input.path)
					local isFolder = path == "" or isfolder(path)
					if not isFolder and not isfile(path) then
						error("There's nothing at \"" .. path .. "\"", 0)
					end
					openFile({path = path, name = fileName(path), folder = isFolder})
					return "Opened " .. (if path == "" then "the workspace" else path), "Opened " .. (if path == "" then "the workspace" else fileName(path))
				elseif name == "music" then
					local command = tostring(input.command)
					local win = musicWindow()
					if not win then
						if command == "pause" or command == "status" then
							return "Music isn't open, so nothing is playing.", "Checked Music"
						end
						openApp("music")
						win = musicWindow()
					end
					if not win then
						error("Music didn't open", 0)
					end
					ask.workOn(win)
					local status, problem = win.control(command, input.song)
					if not status then
						error(problem, 0)
					end
					local songs = if #status.songs > 0 then table.concat(status.songs, ", ") else "none (put mp3 files in coolui_music or its category folders)"
					local now = if status.track then (if status.playing then "Playing \"" else "Paused on \"") .. status.track .. "\"" else "Not playing"
					if status.categories and #status.categories > 0 then
						songs = songs .. "\nCategories: " .. table.concat(status.categories, ", ")
					end
					local line = if command == "pause" then "Paused Music"
						elseif command == "status" then "Checked Music"
						elseif status.track then "Playing “" .. status.track .. "”"
						else "Opened Music"
					return now .. "\nSongs: " .. songs, line
				elseif name == "change_setting" then
					local setting, value = input.setting, input.value
					if setting == "appearance" and (value == "light" or value == "dark") then
						desktop.setAppearance(value)
						return "Appearance is now " .. value, "Switched to " .. (if value == "dark" then "Dark" else "Light") .. " Mode"
					elseif setting == "background" and (value == "wallpaper" or value == "scene") then
						if session.mode ~= value then
							session.setBackground(value, true)
						end
						local label = if value == "scene" then "the 3D scene" else "the wallpaper"
						return "The background is now " .. label, "Switched the background to " .. label
					elseif setting == "wifi" and (value == "on" or value == "off") then
						macSetWifi(value == "on")
						return "Wi-Fi is now " .. value, "Turned Wi-Fi " .. value
					elseif setting == "startup_screen" and (value == "on" or value == "off") then
						macSettings.startupScreen = value == "on"
						saveMacSettings()
						return "The startup screen is now " .. value, "Turned the startup screen " .. value
					elseif setting == "hide_roblox_buttons" and (value == "on" or value == "off") then
						setRobloxButtonsHidden(value == "on")
						return if value == "on" then "Roblox's buttons are hidden (Esc still opens Roblox's menu)." else "Roblox's buttons are back.",
							if value == "on" then "Hid Roblox's buttons" else "Showed Roblox's buttons"
					elseif setting == "listening_images" and (value == "on" or value == "off") then
						-- (Music's own switch: its lyrics and Masters' Now Playing follow it)
						local bridge = macMasters.bridge()
						if bridge.setListening then
							bridge.setListening(value == "on")
						else
							macSettings.listeningImages = value == "on"
							saveMacSettings()
						end
						return "Listening images are now " .. value, "Turned listening images " .. value
					elseif setting == "youtube_quality" then
						local quality = if value == "auto" then "auto" else tonumber(value)
						if quality == "auto" or table.find({576, 432, 360, 270}, quality) then
							macSettings.youtubeQuality = quality
							saveMacSettings()
							local label = if quality == "auto" then "Auto" else quality .. "p"
							return "YouTube's picture is now " .. label .. " (from the next video).", "Set YouTube to " .. label
						end
					elseif setting == "free_auto_sync_prompt" and (value == "on" or value == "off") then
						-- On (the prompt before every Auto-Sync, the default) is the safe
						-- way, so Claude can switch it back on by itself. Off lets free
						-- ones go ahead unseen, so the user confirms that in a prompt whose
						-- Allow only works after 5 seconds.
						if value == "on" then
							macSettings.autoSyncSkipFree = false
							saveMacSettings()
							return "Ask now asks before every Auto-Sync again.", "Turned the Auto-Sync prompt back on"
						end
						if macSettings.autoSyncSkipFree == true then
							return "It's already off: free Auto-Syncs go ahead without asking.", "Auto-Sync prompt: already off"
						end
						closeSpotlight()
						local allowed = showAlert({
							icon = permissionIcon("settings"), width = 340, noReturn = true, holdSeconds = 5,
							title = "“Ask” would like to stop asking before free Auto-Syncs.",
							message = "Auto-Syncs that fit in Groq's free limits would then run without a prompt, so you wouldn't see first how much of your hourly and daily limit is left.\n\n" .. macGroqUsage.text(),
							note = "You can turn the prompt back on in System Settings > Ask, or ask Claude to. Leave it on if your Groq key is on a paid plan.",
							cancel = "Don't Allow", confirm = "Allow",
						})
						if not allowed then
							return "The user kept the prompt, so Ask still asks before every Auto-Sync.", "Auto-Sync prompt: kept"
						end
						macSettings.autoSyncSkipFree = true
						saveMacSettings()
						return "Free Auto-Syncs now go ahead without asking (ones that may pass a free limit still ask).", "Turned off the prompt for free Auto-Syncs"
					elseif setting == "music_style" and (value == "macos" or value == "masters" or value == "masters_lyrics") then
						-- (Music's style switch, when Music is open; else how it opens next)
						local labels = {macos = "macOS", masters = "Masters", masters_lyrics = "Masters lyrics"}
						local win = musicWindow()
						if win then
							local status, problem = win.control("style", value)
							if not status then
								error(problem, 0)
							end
						else
							macSettings.musicMode = value
							saveMacSettings()
						end
						return "Music's style is now " .. labels[value] .. (if win then "." else " (Music opens that way)."), "Set Music to " .. labels[value]
					end
					error("Can't set " .. tostring(setting) .. " to " .. tostring(value), 0)
				elseif name == "system_action" then
					local action = input.action
					if action == "lock_screen" then
						ask.endTurn = true
						closeSpotlight()
						finish("lock")
						return "The screen is locked.", "Locked the screen"
					end
					local confirmations = {sleep = confirmSleep, restart = confirmRestart, shut_down = confirmShutDown}
					local labels = {sleep = "Sleep", restart = "Restart", shut_down = "Shut Down"}
					if not confirmations[action] then
						error("Unknown action: " .. tostring(action), 0)
					end
					-- The alert sits under Spotlight, so Spotlight gets out of the way
					closeSpotlight()
					confirmations[action]()
					if pendingAction then
						ask.endTurn = true
						return "The user confirmed " .. labels[action] .. ".", labels[action] .. ": confirmed"
					end
					return "The user cancelled " .. labels[action] .. ".", labels[action] .. ": cancelled"
				elseif name == "copy_to_clipboard" then
					setclipboard(tostring(input.text or ""))
					return "Copied.", "Copied to the clipboard"
				elseif name == "start_timer" then
					local seconds = math.floor(tonumber(input.seconds) or 0)
					if seconds < 1 or seconds > 86399 then
						error("Give between 1 and 86399 seconds", 0)
					end
					openApp("timer", {seconds = seconds})
					local h, m, sec = seconds // 3600, seconds // 60 % 60, seconds % 60
					local label = (if h > 0 then h .. "h " else "") .. (if m > 0 then m .. "m " else "") .. (if sec > 0 then sec .. "s" else "")
					return "Started a " .. label:match("^%s*(.-)%s*$") .. " timer.", "Set a " .. label:match("^%s*(.-)%s*$") .. " timer"
				elseif name == "youtube" then
					local query = tostring(input.query or "")
					if not query:match("%S") then
						error("Give something to search for, or a link", 0)
					end
					local kind = if input.kind == "shorts" or input.kind == "live" then input.kind else "video"
					openApp("youtube", {query = query, kind = kind, autoplay = input.play == true})
					return "Opened YouTube on “" .. query .. "”" .. (if input.play == true then " and started the top result (if the helper is running)." else "."),
						(if input.play == true then "Playing “" else "Searched YouTube for “") .. query .. "”"
				elseif name == "widgets" then
					local action = input.action
					local function describe()
						local out = {}
						for i, widget in ipairs(desktopWidgets.list()) do
							table.insert(out, string.format("%d: %s, %s", i, widget.record.kind, widget.record.size))
						end
						return if #out == 0 then "No widgets on the desktop." else "Widgets (index: kind, size): " .. table.concat(out, "; ")
					end
					if action == "list" then
						return describe(), "Looked at the widgets"
					elseif action == "add" then
						local kind = if input.kind == "clock" or input.kind == "batteries" then input.kind else nil
						if not kind then
							error("Say which widget: clock or batteries", 0)
						end
						local size = if input.size == "medium" then "medium" else "small"
						desktopWidgets.add(kind, size)
						return "Added a " .. size .. " " .. kind .. " widget. " .. describe(), "Added a " .. (if kind == "clock" then "Clock" else "Batteries") .. " widget"
					elseif action == "remove" then
						local widget = desktopWidgets.list()[tonumber(input.index) or 0]
						if not widget then
							error("There's no widget " .. tostring(input.index) .. ". " .. describe(), 0)
						end
						local kind = widget.record.kind
						desktopWidgets.remove(widget)
						return "Removed it. " .. describe(), "Removed the " .. (if kind == "clock" then "Clock" else "Batteries") .. " widget"
					elseif action == "edit" then
						closeSpotlight()
						desktopWidgets.edit()
						return "The Edit Widgets gallery is open for the user.", "Opened Edit Widgets"
					end
					error("Unknown widgets action: " .. tostring(action), 0)
				elseif name == "file_action" then
					local action = input.action
					if action == "empty_trash" then
						local count = macFiles.trashCount()
						if count == 0 then
							return "The Trash is already empty.", "Trash: already empty"
						end
						-- (macOS's own confirmation: the user can cancel; it can't be undone)
						closeSpotlight()
						local confirmed = confirmEmptyTrash()
						return if confirmed then string.format("The user emptied the Trash (%d item%s deleted for good).", count, if count == 1 then "" else "s")
							else "The user cancelled emptying the Trash.", if confirmed then "Emptied the Trash" else "Empty Trash: cancelled"
					end
					local path = cleanPath(input.path)
					if path == "" then
						error("Give a path in the workspace", 0)
					elseif path == MACOS_FOLDER or path:lower() == MAC_SETTINGS_FILE:lower() then
						error("That's macOS's own, so it stays where it is.", 0)
					end
					if action == "make_folder" then
						if macFiles.exists(path) then
							error("There's already something at \"" .. path .. "\"", 0)
						end
						local folder = nil
						for part in path:gmatch("[^/]+") do
							folder = if folder then folder .. "/" .. part else part
							if not isfolder(folder) then
								makefolder(folder)
							end
						end
						macFiles.changed()
						return "Made the folder " .. path, "Made the folder " .. fileName(path)
					end
					if not macFiles.exists(path) then
						error("There's nothing at \"" .. path .. "\"", 0)
					end
					local result, problem
					if action == "move" then
						local to = cleanPath(input.to)
						-- (into a folder that's there, or to a whole new path)
						result, problem = macFiles.move(path, if to == "" or macFiles.isFolder(to) then macFiles.join(to, macFiles.name(path)) else to)
					elseif action == "rename" then
						result, problem = macFiles.rename(path, tostring(input.to or ""))
					elseif action == "duplicate" then
						result, problem = macFiles.duplicate(path)
					elseif action == "trash" then
						result, problem = macFiles.trash(path)
					elseif action == "put_back" then
						result, problem = macFiles.putBack(path)
					else
						error("Unknown file action: " .. tostring(action), 0)
					end
					if not result then
						error(problem, 0)
					end
					local verbs = {move = "Moved", rename = "Renamed", duplicate = "Duplicated", trash = "Moved to the Trash", put_back = "Put back"}
					return verbs[action] .. ": " .. path .. " is now " .. result .. (if action == "trash" then " (put_back brings it back)" else ""),
						verbs[action] .. " " .. fileName(path)
				elseif name == "chat" then
					local store = getChatStore()
					local wanted = tostring(input.channel or ""):match("^%s*(.-)%s*$")
					local lower = wanted:lower()
					local channel, problem = nil, nil
					if lower == "" or lower == "server" or lower == "general" or lower == "all" then
						channel, problem = store.server, "This game's chat isn't ready (it may not have one)."
					elseif lower == "team" then
						for _, candidate in ipairs(store.order) do
							if candidate.kind == "team" then
								channel = candidate
							end
						end
						problem = "This game has no team chat for you."
					elseif lower == "global" then
						channel, problem = store.global, "Roblox's Global chat isn't on in this game."
					else
						local target, why = store.findPlayer(wanted)
						if not target then
							error(why, 0)
						end
						channel = store.whisperWith(target)
						if not channel and input.action == "send" then
							-- (the whisper opens once the user allows the message)
							channel = {name = target.DisplayName, kind = "whisper", target = target}
						end
						problem = "There are no whispers with " .. target.DisplayName .. " yet."
					end
					if not channel then
						error(problem, 0)
					end
					if input.action == "read" then
						local lines = {}
						local messages = channel.messages or {}
						for i = math.max(1, #messages - 24), #messages do
							local message = messages[i]
							table.insert(lines, if message.system then "(" .. tostring(message.text) .. ")"
								else (if message.mine then "You" else tostring(message.fromName or "Someone")) .. ": " .. tostring(message.text))
						end
						return if #lines == 0 then "No messages in " .. channel.name .. " yet." else channel.name .. ", oldest first:\n" .. table.concat(lines, "\n"),
							"Read " .. channel.name .. " chat"
					elseif input.action == "send" then
						local text = tostring(input.text or ""):match("^%s*(.-)%s*$")
						if text == "" then
							error("Give the message to send", 0)
						elseif utf8.len(text) == nil or utf8.len(text) > 200 then
							error("A chat message is up to 200 characters of text", 0)
						elseif store.typingOff() then
							error("This game has turned off typing in chat.", 0)
						end
						local whisper = channel.kind == "whisper"
						local where = if whisper then "privately to " .. channel.name
							elseif channel.kind == "global" then "in Global chat (everyone playing this game)"
							elseif channel.kind == "team" then "to your team"
							else "to everyone in this server"
						-- A permission prompt like macOS's, with the exact message
						closeSpotlight()
						local allowed = showAlert({
							icon = permissionIcon("chat"), width = 320, noReturn = true,
							title = "“Ask” would like to send a message in Chat.",
							message = "Claude wants to send this as you (@" .. player.Name .. "), " .. where .. ":",
							code = text,
							note = "Roblox's chat filter and rules apply, and a sent message can't be taken back.",
							cancel = "Don't Allow", confirm = "Send",
						})
						if not allowed then
							return "The user didn't allow it, so nothing was sent.", "Chat: not sent"
						end
						if channel.target then
							local opened, why = store.startWhisper(channel.target)
							if not opened then
								error(why, 0)
							end
							channel = opened
						end
						local sent, why = store.send(channel, text)
						if not sent then
							error(why or "Roblox didn't take the message.", 0)
						end
						return "Sent it " .. where .. ".", if whisper then "Whispered to " .. channel.name else "Sent a message in chat"
					end
					error("Unknown chat action: " .. tostring(input.action), 0)
				elseif name == "get_batteries" then
					local battery = macHelper.battery()
					local pc = if battery == nil then "unknown (the PC helper isn't running)"
						elseif battery == false then "none (it's a desktop PC)"
						else battery.percent .. "%" .. (if battery.charging then ", charging" elseif battery.plugged then ", plugged in" else ", on battery")
					return "This PC's battery: " .. pc .. "\nWireless devices: " .. deviceBatteries(), "Checked the batteries"
				elseif name == "youtube_download" then
					local query = tostring(input.query or ""):match("^%s*(.-)%s*$")
					if query == "" then
						error("Give a YouTube link, or words to search for", 0)
					end
					if not macHelper.json("ping") then
						error("The PC helper isn't running, so nothing can be downloaded. The user needs to run macos_helper.py on their PC (the YouTube app shows how).", 0)
					end
					local HttpService = game:GetService("HttpService")
					local id = query:match("youtu%.be/([%w_%-]+)") or query:match("[?&]v=([%w_%-]+)") or query:match("/shorts/([%w_%-]+)")
						or query:match("/live/([%w_%-]+)") or query:match("/embed/([%w_%-]+)")
					local title = nil
					if id and #id >= 11 then
						id = id:sub(1, 11)
					else
						ask.status = "Searching YouTube…"
						if ask.onChange then
							task.spawn(ask.onChange)
						end
						local found = macHelper.json("search?type=video&limit=1&q=" .. HttpService:UrlEncode(query))
						local first = found and type(found.results) == "table" and found.results[1]
						if not first then
							error("YouTube found no video for “" .. query .. "”", 0)
						end
						id, title = first.id, first.title
					end
					if not macHelper.json("download?id=" .. id) then
						error("The PC helper couldn't start the download", 0)
					end
					-- Wait for it (saying how far it's got), up to about 45 seconds
					local item = nil
					local deadline = os.clock() + 45
					repeat
						local list = macHelper.json("downloads")
						item = nil
						for _, entry in ipairs(list and type(list.downloads) == "table" and list.downloads or {}) do
							if entry.id == id then
								item = entry
							end
						end
						if item and item.title and item.title ~= "" then
							title = item.title
						end
						if item and (item.state == "done" or item.state == "failed") then
							break
						end
						ask.status = "Downloading “" .. (title or id) .. "”" .. (if item and tonumber(item.percent) then " " .. math.floor(item.percent) .. "%" else "") .. "…"
						if ask.onChange then
							task.spawn(ask.onChange)
						end
						task.wait(1.5)
					until os.clock() > deadline or ask.stopped
					if input.open_downloads == true then
						openApp("youtube", {kind = "downloads"})
					end
					local named = "“" .. (title or id) .. "”"
					if item and item.state == "failed" then
						error("Downloading " .. named .. " failed: " .. tostring(item.error or "the helper didn't say why"), 0)
					elseif item and item.state == "done" then
						return "Downloaded " .. named .. ". It's in the YouTube app's Downloads and plays from the PC.", "Downloaded " .. named
					end
					return "Started downloading " .. named .. (if item and tonumber(item.percent) then " (" .. math.floor(item.percent) .. "% so far)" else "")
						.. "; it carries on by itself and shows in the YouTube app's Downloads when it's done.", "Downloading " .. named
				elseif name == "run_terminal" then
					local code = tostring(input.code or ""):match("^%s*(.-)%s*$")
					if code == "" then
						error("Give the code to run", 0)
					end
					if utf8.len(code) == nil or #code > 4000 then
						error("Keep the code to under 4,000 characters of text", 0)
					end
					-- (never the user's keys, whatever the user allows)
					local lowered = code:lower()
					for _, secret in ipairs({"claude_api_key", "github_token", "groq_key", "roblosecurity", "lyricsync"}) do
						if lowered:find(secret, 1, true) then
							error("That code touches the user's keys, which are off limits.", 0)
						end
					end
					local reason = tostring(input.reason or ""):match("^%s*(.-)%s*$"):gsub("[%.%s]+$", "")
					if reason == "" then
						reason = "do what you asked"
					end
					-- A permission prompt like macOS's: Terminal's icon with Ask's
					-- orb on it, what will run, and Don't Allow / Allow. Return can't
					-- allow it; only a click can. (It sits under Spotlight, so
					-- Spotlight gets out of the way.)
					closeSpotlight()
					local allowed = showAlert({
						icon = permissionIcon("terminal"),
						width = 320, noReturn = true,
						title = "“Ask” would like to run code in Terminal.",
						message = "Claude wants to run this to " .. reason .. ".",
						code = code,
						note = "Code in Terminal can do anything this executor can, like changing files in the workspace or acting in the game. Only allow code you understand.",
						cancel = "Don't Allow", confirm = "Allow",
					})
					if not allowed then
						return "The user didn't allow it, so nothing ran.", "Terminal: not allowed"
					end
					ask.status = "Running in Terminal…"
					if ask.onChange then
						task.spawn(ask.onChange)
					end
					openApp("terminal")
					local win = nil
					for i = #windows, 1, -1 do
						local candidate = windows[i]
						if candidate.app == "terminal" and not candidate.closed and candidate.terminal then
							win = candidate
							break
						end
					end
					if not win then
						error("Terminal didn't open", 0)
					end
					if win.minimized then
						win.restore()
					else
						focusWindow(win)
					end
					ask.workOn(win)
					local printed, finished = win.terminal.run(code, 15)
					if #printed > 8000 then
						printed = printed:sub(1, 8000) .. "\n[…cut off here]"
					end
					printed = if printed == "" then "(it printed nothing)" else printed
					if not finished then
						return "It's still running in Terminal (it didn't finish within 15 seconds). What it printed so far:\n" .. printed, "Running in Terminal"
					end
					return "It ran. Terminal printed:\n" .. printed, "Ran it in Terminal"
				elseif name == "lyric_studio" then
					local action = tostring(input.action)
					local win = lyricsWindow()
					if not win then
						openApp("lyrics")
						win = lyricsWindow()
					end
					if not win then
						error("Lyric Studio didn't open", 0)
					end
					if win.minimized then
						win.restore()
					else
						focusWindow(win)
					end
					ask.workOn(win)
					local studio = win.lyrics
					if action == "status" then
						return studio.status(), "Looked at Lyric Studio"
					elseif action == "open_song" then
						local title, problem = studio.open(input.song)
						if not title then
							error(problem, 0)
						end
						return "Opened “" .. title .. "”.\n" .. studio.status(), "Opened “" .. title .. "” in Lyric Studio"
					elseif action == "clean_up" then
						local summary, problem = studio.cleanUp(input.note)
						if not summary then
							error(problem, 0)
						end
						return summary .. "\nNot saved yet (save keeps it). The lines now:\n" .. studio.lines(80), "Cleaned up the lyrics"
					elseif action == "save" then
						local saved, problem = studio.save()
						if not saved then
							error(problem, 0)
						end
						return saved, "Saved the lyrics"
					elseif action == "auto_sync" then
						local title = studio.songTitle()
						if not title then
							error("No song is open: open_song first.", 0)
						elseif not studio.hasGroqKey() then
							error("There's no Groq key yet. The user needs to press Auto-Sync in Lyric Studio and paste one (it's free at console.groq.com).", 0)
						end
						-- It uses the user's Groq account, so they allow it first, in a
						-- prompt like macOS's showing how much of the free limits is left
						-- (it sits under Spotlight: Spotlight moves). With "Auto-Sync
						-- without asking when it's free" on (System Settings > Ask), one
						-- that fits in the free limits goes ahead without it.
						local length = studio.songLength()
						local skipped = macSettings.autoSyncSkipFree == true and macGroqUsage.fitsFree(length)
						if not skipped then
							closeSpotlight()
							local allowed = showAlert({
								icon = permissionIcon("lyrics"), width = 340, noReturn = true,
								title = "“Ask” would like to use your Groq account.",
								message = "Auto-Sync sends “" .. title .. "” to Groq's Whisper, which writes and times its lyrics. The lines it has now are replaced.\n\n" .. macGroqUsage.text(length),
								note = "On Groq's free plan this costs nothing (past a limit it just fails until the limit resets); on a paid plan Groq bills it.",
								cancel = "Don't Allow", confirm = "Allow",
							})
							if not allowed then
								return "The user didn't allow Auto-Sync, so nothing was sent to Groq.", "Auto-Sync: not allowed"
							end
						end
						local summary, problem = studio.autoSync(function(text)
							ask.status = text
							changedNow()
						end)
						if not summary then
							error(problem, 0)
						end
						return summary .. (if skipped then " (No prompt: it fit in Groq's free limits, and the user lets those go ahead without asking.)" else "")
							.. "\nIt saves by itself in a moment. The lines now:\n" .. studio.lines(80), "Synced the lyrics"
					elseif action == "add_sound" then
						local song, problem = studio.addSound(input.sound_id, input.category, input.title, input.artist)
						if not song then
							error(problem, 0)
						end
						local where = if song.category then song.category.title else "Music"
						return "Added “" .. song.title .. "” to " .. where .. " and opened it in Lyric Studio (auto_sync makes its lyrics).\n" .. studio.status(),
							"Added “" .. song.title .. "”"
					elseif action == "undo_clean_up" then
						if not studio.undoCleanUp() then
							error("There's no Clean Up to undo.", 0)
						end
						return "Put back the lines from before Clean Up. The lines now:\n" .. studio.lines(80), "Undid Clean Up"
					elseif action == "find_covers" or action == "publish" or action == "set_cover" or action == "revert" then
						local result = nil
						local function done(text)
							result = tostring(text or "")
						end
						local listening = input.image == "listening"
						local started, problem = true, nil
						if action == "find_covers" then
							local source = if input.source == "web" or input.source == "youtube" then input.source
								elseif listening and input.source ~= "albums" then "web" else "albums"
							started, problem = studio.findCovers(input.query, input.target == "category", input.category, done, source, if listening then "listening" else "cover")
						elseif action == "set_cover" then
							started, problem = studio.setCover({
								url = input.url, youtube = input.youtube, title = input.query, forCategory = input.target == "category",
								category = input.category, mode = if listening then "listening" else "cover",
							}, done)
						elseif action == "revert" then
							studio.openRevert(done)
						else
							started, problem = studio.publish(done)
						end
						if not started then
							error(problem, 0)
						end
						-- The panel is in the window, under Spotlight, so Spotlight gets
						-- out of the way (it comes back with the answer). While it waits
						-- for the user, the pill says what for; after a while it stops
						-- waiting and leaves the panel open for them.
						closeSpotlight()
						local topic = ask.topic
						ask.topic = if action == "set_cover" then "Saving the picture"
							elseif action == "revert" then "Confirm Revert in Lyric Studio"
							elseif action == "publish" then "Press Upload in Lyric Studio"
							else "Pick a picture, then Save"
						changedNow()
						local deadline = os.clock() + (if action == "set_cover" then 60 else 180)
						while result == nil and not ask.stopped and alive and not win.closed and os.clock() < deadline do
							task.wait(0.1)
						end
						ask.topic = topic
						changedNow()
						if result == nil then
							result = if win.closed then "Lyric Studio was closed."
								elseif ask.stopped then "Stopped before the user chose."
								else "The user hasn't answered yet: the panel is still open in Lyric Studio for them, so tell them what to do there."
						end
						local saved = result:find(" saved a ", 1, true) ~= nil
						local line = if action == "find_covers" then (if saved then "Saved a picture" else "Showed pictures to choose from")
							elseif action == "set_cover" then (if saved then "Saved the picture" else "Picture: not saved")
							elseif action == "revert" then (if result:find("reverted", 1, true) then "Reverted the lyrics" else "Revert: kept the lyrics")
							else (if result:find("^Uploaded") then "Uploaded to GitHub" else "Upload: not done")
						return result, line
					end
					error("Unknown Lyric Studio action: " .. action, 0)
				end
				error("There's no tool called " .. tostring(name), 0)
			end

			-- ---- The conversation ----
			local function changed()
				if ask.onChange then
					task.spawn(ask.onChange)
				end
			end
			local function note(kind, text)
				table.insert(ask.transcript, {kind = kind, text = text})
				ask.version = (ask.version or 0) + 1
				changed()
			end
			-- Forget everything after message `count` (a turn that didn't finish
			-- can't stay in the conversation)
			local function rewind(count)
				for i = #ask.messages, count + 1, -1 do
					table.remove(ask.messages, i)
				end
			end

			-- Claude, then its tools, then Claude again, until it answers
			-- The desktop's tools, plus Anthropic's web search (it runs on their side)
			local WEB_SEARCH = '{"type":"web_search_20260209","name":"web_search"}'
			local function toolsJson()
				if ask.useTools and ask.useWeb then
					return TOOLS:gsub("%]%s*$", "," .. WEB_SEARCH .. "]")
				elseif ask.useTools then
					return TOOLS
				elseif ask.useWeb then
					return "[" .. WEB_SEARCH .. "]"
				end
				return nil
			end

			local function converse(key, checkpoint)
				local tools = toolsJson()
				for _ = 1, MAX_STEPS do
					local body = '{"model":"claude-opus-5-5","max_tokens":16000,"output_config":{"effort":"medium"},"fallbacks":"default",'
						.. '"cache_control":{"type":"ephemeral"},"system":' .. jsonString(ask.system)
						.. (if tools then ',"tools":' .. tools else "")
						.. ',"messages":[' .. table.concat(ask.messages, ",") .. "]}"
					local reply, raw = call(key, "messages", body)
					if ask.stopped or not alive then
						rewind(checkpoint)
						note("step", "Stopped")
						return
					end
					if not reply then
						rewind(checkpoint)
						note("error", raw)
						return
					end
					local content = rawField(raw, "content")
					if not content then
						rewind(checkpoint)
						note("error", "Claude's reply couldn't be read.")
						return
					end
					-- Text comes in runs split by tool blocks (citations cut a sentence
					-- into several text blocks, so a run is joined as it is). The last
					-- run is the answer; the sites it cites are its sources.
					local runs, current, uses = {}, {}, {}
					local sources, seen = {}, {}
					for _, block in ipairs(reply.content or {}) do
						if block.type == "text" and type(block.text) == "string" then
							table.insert(current, block.text)
							for _, cite in ipairs(if type(block.citations) == "table" then block.citations else {}) do
								local site = type(cite) == "table" and type(cite.url) == "string" and cite.url:match("^%a+://([^/:?#]+)")
								site = site and site:gsub("^www%.", "")
								if site and not seen[site] then
									seen[site] = true
									table.insert(sources, site)
								end
							end
						else
							if #current > 0 then
								table.insert(runs, table.concat(current))
								current = {}
							end
							if block.type == "tool_use" then
								table.insert(uses, block)
							elseif block.type == "server_tool_use" and block.name == "web_search" and type(block.input) == "table" then
								note("step", "Searched “" .. tostring(block.input.query or "the web") .. "”")
							end
						end
					end
					if #current > 0 then
						table.insert(runs, table.concat(current))
					end
					local said = (runs[#runs] or ""):match("^%s*(.-)%s*$")
					local stop = reply.stop_reason
					if stop == "tool_use" and #uses > 0 then
						-- (the first time Claude gets to work on a question: its sound)
						if not ask.generating then
							ask.generating = true
							ask.sound(macSounds.askGenerating)
						end
						table.insert(ask.messages, '{"role":"assistant","content":' .. content .. "}")
						if said ~= "" then
							note("note", said)
						end
						local results = {}
						for _, use in ipairs(uses) do
							local ok, result, line
							if ask.stopped then
								ok, result = false, "The user stopped this."
							else
								local label = working[use.name]
								ask.status = if type(label) == "function" then label(use.input) else label or "Working…"
								changed()
								ok, result, line = pcall(runTool, use.name, use.input)
								if ok then
									note("step", line or use.name)
								end
							end
							table.insert(results, '{"type":"tool_result","tool_use_id":' .. jsonString(use.id) .. ',"content":'
								.. jsonString(if ok then result else tostring(result)) .. (if ok then "" else ',"is_error":true') .. "}")
						end
						if ask.stopped or not alive then
							rewind(checkpoint)
							note("step", "Stopped")
							return
						end
						if ask.endTurn then
							-- Locked, asleep, restarting or shutting down: next time is a new chat
							ask.messages = {}
							return
						end
						table.insert(ask.messages, '{"role":"user","content":[' .. table.concat(results, ",") .. "]}")
						ask.status = "Thinking…"
						changed()
					elseif stop == "pause_turn" then
						-- (the API paused a long turn; sending it back carries on)
						table.insert(ask.messages, '{"role":"assistant","content":' .. content .. "}")
					elseif stop == "refusal" then
						rewind(checkpoint)
						note("error", if said ~= "" then said else "Claude can't help with that one.")
						return
					elseif stop == "max_tokens" then
						rewind(checkpoint)
						note("answer", (if said ~= "" then said .. "\n\n" else "") .. "(The answer ran too long and was cut off.)")
						return
					else
						if content:match("^%[%s*%]$") then
							rewind(checkpoint)
						else
							table.insert(ask.messages, '{"role":"assistant","content":' .. content .. "}")
						end
						table.insert(ask.transcript, {kind = "answer", text = if said ~= "" then said else "Done.", sources = sources})
					ask.version = (ask.version or 0) + 1
						changed()
						return
					end
				end
				-- Too many steps: the conversation ends on tool results, so start over next time
				ask.messages = {}
				note("error", "Stopped after " .. MAX_STEPS .. " steps.")
			end

			-- A few words on what the question is about, for the Working pill.
			-- Claude Haiku 5.5 with thinking off answers in about a second.
			local TOPIC_PROMPT = "You label requests for a small status pill. Reply with only a title of 1 to 4 words for what the user's message is about, in sentence case, with no quotes and no full stop. Examples: Professional audio editors / Opening Notes / Weather in Paris / Writing a poem"
			local function fetchTopic(key, question, id)
				local body = '{"model":"claude-haiku-5-5","max_tokens":60,"thinking":{"type":"disabled"},"output_config":{"effort":"low"},'
					.. '"system":' .. jsonString(TOPIC_PROMPT) .. ',"messages":[{"role":"user","content":' .. jsonString(question) .. "}]}"
				local reply = call(key, "messages", body)
				if not reply or ask.requestId ~= id or not ask.busy then
					return
				end
				local text = ""
				for _, block in ipairs(reply.content or {}) do
					if block.type == "text" and type(block.text) == "string" then
						text ..= block.text
					end
				end
				text = text:gsub("%s+", " "):match("^%s*[\"'“]?(.-)[\"'”%.]?%s*$") or ""
				if text ~= "" and utf8.len(text) and utf8.len(text) <= 40 then
					ask.topic = text
					changed()
				end
			end

			-- (one tool, run as Claude's turn would: for the dev hooks)
			ask.runTool = runTool

			-- Ask's sounds: one when a question is sent, one when Claude starts
			-- working on it (with tools), one when the answer comes. Each cuts
			-- the one before short.
			local playing = {}
			function ask.sound(fileName)
				for _, handle in ipairs(playing) do
					handle.stop(0.25)
				end
				table.clear(playing)
				if fileName then
					table.insert(playing, macSounds.play(fileName, 0.45))
				end
			end

			function ask.submit(question)
				question = tostring(question):match("^%s*(.-)%s*$")
				if ask.busy or question == "" then
					return
				end
				local key = macClaudeKey.read()
				if not key then
					note("error", "Add your Claude API key in System Settings > Ask first.")
					return
				end
				if #ask.messages == 0 then
					ask.useTools = macSettings.askTools ~= false
					ask.useWeb = macSettings.askWeb ~= false
					ask.system = systemPrompt(ask.useTools, ask.useWeb)
				end
				ask.busy, ask.stopped, ask.endTurn = true, false, false
				ask.requestId = (ask.requestId or 0) + 1
				ask.topic = nil
				task.spawn(fetchTopic, key, question, ask.requestId)
				ask.status = "Thinking…"
				ask.lastActivity = os.clock()
				local checkpoint = #ask.messages
				table.insert(ask.messages, '{"role":"user","content":' .. jsonString(question) .. "}")
				note("question", question)
				local asked = #ask.transcript
				ask.generating = false
				ask.sound(macSounds.askLoading)
				setGlow(true)
				task.spawn(function()
					local ok, err = pcall(converse, key, checkpoint)
					if not ok then
						warn("[coolui] Ask failed: " .. tostring(err))
						rewind(checkpoint)
						note("error", "Something went wrong: " .. tostring(err))
					end
					local answered = false
					for i = asked + 1, #ask.transcript do
						answered = answered or ask.transcript[i].kind == "answer"
					end
					ask.sound(if answered and not ask.stopped and alive then macSounds.askResponding else nil)
					ask.busy = false
					ask.status = ""
					ask.lastActivity = os.clock()
					setGlow(false)
					ask.doneWorking()
					changed()
					-- If Spotlight was closed meanwhile, it comes back with the answer
					if alive and root.Visible and not spotlight and not ask.endTurn then
						openSpotlight(true)
					end
				end)
			end

			function ask.stop()
				if ask.busy then
					ask.stopped = true
					ask.status = "Stopping…"
					ask.topic = "Stopping…"
					changed()
				end
			end

			function ask.clear()
				if ask.busy then
					return
				end
				table.clear(ask.transcript)
				ask.version = (ask.version or 0) + 1
				ask.messages = {}
				changed()
			end
		end
		setUpAsk()
	end

	-- Light or Dark. Every color on the desktop that's in the old palette is
	-- swapped for the new palette's (see MAC_PALETTES), so open windows change
	-- along with everything built from now on.
	local function colorKey(color)
		return math.round(color.R * 255) .. "," .. math.round(color.G * 255) .. "," .. math.round(color.B * 255)
	end
	function desktop.setAppearance(name)
		if name == appearance or not MAC_PALETTES[name] then
			return
		end
		local swap = {}
		for key, value in pairs(MAC_PALETTES[name]) do
			swap[colorKey(MAC_PALETTES[appearance][key])] = value
		end
		appearance = name
		macUsePalette(name)
		macSettings.appearance = name
		saveMacSettings()
		local function remap(instance, property)
			local new = swap[colorKey(instance[property])]
			if new then
				instance[property] = new
			end
		end
		for _, item in ipairs(root:GetDescendants()) do
			if item:IsA("GuiObject") then
				remap(item, "BackgroundColor3")
				if item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox") then
					remap(item, "TextColor3")
					if item:IsA("TextBox") then
						remap(item, "PlaceholderColor3")
					end
				elseif item:IsA("ImageLabel") or item:IsA("ImageButton") then
					remap(item, "ImageColor3")
				elseif item:IsA("ScrollingFrame") then
					remap(item, "ScrollBarImageColor3")
				end
			elseif item:IsA("UIStroke") then
				remap(item, "Color")
			end
		end
		MENU_STYLE.ink, MENU_STYLE.soft, MENU_STYLE.line = C.ink, C.inkSoft, C.line
		for _, win in ipairs(windows) do
			win.paintLights()
		end
		if desktopWidgets.restyle then
			desktopWidgets.restyle()
		end
	end

	-- Shows the desktop and waits for Lock Screen, Log Out, Sleep, Restart or
	-- Shut Down; returns which one
	function desktop.run()
		pendingAction = nil
		root.Visible = true
		relayout()
		local hiddenMenu = UDim2.fromOffset(0, -D.menuHeight - 4)
		local hiddenDock = UDim2.new(0.5, 0, 1, dockHeight + 12)
		menuBar.Position = hiddenMenu
		dock.Position = hiddenDock
		-- (they slide in below; a full-screen window in front sends them away again)
		chromeHidden.menu, chromeHidden.dock = false, false
		shade.BackgroundTransparency = 1
		tween(menuBar, 0.55, {Position = UDim2.fromOffset(0, 0)})
		task.delay(0.08, function()
			tween(dock, 0.65, {Position = UDim2.new(0.5, 0, 1, -D.dockBottom)})
		end)
		tween(shade, 0.6, {BackgroundTransparency = if session.mode == "scene" then 0 else 1})
		tween(session.wallScale, 0.9, {Scale = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for _, win in ipairs(windows) do
			if not win.minimized then
				task.spawn(animateWindow, win, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {scale = 0.97, transparency = 1}, {})
			end
		end
		-- After Restart or Shut Down with "Reopen windows" ticked
		if desktop.reopenList then
			local list = desktop.reopenList
			desktop.reopenList = nil
			task.delay(0.5, reopenWindows, list)
		end

		repeat
			task.wait()
		until pendingAction or not alive

		local action = pendingAction or "shutdown"
		closeMenu()
		closeSpotlight()
		tooltip.Visible = false
		drag = nil
		resize = nil
		UserInputService.MouseIcon = ""
		local out = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(menuBar, out, {Position = hiddenMenu}):Play()
		TweenService:Create(dock, out, {Position = hiddenDock}):Play()
		TweenService:Create(shade, out, {BackgroundTransparency = 1}):Play()
		for _, win in ipairs(windows) do
			if not win.minimized then
				task.spawn(animateWindow, win, out, {}, {scale = 0.97, transparency = 1})
			end
		end
		task.wait(0.32)
		root.Visible = false
		return action
	end

	function desktop.closeAllWindows()
		for i = #windows, 1, -1 do
			windows[i].close(true)
		end
		cascade = 0
	end

	function desktop.destroy()
		alive = false
		desktop.closeAllWindows()
		stopListening()
		stopNetwork()
		stopHelper()
		if desktopWidgets.destroy then
			desktopWidgets.destroy()
		end
		macHelper.stop()
		pcall(function()
			RunService:UnbindFromRenderStep("coolui_mac_glass")
		end)
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		if liveGlass then
			liveGlass.destroy()
		end
		root:Destroy()
		if macDev.desktop and macDev.desktop.api == desktop then
			macDev.desktop = nil
		end
	end

	-- (dev hooks: the desktop's parts, for the test library. lock() is what
	-- the Apple menu's Lock Screen does.)
	macDev.desktop = {
		api = desktop, root = root, windows = windows, widgets = desktopWidgets, ask = ask,
		openApp = openApp, notify = notify, showContextMenu = showContextMenu, closeMenu = closeMenu, scale = getScale,
		isMenuOpen = function()
			return openMenu ~= nil
		end,
		lock = function()
			finish("lock")
		end,
		isAlive = function()
			return alive
		end,
		-- the alert that's up, if any: {title, answer(yes)} (what its buttons do)
		alert = function()
			return currentAlert
		end,
		showAlert = showAlert,
		spotlight = {
			open = function()
				openSpotlight()
			end,
			close = closeSpotlight,
			isOpen = function()
				return spotlight ~= nil
			end,
		},
	}

	return desktop
end

-- Fades out the Music app's song, so quitting the apps doesn't cut it off
local function fadeMacMusic(time)
	for _, sound in game:GetService("SoundService"):GetChildren() do
		if sound.Name == "coolui_mac_music" and sound:IsA("Sound") then
			TweenService:Create(sound, TweenInfo.new(time), {Volume = 0}):Play()
		end
	end
end

-- Sleep: hides macOS and gives the game back (see sleepScene) until "Wake
-- macOS" in the top-left corner is clicked. Returns with the screen black, for
-- the lock screen to fade in from. Unless session.keepRunning (the Sleep
-- alert's checkbox), the Music app pauses until then.
local function macSleep(session)
	local sleepGui = Instance.new("ScreenGui")
	sleepGui.Name = "coolui_sleep"
	sleepGui.IgnoreGuiInset = true
	sleepGui.ResetOnSpawn = false
	sleepGui.DisplayOrder = 1005
	sleepGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sleepGui.Parent = player:WaitForChild("PlayerGui")
	local black = Instance.new("Frame")
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.Size = UDim2.fromScale(1, 1)
	black.ZIndex = 5
	black.Parent = sleepGui
	local function fadeBlack(transparency, time)
		local fade = TweenService:Create(black, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {BackgroundTransparency = transparency})
		fade:Play()
		fade.Completed:Wait()
	end

	-- The screen goes dark, macOS goes away, and the game fades in
	fadeBlack(0, 0.5)
	local paused = {}
	if not session.keepRunning then
		for _, sound in game:GetService("SoundService"):GetChildren() do
			if sound.Name == "coolui_mac_music" and sound:IsA("Sound") and sound.IsPlaying then
				sound:Pause()
				table.insert(paused, sound)
			end
		end
	end
	session.gui.Enabled = false
	ScreenGui.Enabled = false
	macTopBar.set(false)
	sleepScene()
	task.wait(0.25)
	fadeBlack(1, 0.6)

	-- "Wake macOS", in the middle of the top bar (games put their own buttons
	-- next to Roblox's on the left)
	local wake = Instance.new("TextButton")
	wake.Name = "Wake"
	wake.AutoButtonColor = false
	wake.Text = ""
	wake.BackgroundColor3 = Color3.fromRGB(18, 18, 21)
	wake.BackgroundTransparency = 1
	wake.AutomaticSize = Enum.AutomaticSize.X
	wake.Size = UDim2.fromOffset(0, 44)
	wake.ZIndex = 2
	wake.Parent = sleepGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = wake
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 16)
	padding.Parent = wake
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = wake
	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.Image = MAC_DESKTOP_ICONS.apple
	icon.ImageTransparency = 1
	icon.Size = UDim2.fromOffset(20, 20)
	icon.LayoutOrder = 1
	icon.ZIndex = 3
	icon.Parent = wake
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = macFont(Enum.FontWeight.SemiBold)
	label.Text = "Wake macOS"
	label.TextSize = 16
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 44)
	label.LayoutOrder = 2
	label.ZIndex = 3
	label.Parent = wake
	local GuiService = game:GetService("GuiService")
	wake.AnchorPoint = Vector2.new(0.5, 0)
	local function place()
		local inset = GuiService.TopbarInset
		wake.Position = UDim2.new(0.5, 0, 0, if inset.Height > 44 then (inset.Height - 44) / 2 else 8)
	end
	place()
	local insetChanged = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	local show = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(wake, show, {BackgroundTransparency = 0.3}):Play()
	TweenService:Create(icon, show, {ImageTransparency = 0}):Play()
	TweenService:Create(label, show, {TextTransparency = 0}):Play()
	wake.MouseEnter:Connect(function()
		wake.BackgroundTransparency = 0.12
	end)
	wake.MouseLeave:Connect(function()
		wake.BackgroundTransparency = 0.3
	end)
	local woken = false
	wake.MouseButton1Click:Connect(function()
		woken = true
	end)
	repeat
		task.wait()
	until woken
	insetChanged:Disconnect()
	wake:Destroy()

	-- Dark again, the scene comes back, and macOS waits behind black
	fadeBlack(0, 0.4)
	wakeScene({[ScreenGui] = true, [session.gui] = true, [sleepGui] = true})
	session.cover.BackgroundTransparency = 0
	session.gui.Enabled = true
	ScreenGui.Enabled = true
	for _, sound in ipairs(paused) do
		if sound.Parent then
			sound:Resume()
		end
	end
	task.wait(0.3)
	sleepGui:Destroy()
end

-- Lock screen, then the desktop, until Shut Down. Returns a function that
-- closes macOS, so the goodbye screen can fade in over the desktop first.
-- `startup`: the startup screen (createMacBootScreen) is up, so macOS is built
-- behind black and the lock screen comes up out of it.
-- (dev hooks: the parts of macOS that live outside the desktop)
macDev.settings, macDev.saveSettings = macSettings, saveMacSettings
macDev.helper, macDev.sounds, macDev.files, macDev.topBar = macHelper, macSounds, macFiles, macTopBar
macDev.groqUsage, macDev.groqFree = macGroqUsage, macGroqUsage.free
-- (the anti-AFK: its Idled handler, and whether a right click just now was its own)
macDev.antiAfk, macDev.justVirtualClick = macAntiAfk.connection, macAntiAfk.justClicked

local function runMacOS(assets, startup)
	local session = createMacSession(assets, startup ~= nil)
	if startup then
		startup.hide()
		startup.destroy()
	end
	local desktop = nil
	local boot = true
	while true do
		macTopBar.set(macSettings.hideTopBar == true)
		showMacLockScreen(session, boot)
		boot = false
		macSounds.play(macSounds.login) -- logged in
		if not desktop then
			desktop = createMacDesktop(session)
			-- Windows saved at the last Shut Down
			if type(macSettings.reopen) == "table" then
				desktop.reopenList = macSettings.reopen
				macSettings.reopen = nil
				saveMacSettings()
			end
		end
		-- New music from GitHub (at this start or Restart): a banner once the
		-- desktop is up
		local news = macMusicLibrary.describe(macMusicLibrary.lastResult)
		macMusicLibrary.lastResult = nil
		if news then
			task.delay(1.6, desktop.announceMusic, news)
		end
		local action = desktop.run()
		if action == "shutdown" then
			break
		elseif action == "restart" then
			fadeMacMusic(0.6)
			session.fadeCover(0, 0.6)
			desktop.closeAllWindows()
			task.wait(0.8)
			-- Startup screen over the black cover, then the lock screen. Meanwhile
			-- the music library checks GitHub for new songs.
			local restartScreen = createMacBootScreen(session.gui, 60, false)
			restartScreen.show()
			local syncing = true
			task.spawn(function()
				local ok, err = pcall(macMusicLibrary.sync, function(done, total, file)
					if file then
						restartScreen.setStatus(string.format("Adding new music %d of %d", done + 1, total), file)
					else
						restartScreen.setStatus("", "")
					end
				end)
				if not ok then
					warn("[coolui] Couldn't check the music library: " .. tostring(err))
				end
				syncing = false
			end)
			restartScreen.run(3.5)
			while syncing do
				task.wait(0.1)
			end
			restartScreen.hide()
			restartScreen.destroy()
			boot = true
		elseif action == "redownload" then
			-- Like Restart, but the startup screen deletes the assets and gets
			-- them all again, saying what it's on
			fadeMacMusic(0.6)
			session.fadeCover(0, 0.6)
			desktop.closeAllWindows()
			task.wait(0.8)
			local screen = createMacBootScreen(session.gui, 60, false)
			screen.show()
			local ok, err = pcall(rebuildMacAssets, function(fraction, title, file)
				screen.setProgress(fraction, 0.2)
				screen.setStatus(title, file)
			end)
			if not ok then
				warn("[coolui] Redownload failed: " .. tostring(err))
				screen.setStatus("Something went wrong", tostring(err))
				screen.setProgress(1, 0.3)
				task.wait(2.5)
			end
			task.wait(0.9)
			screen.hide()
			screen.destroy()
			boot = true
		elseif action == "sleep" then
			macSleep(session)
			boot = true
		elseif action == "logout" then
			-- The windows are already hidden; they quit once the song has faded
			fadeMacMusic(0.4)
			task.delay(0.4, desktop.closeAllWindows)
		end
	end
	fadeMacMusic(0.5)
	macTopBar.set(false)
	return function()
		desktop.destroy()
		session.gui:Destroy()
	end
end

-- ---------- Load macOS ----------
-- "Downloading assets" screen (spinner + status text), then macOS (lock
-- screen and desktop). Returns after Shut Down.
local function runMacOSLoader()
	stopMusic(1.5)

	local function statusLabel(offsetY, textSize)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0)
		l.Position = UDim2.new(0.5, 0, 0.5, offsetY)
		l.Size = UDim2.new(0, 420, 0, textSize + 6)
		l.FontFace = macFont(Enum.FontWeight.Medium)
		l.TextSize = textSize
		l.TextColor3 = Color3.new(1, 1, 1)
		l.TextTransparency = 1
		l.ZIndex = 9
		l.Text = ""
		l.Parent = LoadingFrame
		return l
	end
	-- Sits just under the spinner
	local status = statusLabel(34, 17)
	local detail = statusLabel(58, 13)
	status.Text = "Downloading assets"

	TweenService:Create(background, macFadeInfo, {ImageTransparency = 0.1}):Play()
	TweenService:Create(Spinner, macFadeInfo, {ImageTransparency = 0}):Play()
	TweenService:Create(status, macFadeInfo, {TextTransparency = 0.08}):Play()
	TweenService:Create(detail, macFadeInfo, {TextTransparency = 0.45}):Play()
	task.wait(0.5)

	local assets = {}
	local bootScreen = {} -- .screen: the startup screen, once it's showing
	local steps = {
		{"Sounds", function()
			-- First, so the startup chime is ready when the startup screen comes up
			macSounds.get(macSounds.startup)
			macSounds.get(macSounds.login)
			for _, name in ipairs(macSounds.optional) do
				pcall(macSounds.get, name)
			end
		end},
		{"Music library", function()
			-- New songs and categories from the music tree on GitHub
			local ok, err = pcall(macMusicLibrary.sync, function(done, total, file)
				if file then
					detail.Text = string.format("Adding new music %d of %d  ·  %s", done + 1, total, file)
				end
				if bootScreen.screen then
					bootScreen.screen.setStatus(if file then string.format("Adding new music %d of %d", done + 1, total) else "", file or "")
				end
			end)
			if not ok then
				warn("[coolui] Couldn't check the music library: " .. tostring(err))
			end
		end},
		{"Wallpaper effects", function()
			assets.glow = getMacGlowAsset()
		end},
		{"Liquid glass", function()
			-- Render the password field's glass now, so the lock screen opens instantly
			if assets.wallpaper or not assets.glow then return end
			local size = ScreenGui.AbsoluteSize
			local x, y, w, h = macPasswordFieldRect(size.X, size.Y)
			assets.fieldGlass = {size = size, id = bakeMacGlass("field", x, y, w, h, size.X, size.Y)}
		end},
		{"Glass clock", function()
			-- Download the clock font and render the current time's digits in glass
			if assets.wallpaper or not assets.glow then return end
			loadMacClockFont()
			local size = ScreenGui.AbsoluteSize
			local text = DateTime.now():FormatLocalTime("h:mm", "en-us")
			for _, placement in ipairs(macClockLayout(text, size.X, size.Y)) do
				bakeMacClockGlyph(placement, size.X, size.Y)
				task.wait()
			end
			assets.clockFont = true
		end},
		{"Dock glass", function()
			-- Render the Dock's glass now, so the desktop opens instantly
			local size = ScreenGui.AbsoluteSize
			local x, y, w, h, radius = macDockRect(size.X, size.Y)
			local opts = table.clone(MAC_GLASS)
			opts.cornerRadius = radius
			bakeMacGlassRim("dock", w, h, opts)
			if assets.wallpaper or not assets.glow then return end
			assets.dockGlass = {size = size, id = bakeMacGlass("dock", x, y, w, h, size.X, size.Y, opts)}
		end},
		{"3D scene glass", function()
			-- Read the scene's sky so the Dock can be live glass over it
			assets.scenePreview = sky.SkyboxFt
			loadMacSky(sky)
		end},
		{"Icons", function()
			local icons = {}
			for _, id in pairs(MACOS_ICONS) do
				table.insert(icons, id)
			end
			for _, id in pairs(MAC_DESKTOP_ICONS) do
				table.insert(icons, id)
			end
			-- Don't let one slow icon hold up the loader; they finish in the background
			local done = false
			task.spawn(function()
				pcall(ContentProvider.PreloadAsync, ContentProvider, icons)
				done = true
			end)
			local started = os.clock()
			repeat
				task.wait()
			until done or os.clock() - started > 4
		end},
		{"Fonts", function()
			local probes = {}
			for _, weight in ipairs({Enum.FontWeight.Medium, Enum.FontWeight.SemiBold, Enum.FontWeight.Bold}) do
				local probe = Instance.new("TextLabel")
				probe.FontFace = macFont(weight)
				probe.Text = "0123456789 Sun Mon Tue"
				table.insert(probes, probe)
			end
			ContentProvider:PreloadAsync(probes)
			for _, probe in ipairs(probes) do
				probe:Destroy()
			end
		end},
		{"Profile picture", function()
			assets.avatar = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150"
			ContentProvider:PreloadAsync({assets.avatar})
		end},
	}
	if MACOS_WALLPAPER_URL ~= "" then
		table.insert(steps, 2, {"Wallpaper", function()
			assets.wallpaper = getMacWallpaperAsset()
		end})
	end

	-- The startup screen: the first time macOS ever starts, and whenever it's
	-- switched on in System Settings > General. It takes over from the loading
	-- screen after 2 seconds, and its bar follows the remaining steps.
	local startup = nil
	local startupShown = false
	local progress = 0
	local showStartup = nil
	if (not macSettings.booted or macSettings.startupScreen == true) and not macDev.options.skipStartup then
		function showStartup()
			if startup then
				return
			end
			local holder = Instance.new("ScreenGui")
			holder.Name = "coolui_startup"
			holder.IgnoreGuiInset = true
			holder.ResetOnSpawn = false
			holder.DisplayOrder = 1003
			holder.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			holder.Parent = player:WaitForChild("PlayerGui")
			startup = createMacBootScreen(holder, 1, true)
			startup.ownGui = holder
			bootScreen.screen = startup
			startup.show()
			startup.setProgress(progress, 0.6)
			startupShown = true
		end
		task.delay(2, showStartup)
	end

	for i, step in ipairs(steps) do
		detail.Text = string.format("%s  ·  %d of %d", step[1], i, #steps)
		local started = os.clock()
		local ok, err = pcall(step[2])
		if not ok then
			warn("[coolui] macOS asset '" .. step[1] .. "' failed: " .. tostring(err))
		end
		-- Keep each step on screen long enough to read (not when skipping the loader)
		local elapsed = os.clock() - started
		if elapsed < 0.5 and not macDev.options.skipLoader then
			task.wait(0.5 - elapsed)
		end
		progress = i / #steps
		if startupShown then
			startup.setProgress(progress)
		end
	end

	if showStartup then
		-- (if loading somehow beat the 2 seconds, it shows now)
		showStartup()
		repeat
			task.wait()
		until startupShown
		startup.setProgress(1, 0.5)
		task.wait(0.8)
		macSettings.booted = true
		saveMacSettings()
		-- The loading screen is under the black now; clear it out of the way
		Spinner.ImageTransparency = 1
		status:Destroy()
		detail:Destroy()
		return runMacOS(assets, startup)
	end

	status.Text = "Starting macOS"
	detail.Text = ""
	task.wait(if macDev.options.skipLoader then 0 else 0.9)
	TweenService:Create(Spinner, macFadeInfo, {ImageTransparency = 1}):Play()
	TweenService:Create(status, macFadeInfo, {TextTransparency = 1}):Play()
	-- The backdrop turns fully opaque: macOS starts under a copy of it, which
	-- the lock screen then fades away (see createMacSession). Wait for the fade
	-- to really finish: if it were still running when macOS clears the
	-- backdrop for the 3D scene, its last frame would make it opaque again.
	local opaque = TweenService:Create(background, macFadeInfo, {ImageTransparency = 0})
	opaque:Play()
	opaque.Completed:Wait()
	status:Destroy()
	detail:Destroy()

	return runMacOS(assets)
end

-- (dev hooks: the test library, when the dev flag was set; see Dev hooks)
if macDev.on then
	local ok, err = pcall(function()
		if isfile("coolui_debug/dev/init.lua") then
			loadstring(readfile("coolui_debug/dev/init.lua"), "=coolui_dev")()
		end
	end)
	if not ok then
		warn("[coolui] the dev library didn't load: " .. tostring(err))
	end
end

-- ==========================================
-- 5. ANIMATION & TIMING SEQUENCE
-- ==========================================
local tweenInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Second in loadingsuccess.mp3 where its big hit lands (found by measuring
-- the sound's loudness). The windows' vertical pop starts right on it.
local SUCCESS_HIT_TIME = 2.35

-- Step A: Fade in the background and spinner immediately
TweenService:Create(background, tweenInfo, {ImageTransparency = 0.1}):Play()
TweenService:Create(Spinner, tweenInfo, {ImageTransparency = 0}):Play()

-- (dev: skipLoader goes straight on, as if Load macOS were clicked at once:
-- no intro, no pop-up, no music)
local skipIntro = macDev.options.skipLoader == true
local successSound
local windowsClosing = false
if not skipIntro then
	-- Step B: Wait 4 seconds, then transition from Spinner to Lithora Text
	task.wait(4)
	TweenService:Create(Spinner, tweenInfo, {ImageTransparency = 1}):Play()
	task.wait(0.5)

	link.Visible = true
	TweenService:Create(Description, tweenInfo, {TextTransparency = 0.04}):Play()

	-- Step C: Wait 2 seconds, fade text out and play the loading sound
	task.wait(2)
	TweenService:Create(Description, tweenInfo, {TextTransparency = 1}):Play()
	TweenService:Create(background, tweenInfo, {ImageTransparency = 1}):Play()

	if game.SoundService:FindFirstChild("loadingsuccess") then
		successSound = game.SoundService.loadingsuccess
		successSound.Volume = 1
		successSound:Play()
	else
		successSound = playMusic("loadingsuccess.mp3", 1, false)
	end

	-- Wait on the sound's own playback position (not a fixed timer) so a slow
	-- load can't throw the sync off. The X pop starts early enough that the
	-- Y pop begins exactly on the hit.
	local popStartAt = SUCCESS_HIT_TIME - popXOpenInfo.Time
	if successSound then
		local deadline = os.clock() + popStartAt + 2
		repeat
			task.wait()
		until successSound.TimePosition >= popStartAt or not successSound.Parent or os.clock() > deadline
	else
		task.wait(popStartAt)
	end

	-- Step D: UI Popup & Shop Music
	Onboarding.Visible = true
	task.spawn(function()
		tweenWindows(popWindows, "x", popXOpenInfo, 1)
		-- If a button was clicked during the X pop, leave the close to it
		if windowsClosing then return end
		tweenWindows(popWindows, "y", popYOpenInfo, 1)
	end)

	task.spawn(function()
		-- Shop music starts once the loading sound has finished
		local remaining = 4
		if successSound and successSound.TimeLength > 0 then
			remaining = math.max(0, successSound.TimeLength - successSound.TimePosition)
		end
		task.wait(remaining)
		-- Don't start the music if the UI was already closed
		if not musicEnabled then return end
		if game.SoundService:FindFirstChild("shopmusic") then
			game.SoundService.shopmusic.Volume = 1
			game.SoundService.shopmusic:Play()
		else
			playMusic("shopmusic.mp3", 1, true)
		end
	end)
end

-- Set to true to run the old slap loader on the Load button instead of macOS.
local LOAD_BUTTON_RUNS_LOADER = false

local chosenAction = if skipIntro then "macos" else nil
local btn1 = add.MouseButton1Click:Connect(function()
	chosenAction = if LOAD_BUTTON_RUNS_LOADER then "load" else "macos"
end)
local btn2 = close.MouseButton1Click:Connect(function() chosenAction = "close" end)

-- Yield script until a button is clicked
repeat task.wait() until chosenAction ~= nil

-- Hide Popup: pop closed (Y collapses to a line, then X)
windowsClosing = true
if not skipIntro then
	popClose(popWindows)
end
Onboarding.Visible = false

local goodbyeShownAt = nil

-- Goodbye screen, styled like the Lithora intro. The world gets
-- restored behind it, then it fades away at the very end.
-- `closeBehind` (from macOS) runs once the screen is fully covered: the
-- goodbye screen fades in right over the desktop, which is then closed.
local function showGoodbye(closeBehind)
	stopMusic(2)
	Description.Text = '<font color="rgb(54, 61, 162)">Hope to see you later</font>'
	Description.TextTransparency = 1
	link.Visible = true
	if closeBehind then
		-- Above macOS, and opaque while macOS is closed underneath. The backdrop
		-- may still be set from the wallpaper (hidden behind macOS until now).
		background.ImageTransparency = 1
		ScreenGui.DisplayOrder = 1002
	end
	local coverIn = TweenService:Create(background, tweenInfo, {ImageTransparency = if closeBehind then 0 else 0.1})
	coverIn:Play()
	coverIn.Completed:Wait()
	if closeBehind then
		closeBehind()
		TweenService:Create(background, tweenInfo, {ImageTransparency = 0.1}):Play()
	end
	TweenService:Create(Description, tweenInfo, {TextTransparency = 0.04}):Play()
	goodbyeShownAt = os.clock()
end

-- Step E: Handle User Choice
if chosenAction == "load" then
	-- Show spinner for 5 seconds
	local foundslap = false
	local testpassed1 = false
	local testpassed2 = false
	TweenService:Create(background, tweenInfo, {ImageTransparency = 0.1}):Play()
	TweenService:Create(Spinner, tweenInfo, {ImageTransparency = 0}):Play()
	task.wait(3)
	TweenService:Create(Spinner, tweenInfo, {ImageTransparency = 1}):Play()
	TweenService:Create(Description, tweenInfo, {TextTransparency = 0}):Play()
	Description.Text = '<font color="rgb(54, 61, 162)">Vaildaiting</font>'
	task.wait(2.5)
	Description.Text = '<font color="rgb(54, 61, 162)">Checking for slap.</font>'
	task.wait(2)
	if game["Run Service"]:IsStudio() then
		local temptool = Instance.new("Tool")
		temptool.Parent = game.Players.LocalPlayer.Backpack
		slap = temptool
	else
		slap = findslap()
	end
	task.wait(2)
	local tpart = Instance.new("Part")
	tpart.Size = Vector3.new(5,1,5)
	tpart.Position = game.Players.LocalPlayer.Character.HumanoidRootPart.Position + Vector3.new(0,60,0)
	tpart.Anchored = true
	tpart.CanCollide = false
	tpart.Transparency = 1
	tpart.Parent = workspace
	local platform = Instance.new("Part")
	platform.Size = Vector3.new(500,1,500)
	platform.Position = game.Players.LocalPlayer.Character.HumanoidRootPart.Position + Vector3.new(0,50,0)
	platform.Anchored = true
	platform.CanCollide = true
	platform.Transparency = 1
	platform.Parent = workspace
	game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = tpart.CFrame
	task.wait(0.5)
	game.Players.LocalPlayer.Character.HumanoidRootPart.Anchored = false
	if slap then
		Description.Text = '<font color="rgb(0,255,0)">Found slap.</font>'
		foundslap = true
	else
		Description.Text = '<font color="rgb(255,0,0)">Slap not found.</font>'
		foundslap = false
	end
	task.wait(2)
	if foundslap == true then
		Description.Text = '<font color="rgb(54, 61, 162)">Running tests. (0/3) checking slap abilty</font>'
		local plrpos = game.Players.LocalPlayer.Character.HumanoidRootPart.Position
		local succes,error = pcall(function()
			hit(game.Players.LocalPlayer)
		end)
		task.wait(2)
		local newplrpos = game.Players.LocalPlayer.Character.HumanoidRootPart.Position
		if (newplrpos - plrpos).Magnitude > 5 then
			Description.Text = '<font color="rgb(0,255,0)">Test 1/3 passed. checking cooldown</font>'
			task.wait(2)
			local plrpos = game.Players.LocalPlayer.Character.HumanoidRootPart.Position
			local succes,error = pcall(function()
				hit(game.Players.LocalPlayer)
			end)
			Description.Text = '<font color="rgb(0,255,0)">Test 1/3 passed. slap 1</font>'
			task.wait(1)
			local new1plrpos = game.Players.LocalPlayer.Character.HumanoidRootPart.Position
			local succes,error = pcall(function()
				hit(game.Players.LocalPlayer)
			end)
			Description.Text = '<font color="rgb(0,255,0)">Test 1/3 passed. slap 2</font>'
			task.wait(1)
			local newerplrpos = game.Players.LocalPlayer.Character.HumanoidRootPart.Position
			print(new1plrpos)
			print(newerplrpos)
			if (plrpos - new1plrpos).Magnitude > 5 then
				if (new1plrpos - newerplrpos).Magnitude > 5 then
					testpassed1 = true
				end
			end
			task.wait(2)
			Description.Text = '<font color="rgb(0,255,0)">Test 1/3 passed. checking results...</font>'
			if testpassed1 then
				Description.Text = '<font color="rgb(0,255,0)">Test 2/3 passed. test passed. testing custom power.</font>'
			else
				Description.Text = '<font color="rgb(255,0,0)">Test 2/3 failed. your game has cooldown between each slap it will make it a worse experince.</font>'
			end
			task.wait(3)
			Description.Text = '<font color="rgb(54, 61, 162)">Test 3/3. checking custom power.</font>'
			task.wait(2)
			local plrpos = game.Players.LocalPlayer.Character.HumanoidRootPart.Position
			local succes,error = pcall(function()
				hardhit(game.Players.LocalPlayer)
			end)
			task.wait(2)
			local newplrpos = game.Players.LocalPlayer.Character.HumanoidRootPart.Position
			game.Players.LocalPlayer.Character.HumanoidRootPart.Anchored = true
			if (newplrpos - plrpos).Magnitude > 40 then
				testpassed2 = true
			else
				testpassed2 = false
			end
			if testpassed2 then
				Description.Text = '<font color="rgb(0,255,0)">Test 3/3 passed. your game supports the main stuff for it.</font>'
			else
				Description.Text = '<font color="rgb(255,0,0)">Test 3/3 failed. your game does not support custom power if the slap cooldown all so failed just join a diffrent game.</font>'
			end
			task.wait(3)
			if testpassed1 == false and testpassed2 == false then
				Description.Text = '<font color="rgb(255,0,0)">Test 2 and 3 failed it is recommend to just join a new game and rerun the script</font>'
				task.wait(3)
				Description.Text = '<font color="rgb(255,0,0)">but if you still want to load it click yes and no to exit</font>'
				-- Gui to Lua
				-- Version: 3.2

				-- Instances:
				local Opitions = Instance.new("ScreenGui")
				local No = Instance.new("ImageButton")
				local TextLabel = Instance.new("TextLabel")
				local Yes = Instance.new("ImageButton")
				local TextLabel_2 = Instance.new("TextLabel")

				--Properties:
				Opitions.IgnoreGuiInset = true
				Opitions.Parent = game.Players.LocalPlayer.PlayerGui
				Opitions.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
				Opitions.Name = "Opitions"

				No.Name = "No"
				No.Parent = Opitions
				No.Active = false
				No.AnchorPoint = Vector2.new(0.5, 0.5)
				No.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
				No.BackgroundTransparency = 1.000
				No.BorderColor3 = Color3.fromRGB(0, 0, 0)
				No.BorderSizePixel = 0
				No.Position = UDim2.new(0.449999988, 0, 0.600000024, 0)
				No.Size = UDim2.new(0, 59, 0, 31)
				No.ZIndex = 8
				No.AutoButtonColor = false
				No.Image = "rbxassetid://99562943404134"
				No.ImageColor3 = Color3.fromRGB(255, 0, 0)
				No.ScaleType = Enum.ScaleType.Slice
				No.SliceCenter = Rect.new(461, 207, 563, 817)

				TextLabel.Parent = No
				TextLabel.AnchorPoint = Vector2.new(0.5, 0.5)
				TextLabel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				TextLabel.BackgroundTransparency = 1.000
				TextLabel.BorderColor3 = Color3.fromRGB(0, 0, 0)
				TextLabel.BorderSizePixel = 0
				TextLabel.Position = UDim2.new(0.5, 0, 0.5, 0)
				TextLabel.Size = UDim2.new(0.899999976, 0, 0.899999976, 0)
				TextLabel.Font = Enum.Font.Unknown
				TextLabel.Text = "No"
				TextLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
				TextLabel.TextSize = 18.000

				Yes.Name = "Yes"
				Yes.Parent = Opitions
				Yes.Active = false
				Yes.AnchorPoint = Vector2.new(0.5, 0.5)
				Yes.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
				Yes.BackgroundTransparency = 1.000
				Yes.BorderColor3 = Color3.fromRGB(0, 0, 0)
				Yes.BorderSizePixel = 0
				Yes.Position = UDim2.new(0.600000024, 0, 0.600000024, 0)
				Yes.Size = UDim2.new(0, 60, 0, 31)
				Yes.ZIndex = 8
				Yes.AutoButtonColor = false
				Yes.Image = "rbxassetid://99562943404134"
				Yes.ImageColor3 = Color3.fromRGB(0, 255, 0)
				Yes.ScaleType = Enum.ScaleType.Slice
				Yes.SliceCenter = Rect.new(461, 207, 563, 817)

				TextLabel_2.Parent = Yes
				TextLabel_2.AnchorPoint = Vector2.new(0.5, 0.5)
				TextLabel_2.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				TextLabel_2.BackgroundTransparency = 1.000
				TextLabel_2.BorderColor3 = Color3.fromRGB(0, 0, 0)
				TextLabel_2.BorderSizePixel = 0
				TextLabel_2.Position = UDim2.new(0.5, 0, 0.5, 0)
				TextLabel_2.Size = UDim2.new(0.899999976, 0, 0.899999976, 0)
				TextLabel_2.Font = Enum.Font.Unknown
				TextLabel_2.Text = "Yes"
				TextLabel_2.TextColor3 = Color3.fromRGB(200, 200, 200)
				TextLabel_2.TextSize = 18.000
				Yes.MouseButton1Click:Once(function()
					Description.Text = '<font color="rgb(54, 61, 162)">Ok loading anyway.</font>'
					task.wait(2)
					TweenService:Create(background, tweenInfo, {ImageTransparency = 1}):Play()
					task.wait(0.5)
					stopMusic()
					loadstring(game:HttpGet("https://raw.githubusercontent.com/DanielNov2014/RobloxLocalScriptsHacks/refs/heads/main/SlapCommand/SlapCmdMain.lua"))()
					platform:Destroy()
					platform = nil
					Opitions:Destroy()
				end)
				No.MouseButton1Click:Once(function()
					Description.Text = '<font color="rgb(54, 61, 162)">Exiting.</font>'
					task.wait(2)
					TweenService:Create(background, tweenInfo, {ImageTransparency = 1}):Play()
					task.wait(0.5)
					stopMusic()
					platform:Destroy()
					platform = nil
					Opitions:Destroy()
				end)
				repeat task.wait() until not platform
			else
				Description.Text = '<font color="rgb(54, 61, 162)">Loading...</font>'
				task.wait(2)
				loadstring(game:HttpGet("https://raw.githubusercontent.com/DanielNov2014/RobloxLocalScriptsHacks/refs/heads/main/SlapCommand/SlapCmdMain.lua"))()
				TweenService:Create(background, tweenInfo, {ImageTransparency = 1}):Play()
				task.wait(0.5)
				stopMusic()
				platform:Destroy()
			end
		else
			Description.Text = '<font color="rgb(255,0,0)">Test 1/3 failed. this was the most inporten test failed to vaildate exiting...</font>'
			task.wait(4)
			TweenService:Create(background, tweenInfo, {ImageTransparency = 1}):Play()
			task.wait(0.5)
			stopMusic()
			platform:Destroy()
		end
	else
		Description.Text = '<font color="rgb(255,0,0)">finding slap failed. this was the most important test failed to vaildate exiting...</font>'
		task.wait(4)
		TweenService:Create(background, tweenInfo, {ImageTransparency = 1}):Play()
		task.wait(0.5)
		stopMusic()
		platform:Destroy()
	end
elseif chosenAction == "macos" then
	-- Downloading assets, then macOS; Shut Down leads to the goodbye
	showGoodbye(runMacOSLoader())
else
	showGoodbye()
end

-- Keep the goodbye message up for ~2 seconds over the same scene as the
-- Lithora intro; the real world comes back right as it fades out
if goodbyeShownAt then
	local remaining = 2 - (os.clock() - goodbyeShownAt)
	if remaining > 0 then
		task.wait(remaining)
	end
end

-- ==========================================
-- 6. RESTORE EVERYTHING
-- ==========================================
isSpinning = false
macAntiAfk.connection:Disconnect()
RunService:UnbindFromRenderStep("CustomCameraSway")
for _, connection in ipairs(rankListConnections) do
	connection:Disconnect()
end

camera.CameraType = Enum.CameraType.Custom
camera.CameraSubject = character:FindFirstChildOfClass("Humanoid")

campart:Destroy()
sky:Destroy()
bloom:Destroy()
blur:Destroy()
correction:Destroy()
sunrays:Destroy()

-- Sound cleanup (skipped if the music is already fading out)
if musicEnabled then
	stopMusic()
end

for propName, propValue in pairs(originalLighting) do
	game.Lighting[propName] = propValue
end

for _, v in tempfolder:GetChildren() do
	if v:IsA("Sky") or v:IsA("Atmosphere") then
		v.Parent = game.Lighting
	else
		v.Parent = workspace
	end
end
for _, effect in disabledEffects do
	if effect.Parent then
		effect.Enabled = true
	end
end

-- Restore original volumes
for sound, originalVolume in pairs(storedSoundVolumes) do
	-- Check if the sound still exists in the game before changing it
	if sound and sound.Parent then
		sound.Volume = originalVolume
	end
end

-- Clear the table just to keep memory clean
table.clear(storedSoundVolumes)

tempfolder:Destroy()
rootPart.Anchored = false

-- ==========================================
-- 7. FADE OUT THE GOODBYE SCREEN
-- ==========================================
local coverOutInfo = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
TweenService:Create(Description, tweenInfo, {TextTransparency = 1}):Play()
local coverOut = TweenService:Create(background, coverOutInfo, {ImageTransparency = 1})
coverOut:Play()
coverOut.Completed:Wait()
ScreenGui:Destroy()

-- Bring the game's menus and Roblox's top bar back last, so they
-- don't pop up over the goodbye screen
macTopBar.set(false)
for gui, originalState in pairs(storedGuiStates) do
	if gui and gui.Parent then
		gui.Enabled = originalState
	end
end
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
end)





