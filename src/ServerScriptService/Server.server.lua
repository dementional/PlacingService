local RepS = game:GetService("ReplicatedStorage")

local shared = RepS.Shared
local events = RepS.Events

local Validation = require(shared.Modules.Validation)

local remotes: Folder = events.Remotes
local placeRemote: RemoteEvent = remotes.Place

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
