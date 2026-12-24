-- The first mount (session I; docs/dev-notes/sessions/I-mount.md). Free through UnlockQuest, never for Robux.
local Mounts = {
	UnlockQuest = "q_first_mount", -- E's level-5 quest in Greenhaven; turning it in gives Default
	Default = "woolhorn",
	Places = { Greenhaven = true, MeadowFields = true, WhisperingForest = true, IronHills = true },
	NoMountTag = "NoMount", -- volumes where riding stops (town core, interiors, caves)
	Speed = 48, -- server WalkSpeed while mounted (studs/s)
	Accel = 1.2, -- s from a stop to full speed
	Decel = 0.6, -- s from full speed to a stop
	TurnSlow = 540, -- degrees/s at a walk
	TurnFast = 150, -- degrees/s at full speed
	JumpHeight = 9,
	MaxSlope = 40, -- degrees
	SummonTime = 0.8,
	Cooldown = 3, -- s after a dismount
	MinCeiling = 9, -- studs of headroom to call it
	MaxWade = 3, -- studs of water a rider wades through (Meadow's fords are about 2.5); deeper dismounts
	FallDismount = 30, -- studs of open air below a falling rider before they slip off (small ledges stay mounted)
	NoMountFolder = "NoMount", -- workspace.Map.NoMount: H's blocks (tagged or not)
	CameraZoom = 4, -- studs the camera pulls back
	FovAtSpeed = 4, -- degrees at full speed
	Kinds = {
		woolhorn = { Name = "Woolhorn", Model = "Woolhorn", SaddleHeight = 2.6, Stride = 9 },
	},
}

return Mounts
