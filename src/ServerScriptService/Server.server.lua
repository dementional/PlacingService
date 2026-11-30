local RepS = game:GetService("ReplicatedStorage")

local shared = RepS.Shared
local events = RepS.Events

local Settings = require(shared.Settings)

local Validation = require(shared.Modules.Validation)

local remotes: Folder = events.Remotes
local placeRemote: RemoteEvent = remotes.Place

const AREA_TAG: string = Settings.AreaTag

type PlaceInfo = Validation.PlaceInfo

placeRemote.OnServerEvent:Connect(function(player: Player, arguments: any)
	local placeInfo: PlaceInfo? = Validation.ReadPlaceInfo(arguments)
	if not placeInfo then return end

	local object: Instance = placeInfo.Object
	local CF: CFrame = placeInfo.CFrame
	local objectsFolder: Folder = workspace.Objects

	local newObject: Instance = object:Clone()
	newObject:PivotTo(CF)
	newObject.Parent = objectsFolder

	local hasValidPlacement: boolean = Validation.HasValidPlacement(newObject)
	if hasValidPlacement then return end

	newObject:Destroy()
end)

do
	local otherFolder: Folder = workspace.Other
	local baseplate: BasePart = otherFolder.Baseplate

	baseplate:AddTag(AREA_TAG)
end
