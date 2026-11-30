local CollectionS = game:GetService("CollectionService")
local RepS = game:GetService("ReplicatedStorage")

local shared = RepS.Shared
local libraries = RepS.Libraries

local Utility = require(shared.Utility)
local Settings = require(shared.Settings)

local ParamsBuilder = require(libraries.ParamsBuilder)

const CAN_OVERLAP_WITH_OTHER_PARTS: boolean = Settings.CanOverlapWithOtherParts

const AREA_TAG: string = Settings.AreaTag
const AREA_HEIGHT: number = Settings.AreaHeight

const BOUNDS_EPSILON: number = 1e-2
const MAX_NAME_LENGTH: number = 100

type Params = ParamsBuilder.Params

export type PlaceInfo = {
	Object: Instance,
	CFrame: CFrame
}

local Validation = {}

local function GetGroup(toCheck: Instance | { Instance }): { Instance }
	local group: { Instance } = if typeof(toCheck) == "table" then toCheck else { toCheck }
	return group
end

local function GetGroupParts(group: { Instance }): { BasePart }
	local groupParts: { BasePart } = {}

	for _, instance: Instance in group do
		local parts: { BasePart } = Utility.Model.GetParts(instance)
		table.move(parts, 1, #parts, #groupParts + 1, groupParts)
	end

	return groupParts
end

local function IsInGroup(part: BasePart, group: { Instance }): boolean
	for _, instance: Instance in group do
		local isInInstance: boolean = part:IsDescendantOf(instance)

		if not (
			part == instance
			or isInInstance
			)
		then
			continue end

		return true
	end

	return false
end

function Validation.GetAreas(): { BasePart }
	local areas: { BasePart } = {}

	for _, area: Instance in CollectionS:GetTagged(AREA_TAG) do
		if not (area:IsA("BasePart")) then continue end

		table.insert(areas, area)
	end

	return areas
end

function Validation.GetArea(point: Vector3): BasePart?
	local areas: { BasePart } = Validation.GetAreas()

	for _, area: BasePart in areas do
		local isInArea: boolean = Validation.IsPointInArea(point, area)
		if not (isInArea) then continue end

		return area
	end

	return nil
end

function Validation.IsPointInArea(point: Vector3, area: BasePart): boolean
	local areaCF: CFrame = area.CFrame
	local areaSize: Vector3 = area.Size

	local relativePoint: Vector3 = areaCF:PointToObjectSpace(point)
	local halfSize: Vector3 = areaSize / 2

	local offsetX: number = math.abs(relativePoint.X)
	local offsetZ: number = math.abs(relativePoint.Z)
	local height: number = relativePoint.Y

	local maxOffsetX: number = halfSize.X + BOUNDS_EPSILON
	local maxOffsetZ: number = halfSize.Z + BOUNDS_EPSILON
	local minHeight: number = -halfSize.Y - BOUNDS_EPSILON
	local maxHeight: number = halfSize.Y + AREA_HEIGHT + BOUNDS_EPSILON

	local isInArea: boolean =
		offsetX <= maxOffsetX
		and offsetZ <= maxOffsetZ
		and height >= minHeight
		and height <= maxHeight

	return isInArea
end

function Validation.HasValidBoundaries(toCheck: Instance | { Instance }): boolean
	local group: { Instance } = GetGroup(toCheck)
	local parts: { BasePart } = GetGroupParts(group)

	for _, part: BasePart in parts do
		local canQuery: boolean = part.CanQuery
		if not (canQuery) then continue end

		local CF: CFrame = part.CFrame
		local size: Vector3 = part.Size
		local sizeHalf: Vector3 = size / 2

		for signX: number = -1, 1, 2 do
			for signY: number = -1, 1, 2 do
				for signZ: number = -1, 1, 2 do
					local cornerSign: Vector3 = Vector3.new(signX, signY, signZ)
					local worldCorner: Vector3 = CF:PointToWorldSpace(sizeHalf * cornerSign)
					local area: BasePart? = Validation.GetArea(worldCorner)

					if not (not area) then continue end

					return false
				end
			end
		end
	end

	return true
end

function Validation.HasValidOverlap(toCheck: Instance | { Instance }): boolean
	if CAN_OVERLAP_WITH_OTHER_PARTS then return true end

	local group: { Instance } = GetGroup(toCheck)
	local parts: { BasePart } = GetGroupParts(group)

	local overlapParams: OverlapParams = OverlapParams.new()
	local params: Params = ParamsBuilder.new(overlapParams)

	params.CollisionGroup = ""
	params:Include(workspace.Objects)
	params:Include(workspace.Other)

	for _, part: BasePart in parts do
		local canQuery: boolean = part.CanQuery
		if not (canQuery) then continue end

		local intersectingParts: { BasePart } = workspace:GetPartsInPart(part, overlapParams)

		for _, intersectingPart: BasePart in intersectingParts do
			local isInGroup: boolean = IsInGroup(intersectingPart, group)
			if not (not isInGroup) then continue end

			local shouldIgnoreCollision: boolean = intersectingPart:HasTag("Object_IgnoreCollision")
			if not (not shouldIgnoreCollision) then continue end

			return false
		end
	end

	return true
end

function Validation.HasValidPlacement(toCheck: (Instance | { Instance })?): boolean
	if not toCheck then return false end

	local hasValidOverlap: boolean = Validation.HasValidOverlap(toCheck)
	if not hasValidOverlap then return false end

	local hasValidBoundaries: boolean = Validation.HasValidBoundaries(toCheck)
	return hasValidBoundaries
end

function Validation.ReadPlaceInfo(arguments: any): PlaceInfo?
	if typeof(arguments) ~= "table" then return nil end

	local objectName: any = arguments.ObjectName
	local CF: any = arguments.CFrame

	if typeof(objectName) ~= "string" then return nil end
	if typeof(CF) ~= "CFrame" then return nil end

	local nameLength: number = #objectName
	local isNameValid: boolean =
		nameLength > 0
		and nameLength <= MAX_NAME_LENGTH

	if not isNameValid then return nil end

	local isCFrameFinite: boolean = Utility.General.IsCFrameFinite(CF)
	if not isCFrameFinite then return nil end

	local assetsFolder: Folder = shared.Assets
	local object: Instance? = assetsFolder:FindFirstChild(objectName)

	if not object then return nil end

	if not (
		object:IsA("BasePart")
		or object:IsA("Model")
		)
	then
		return nil end

	local pos: Vector3 = CF.Position
	local area: BasePart? = Validation.GetArea(pos)

	if not area then return nil end

	local placeInfo: PlaceInfo = {
		Object = object,
		CFrame = CF
	}

	return placeInfo
end

return Validation
