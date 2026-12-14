--!strict
-- Background music (optional, see Shared/Config/Audio) whose tempo follows the
-- planet's mood, plus volume settings.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local AudioConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.Audio)
local Kit = require(script.Parent.UI.Kit)

local Audio = {}
local music: Sound? = nil
local musicVolume = 0.5

local function updateTempo()
	if not music then
		return
	end
	local state = (ReplicatedStorage:GetAttribute("PlanetState") :: number?) or 1
	TweenService:Create(music, TweenInfo.new(3), { PlaybackSpeed = 1 + (state - 1) * 0.04 }):Play()
end

function Audio.Apply(s: any)
	musicVolume = s.music or 0.5
	Kit.SfxVolume = s.sfx or 0.7
	if music then
		music.Volume = AudioConfig.MusicVolume * musicVolume
	end
end

function Audio.Start()
	if AudioConfig.MusicId ~= "" then
		local snd = Instance.new("Sound")
		snd.Name = "PlanetMusic"
		snd.SoundId = AudioConfig.MusicId
		snd.Looped = true
		snd.Volume = AudioConfig.MusicVolume * musicVolume
		snd.Parent = SoundService
		snd:Play()
		music = snd
	end
	ReplicatedStorage:GetAttributeChangedSignal("PlanetState"):Connect(updateTempo)
	updateTempo()
end

return Audio
